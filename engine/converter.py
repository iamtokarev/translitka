"""Constrained word choices. All other characters come from the input."""
import re
from dataclasses import dataclass
from functools import lru_cache

import wordfreq
from wordfreq import zipf_frequency as freq

MAX_BYTES = 16384
MAX_WORDS = 512
LETTERS = "A-Za-zŠŽČšžč"
WORD = re.compile(rf"[{LETTERS}]+(?:['’][{LETTERS}]*)*")
CYRILLIC = re.compile("[а-яёА-ЯЁ]{1,64}")
# Keep structural spans opaque, even when a dictionary rule matches inside one.
PART = re.compile(
    r"(?i:https?://|ftp://|www\.)\S+|[\w.+-]+@[\w.-]+|[@#]\w+|"
    r"```.*?```|`[^`]*`|[\w-]+(?:\.[\w-]+)+(?:[/?#]\S*)?|"
    r"\w*[\d_]\w*|(?=\w*[^\W"+LETTERS+r"])\w+|"
    r"\[(?:MASK|CLS|SEP|UNK|PAD)\]|"
    rf"(?P<word>{WORD.pattern})|\s+|.", re.S
)
TABLE = dict(zip("abvgdezijklmnoprstufhšžč'", "абвгдезийклмнопрстуфхшжчь", strict=True))
TABLE.update({
    "e": "еэё", "y": "ыий", "i": "ий", "j": "йж", "c": "цкс", "w": "вш",
    "x": "х", "q": "к", "sh": "ш", "zh": "ж", "ch": "ч", "shch": "щ",
    "sch": "щ", "shh": "щ", "yo": "ё", "jo": "ё", "ya": "я", "ja": "я",
    "yu": "ю", "ju": "ю", "ye": "е", "je": "е", "kh": "х", "ts": "ц",
})


def generate(word):
    # Beam search over overlapping 1–4 letter mappings, using prototype costs.
    paths = [{} for _ in range(len(word) + 1)]
    paths[0][""] = 0
    for i in range(len(word)):
        for stem, cost in sorted(paths[i].items(), key=lambda p: p[1])[:80]:
            for n in range(1, min(4, len(word) - i) + 1):
                for rank, char in enumerate(TABLE.get(word[i:i+n], "")):
                    nxt = paths[i+n]
                    key = stem + char
                    nxt[key] = min(nxt.get(key, 100), cost + 0.18 + 0.23 * rank)
    for result, cost in paths[-1].items():
        yield result, cost
        if result[-1] in "лтнршчвзсд":
            yield result + "ь", cost + 0.85


@lru_cache(maxsize=MAX_WORDS)
def candidates(token):
    if token.isupper() or not (token.islower() or token.istitle()):
        return [token]
    word = token.lower().replace("’", "'")
    en = freq(word, "en")
    if word.endswith(("n't", "'m", "'s", "'re", "'ll", "'d", "'ve")):
        return [token]
    if token.istitle() and en >= 3:
        return [token]
    scores = {token: max(1.7, en - 0.65)}
    for form, cost in generate(word):
        score = (freq(form, "ru") or 1.55) - cost + len(word) * 0.18
        scores[form.capitalize() if token.istitle() else form] = score
    return list(dict.fromkeys(sorted(scores, key=scores.get, reverse=True)[:4] + [token]))


@dataclass
class Span:
    source: str
    value: str
    editable: bool
    locked: bool = False
    options: tuple[str, ...] = ()


def split(text):
    spans = []
    end_quote = -1
    for match in PART.finditer(text):
        token = match[0]
        if token in ("'", "‘"):
            end_quote = text.find("'" if token == "'" else "’", match.end())
        # A matched closing quote is punctuation. A lone trailing apostrophe
        # (den') remains part of the word.
        closing = match.lastgroup and match.end() - 1 == end_quote
        source = token[:-1] if closing else token
        spans.append(Span(source, source, bool(match.lastgroup) and len(source) <= 64))
        if closing:
            spans.append(Span(token[-1], token[-1], False))
    return spans


def english_context(spans, i):
    token = spans[i].source
    if len(token) < 2 or freq(token, "en") < 4.2:
        return False
    for j in (i+2, i-2):
        if not (0 <= j < len(spans) and spans[(i+j)//2].source.isspace()):
            continue
        neighbor = spans[j]
        other = neighbor.source
        if (neighbor.editable and other.islower() and len(other) > 1
                and neighbor.value == other and freq(other, "en") >= 4.2
                and freq(token, "en") + 0.8 >= freq(spans[i].value, "ru")):
            return True
    return False


def prepare(spans, rules):
    for span in spans:
        if not span.editable:
            continue
        rule = rules.get(span.source)
        if rule and rule["mode"] in ("keep", "replace"):
            span.locked = True
            span.value = span.source if rule["mode"] == "keep" else rule["value"]
        else:
            span.value = candidates(span.source)[0]

    for i, span in enumerate(spans):
        if not span.editable or span.locked:
            continue
        token = span.source
        preferred = rules.get(token)
        if preferred:
            # Put the saved form first. It receives the same 10:1 protection
            # as a normal draft, so a strong contextual alternative can win.
            span.value = preferred["value"]
        elif (token.istitle() and i >= 2 and spans[i-1].source.isspace()
              and spans[i-2].source[-1:].isdigit()) or english_context(spans, i):
            span.value = token
        if span.value == token:
            continue
        ru = {s: freq(s, "ru") for s in candidates(token) if s != token}
        cutoff = max(2, max(ru.values(), default=0) - 1.5)
        options = [s for s, score in ru.items() if score >= cutoff]
        span.options = tuple(dict.fromkeys([span.value, *options]))


def convert(text, rules, scorer):
    if len(text.encode()) > MAX_BYTES:
        raise ValueError("too_large")
    spans = split(text)
    if sum(s.editable for s in spans) > MAX_WORDS:
        raise ValueError("too_large")
    try:
        prepare(spans, rules)
        scorer.refine(spans)
        return spans
    finally:
        candidates.cache_clear()
        # wordfreq 3.1.1 stores query strings in a separate global cache.
        wordfreq._wf_cache.clear()
