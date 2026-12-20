# translitka: research and options

Goal: turn Russian typed in Latin letters into Cyrillic on a MacBook. The words stay exactly as typed; only the alphabet changes. English words, names, links and numbers stay as they are. It should cope with inconsistent habits (`sh`/`š`, `ya`/`ja`, `'` for ь) and use context when a spelling could go more than one way.

## 1. What the research says

### The problem
- **Informal translit has no standard.** Converting it back means working out each person's own habits ([Ryskina et al. 2020](https://arxiv.org/pdf/2005.02517v1.pdf); code and a romanized-Russian dataset from a social network are at `ryskina/romanization-decipherment`). This is why "learn my habits" matters.
- **Rule-only reverse tools hit a ceiling.** [translit-dart](https://github.com/alexey-nobody/translit-dart) says itself that reverse conversion can't always recover the original. Typical ambiguities:
  - `sh` → ш or сх (`skhodit` / `shodit`)
  - `e` → е, э or ё
  - `y` → ы or й
  - `c` → ц or к
  - `ts` → ц or тс
  - `'` → ь or ъ, or just an apostrophe
  - `x` → кс or х
  - chat digits like `4`=ч and `6`=ш, which clash with "keep numbers"
- **Language ID per word is the second hard part.** `on`, `tot`, `no`, `da`, `more`, `les`, `bus` are both English and translit Russian, so only the sentence around them can decide.

### Existing building blocks
| Thing | What it is | Use for translitka |
|---|---|---|
| [cointegrated/bert-char-ctc-en-ru-translit](https://huggingface.co/cointegrated/bert-char-ctc-en-ru-translit-v0) | Small char-level BERT+CTC, Latin→Cyrillic, Russian | Quick baseline to compare against; the model card has little detail |
| [ByT5](https://arxiv.org/pdf/2105.13626) | Byte-level seq2seq; ByT5-Small had 9.8 character error rate on Dakshina Latin→native vs 20.7 for mT5-Small | The strongest published recipe for this exact task shape. Small is about 300M parameters, so a distilled or smaller version is better on-device |
| [MLX ByT5 port example](https://huggingface.co/bearcove/g2p-multilingual-byT5-tiny-16-layers-mlx) | A ByT5-tiny converted to MLX | Shows ByT5 runs on Apple Silicon with MLX. I found no Core ML export path |
| [Apple Foundation Models](https://developer.apple.com/documentation/foundationmodels) | Built-in on-device ~3B LLM (macOS 26+), Swift API, `@Generable` guided generation with constrained decoding | Zero-training reranker. Not trusted to write text freely, since it may paraphrase |
| macOS `NSSpellChecker` / `NLLanguageRecognizer` | Built-in Russian and English dictionaries and language ID | Free word-validity check for candidates and for spotting English |
| Russian frequency lists: [Leipzig Corpora](https://wortschatz.uni-leipzig.de/) (CC BY 4.0), [RNC frequency dictionary](https://ruscorpora.ru/en/corpus/main/frequency-dictionary) | Word frequencies, plus raw text | Candidate ranking, and raw text to build training data |
| Rule libraries ([translit-scala](https://awesome.ecosyste.ms/projects/github.com%2Fsparsetech%2Ftranslit-scala), [cyrtranslit](https://pypi.org/project/cyrtranslit/), [Russian-Translit](https://github.com/TranslitHQ/Russian-Translit)) | Fixed-scheme converters | Reference tables only; none handles mixed schemes |

### Training data
There's no large public parallel corpus of informal Russian translit, and Dakshina covers South Asian languages only. The standard workaround is **synthetic data**: take plain Russian text (Leipzig, Wikipedia) and romanize it with randomized, *mixed* schemes (GOST, scholarly `š/č/ž`, chat `sh/ch/zh`, `ya/ja/ia`, `'` or nothing for ь, occasional digits). Then mix in English words, URLs and numbers that must pass through unchanged. This gives unlimited (translit → Cyrillic) pairs for free. Your own corrections later become the most valuable data.

### macOS integration
| Approach | Experience | Cost / limits |
|---|---|---|
| **Menu bar app + global hotkey on selected text** | Select text, press a hotkey, it's replaced; press again to undo. Works in any app | Needs Accessibility permission to read and replace the selection, with a clipboard fallback. That's fine outside the App Store. Hotkey via Carbon `RegisterEventHotKey` or a `CGEventTap` ([notes](https://dev.to/quicopy/shipping-global-keyboard-shortcuts-on-macos-sandbox-the-part-apple-doesnt-document-57no)) |
| **"Convert last sentence" hotkey** | No selecting: it converts back to the start of the line or the last sentence break | Same as above, plus synthetic shift+arrow selection, which some apps handle oddly |
| **macOS Services menu item** | Right-click → Services → translitka | No Accessibility needed, but slow to reach (a shortcut can be assigned) |
| **Input method ([InputMethodKit](https://developer.apple.com/documentation/inputmethodkit))** | A "translitka" keyboard in the input menu that converts inline as you type, with a candidate popup | Most seamless, and hardest to build. Examples: [goftam](https://github.com/brettferdosi/goftam) (a transliterating IME, Persian), [IMKSwift](https://gitee.com/vChewing/IMKSwift). There are known quirks on recent macOS ([forum](https://developer.apple.com/forums/thread/789199)). Auto-conversion clashes with "not everything should be converted" |
| **Floating scratchpad (Spotlight-style)** | A hotkey opens a box: type, see Cyrillic live, Enter copies or pastes | Simple and robust, with no app-compatibility issues; one extra step |
| Raycast / Alfred / Shortcuts | Calls a CLI | Fastest prototype, but depends on those tools |

## 2. Core design idea (same for every option)

**Generate, then choose. Never let a model write freely.**

1. **Protect.** Regex passes mask URLs, emails, `@handles`, `#tags`, numbers, code-ish tokens, and CamelCase or ALL-CAPS brands. These are never touched.
2. **Generate candidates.** An editable rules file (YAML, not code) expands each word into a small set of possible Cyrillic spellings, e.g. `shodit` → {шодит, сходит}, and adds "keep as Latin" as one candidate.
3. **Choose.** A scorer picks the best path through the sentence. It uses dictionary validity, word frequency, your personal history, and context: an n-gram model, a small neural model, or an LLM picking an option.
4. **Learn.** When you fix an output, the fix is stored. The tool adjusts its rule weights (e.g. "this user writes `y` for ы, never for й") and keeps per-word overrides.

This makes the "words stay exactly as I wrote them" promise structural. Every output letter has to come from the input via the rules, so no model can invent or rephrase words.

## 3. Options

### Option A: Rules + dictionary + word n-gram (no neural net)
- Candidates from the rules file, then scoring with `NSSpellChecker` validity, Leipzig frequencies, and a small word-bigram/trigram model (KenLM-style, a few MB). English detection: the Latin word is a valid English word *and* its Cyrillic candidates are rare or invalid, or the neighbouring words are English.
- **Pros:** tiny, instant (<5 ms), fully predictable, easy to debug, no training.
- **Cons:** weaker on rare words, typos and real context ambiguity (`on`, `tot`); a lot of hand-tuning.

### Option B: Small specialist model trained on synthetic data (recommended core)
- Train a compact char-level model (a small transformer or distilled ByT5 of 10–60M parameters, or try ByT5-small first) on synthetic mixed-scheme pairs. Train in Python/PyTorch or MLX on the Mac; run with **MLX-Swift** or Core ML.
- Use it as the **scorer** over the candidate lattice from section 2, or as a generator with output restricted to the candidates. It also learns *when not to convert* (English/names) from the mixed-in examples.
- Fine-tune occasionally on your own corrections, which is the real "learns my habits".
- **Pros:** handles inconsistency and context well, roughly 10–50 ms per sentence, fully offline, works on any Apple Silicon Mac and macOS version.
- **Cons:** needs a training pipeline (a weekend of work plus GPU/M-chip hours), and model files of 20–200 MB.

### Option C: Apple Foundation Models as a referee
- Use Option A's candidates. For only the **ambiguous** spans, ask the built-in ~3B model to *choose* among them, using `@Generable` with an enum or index so it can't write anything else.
- **Pros:** no training, strong world knowledge (names, English vs Russian), and nothing to ship.
- **Cons:** needs macOS 26 with Apple Intelligence enabled, 100s of ms to seconds per call, can't be fine-tuned on your habits (adapters are possible but heavy), and the model can change across OS updates.

### Option D: Hybrid (A for the obvious, B for context, C optional)
- The fast path (A) handles about 90% of words that are unambiguous. B reranks the rest. C is an experimental toggle. This is likely the best end state, and it can be built in stages: A → B → C.

### Delivery on the Mac (pick one or two to start)
1. **Menu bar app (Swift) + hotkey on selection + "convert last sentence" + toggle-undo.** This matches "easy, but not everything gets converted": you decide what to convert.
2. **Floating scratchpad** for longer messages.
3. **Input method** later, as a power mode, once accuracy is proven.

### Language / stack
- **Swift** for the app: menu bar, hotkeys, Accessibility, `NSSpellChecker`, Foundation Models, MLX-Swift or Core ML. These are all native, with no runtime to bundle.
- **Python** only for offline work: synthetic data generation, training, evaluation, export.
- A shared rules file plus a test set of real sentences (yours) to measure every change.

## 4. Open questions to discuss
1. Which macOS version and chip are you on, and is Apple Intelligence enabled? This decides whether Option C is available.
2. Trigger style: manual hotkey only, or also an auto mode (input method) with a quick toggle?
3. Where do you mostly type (Telegram, browser, Notes, Slack)? Some apps make selection replacement awkward.
4. Do you use chat digits (`4`=ч, `6`=ш, `3`=з)? If yes, how should "numbers stay untouched" behave?
5. Can you share 50–200 real translit lines of your own? That's the calibration and evaluation set.
6. ё: always ё, always е, or follow the dictionary?
7. Personal use only (no App Store) is assumed. That allows Accessibility permission and simpler distribution.
