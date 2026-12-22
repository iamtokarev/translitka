"""One private JSON line per request. Never echo user input on failure."""
import json
import sys

from .converter import CYRILLIC, WORD, convert
from .scoring import Scorer


def handle(request, scorer):
    if request["version"] != 1 or not isinstance(request["id"], str):
        raise ValueError("protocol")
    rules = request["rules"]
    for key, rule in rules.items():
        if not WORD.fullmatch(key) or rule["mode"] not in ("keep", "prefer", "replace"):
            raise ValueError("invalid_rule")
        if rule["mode"] != "keep" and not CYRILLIC.fullmatch(rule["value"]):
            raise ValueError("invalid_rule")
    spans = convert(request["text"], rules, scorer)
    pairs = []
    offset = 0
    for span in spans:
        if span.editable:
            pairs.append(dict(id=len(pairs), start=offset, source=span.source, value=span.value))
        offset += len(span.source.encode())
    return dict(version=1, id=request["id"], text="".join(s.value for s in spans),
                pairs=pairs, scored=scorer.last_count)


def serve():
    scorer = Scorer()
    while line := sys.stdin.buffer.readline(1_048_577):
        request = None
        try:
            if len(line) > 1_048_576:
                raise ValueError("too_large")
            request = json.loads(line)
            reply = handle(request, scorer)
        except Exception as exc:
            code = str(exc) if isinstance(exc, ValueError) else ""
            if code not in {"too_large", "invalid_rule", "protocol"}:
                code = "engine"
            ident = request.get("id") if isinstance(request, dict) else None
            print(json.dumps(dict(version=1, id=ident, error=code)), flush=True)
            return
        print(json.dumps(reply, ensure_ascii=False), flush=True)
        del request, reply, line


if __name__ == "__main__":
    serve()
