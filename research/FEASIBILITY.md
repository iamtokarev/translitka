# translitka feasibility trials

**Start with a keyboard-bound macOS Service and a lightweight local converter.** On this 16 GB M2 Pro, the frequency-based converter with a small amount of surrounding context matched 38 of 46 initial messages and 23 of 24 fresh messages. The closest Qwen3.5 configuration on the fresh set was the 2B model reviewing a draft, with 22 of 24. A one-message difference is weak evidence. The extra memory, delay and risk of changing English make the simpler option a better starting point.

## What worked in Comet

I registered a temporary Swift Service in the user Services folder. It only accepted the exact text `privet, kak dela?` and returned `привет, как дела?`. This isolated the browser interaction from conversion quality. The Service and local inference servers have been removed or stopped.

| Test on a local page | Observed result |
|---|---|
| Select a textarea and press Control–Option–Command–T | Replaced the selection in place. Command–Z restored it in one step. |
| Right-click selected textarea text and choose Services → Translitka Probe | Same replacement and one-step Undo. |
| Select just the middle phrase in a rich editable field | The shortcut replaced only the words in the middle. Both surrounding words remained. Command–Z restored the original. |
| Compare whitespace in the rich field | Comet's accessibility text exposed nonbreaking spaces at the two selection boundaries after replacement. Undo restored ordinary spaces. Verify exact whitespace and formatting before promising rich-text fidelity. |

This was a real browser test with a fixed response. The full converter was benchmarked separately. No other browser or messenger has a verified result. An ordinary temporary app bundle appeared in Launch Services but did not expose a working text Service in this trial. The per-user service bundle did. The proposed shortcut remains configurable. Option–T was not tested.

## Conversion quality

Each cell counts messages that matched the target exactly, including case, whitespace, symbols and punctuation. The first 46 examples were used for exploration. The 24 fresh cases were written after the contextual rule was fixed. Both sets are synthetic, informed by the examples in the discussion. They do not measure accuracy on personal chat history. Some targets are conventions to confirm, especially `šas` → `щас`, `zabil` → `забыл`, `ok` and `ё`.

| Method | Initial / 46 | Fresh / 24 | Initial median, warm |
|---|---:|---:|---:|
| Russian and English word frequencies | 33 | 20 | 0.08 ms |
| Frequencies with neighboring words | **38** | **23** | **0.15 ms** |
| Qwen3 1.7B Q8_0, direct / constrained / review | 12 / 23 / 36 | — | 121 / 148 / 117 ms |
| Qwen3 4B Q4_K_M, direct / constrained / review | 19 / 34 / 38 | — | 218 / 217 / 202 ms |
| Qwen3.5 0.8B Q4_K_M, direct / constrained / review | 12 / 23 / 31 | 9 / 13 / 16 | 102 / 112 / 120 ms |
| Qwen3.5 2B Q4_K_M, direct / constrained / review | 20 / 33 / 36 | 9 / 19 / 22 | 156 / 178 / 213 ms |
| Qwen3.5 4B Q4_K_M, direct / constrained / review | 27 / 37 / 34 | 11 / 20 / 20 | 413 / 370 / 464 ms |

**Direct** gave the model instructions, four examples and the selection. **Constrained** used the same prompt and restricted each word to a short list of plausible Cyrillic forms plus the original. **Review** supplied a frequency-based draft, narrowed the alternatives and skipped inference when there was no choice. The separate lightweight context experiment used nearby English words as evidence for keeping ambiguous Latin text and protected title-case units after numbers. It did not use an LLM or personal overrides.

The 2B reviewer changed `my favorite song` to `мы favorite song` and `on site` to `он ситэ` on the fresh set. The lightweight method preserved both, but left `do` in Latin in `ya na sick leave do pyatnicy`. On the initial set, the 4B direct model rewrote both test URLs and changed `password` to `пароль`. The lightweight method also has real failures, including `I'm он my way!`, `я забил password от GitHub` and `мы едем на more`.

Among messages with explicit protected strings, the lightweight method preserved their occurrence counts in 27/29 initial and 16/16 fresh cases. The 2B reviewer did so in 23/29 and 14/16. This check is weaker than an exact match and cannot detect every displacement. The 24 fresh examples included four all-English controls. Both methods kept all four intact.

## Cost on the Mac

| Component | Peak resident process memory | Initial startup |
|---|---:|---:|
| Lightweight Python process | 208 MiB | 0.59 s through first conversion |
| Qwen3.5 0.8B server | 0.76 GiB | 1.35 s to ready |
| Qwen3.5 2B server | 1.48 GiB | 1.87 s to ready |
| Qwen3.5 4B server | 2.84 GiB | 2.70 s to ready |

These are process high-water marks reported by macOS, not total system or GPU memory. The model rows exclude the Python client. Startup used available file caches. Warm latency is a single sequential pass after warm-up, includes local socket overhead and any inference skips, and excludes the browser. The lightweight result includes cached word lookups. A native app's performance remains unmeasured.

## Next design decisions

- Keep the shortcut and right-click entry on the same Service. Replace only selected text, and keep the original message available through standard Undo.
- Copy literal spans from the original buffer. Keep an option to leave each ambiguous word in Latin. Avoid spelling correction, translation and unrestricted generation.
- Let the user save preferred spellings and exact names locally. A correction to one occurrence of `on` should not apply globally. Test personal writing before deciding whether a model is worth shipping.
- Treat formatting in rich editors as an open issue. All browser tests here used Comet, and messenger compatibility remains open.

## Reproduction notes

The ignored local experiments folder contains the inputs, expected results, per-message outputs and timings, Swift probe and HTML comparison. It is intentionally outside Git. The model server was llama.cpp from the installed Ollama bundle, build 39febd2ad, with one slot, 2,048 tokens of context, thinking disabled, temperature zero, seed 42 and a 120-token generation limit. Each model ran alone on a private Unix socket. The text scorer used [wordfreq 3.1.1](https://github.com/rspeer/wordfreq). The Qwen3.5 GGUF downloads were [0.8B](https://huggingface.co/unsloth/Qwen3.5-0.8B-GGUF), [2B](https://huggingface.co/unsloth/Qwen3.5-2B-GGUF) and [4B](https://huggingface.co/unsloth/Qwen3.5-4B-GGUF). All five benchmark model caches were removed after use.
