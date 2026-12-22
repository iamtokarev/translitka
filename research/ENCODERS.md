# Pretrained models for translitka

**Use the lightweight converter to decide which words stay in Latin. Consider RuBERT-tiny2 only when a Russian word has multiple plausible Cyrillic spellings.** This combination fixed six sentences on the spelling challenge and made no other changes across 134 synthetic messages. The six corrections came from deliberately ambiguous examples. There was no improvement on the 102 general and mixed-language messages.

## What changed

The same Latin spelling can require opposite decisions. With the full sentence in Latin, the lightweight converter chose `угол` both times. The Russian spelling pass kept `поверни за угол дома` and changed `мы купили угол для гриля` to `мы купили уголь для гриля`.

| Input | Lightweight choice | With RuBERT-tiny2 |
|---|---|---|
| `my kupili ugol dlya grilya` | угол | уголь |
| `nado brat s soboj pasport` | брат | брать |
| `ya smotryu v golubuyu dal` | дал | даль |
| `ya zabyl parol' ot pochty` | почти | почты |
| `on zabyl pobednyj gol` | забыл | забил |
| `ya zhdal tebya ves den'` | вес | весь |

It still missed `ребёнок ест кашу`, producing `есть`, and left `все` instead of `всё` in `у меня всё в порядке`. Some spelling targets depend on personal preferences. The proposed spelling pass cannot fix a missed language boundary such as `do` in `sick leave do pyatnicy`.

## Results by test set

Every cell counts complete, exact message matches, including punctuation, case, and whitespace. The original 70 are the earlier 46 exploratory and 24 follow-up cases. The new mixed-language stress set has 32 examples. The spelling set contains 16 pairs of Latin sentences, each pair using one ambiguous word in two contexts. No model was trained. These sets measure specific failure modes and are too small to estimate accuracy on personal messages.

| Method | Original 70 | Mixed stress 32 | Spelling pairs 32 |
|---|---:|---:|---:|
| Frequencies and local context | 61 | **27** | 15 |
| Same + RuBERT-tiny, bilingual | **64** | 26 | 15 |
| Same + RuBERT-tiny2, bilingual | 62 | 22 | **21** |
| Same + RuBERT-tiny2, Russian spelling only | 61 | **27** | **21** |
| Character BERT + CTC directly | 4 | — | — |
| Character BERT + CTC on selected Russian words | 23 | — | — |

The bilingual RuBERT-tiny pass fixed four original messages and broke one previously correct message. It reversed the two language decisions in `on segodnya on call`, producing `on сегодня он call`. On the stress set it changed `drug store` and `to do list`. The larger model also turned English `file` into `филе` when allowed to switch scripts.

Of the original 45 and additional 25 messages with explicitly marked strings, the lightweight and Russian-only methods preserved the counts of those strings in **67/70**, bilingual RuBERT-tiny in **65/70** and bilingual RuBERT-tiny2 in **59/70**. Counting occurrences does not guarantee their positions. The underlying converter still needs better English phrase detection.

## How the tests worked

- [Character BERT + CTC](https://huggingface.co/cointegrated/bert-char-ctc-en-ru-translit-v0) converted the full text with two blank positions between letters. Its tokenizer and the local decoder agreed on all 70 inputs at both one and two blanks. It capitalized words, added punctuation and converted English phonetically. The second version converted only words the baseline marked Russian, retained the baseline on invalid outputs and restored case. Both were weak.
- [RuBERT-tiny](https://huggingface.co/cointegrated/rubert-tiny) and [RuBERT-tiny2](https://huggingface.co/cointegrated/rubert-tiny2) scored a masked word inside the draft using the pretrained prediction layer. Each eligible word was scored independently against the same draft. No missing or mismatched model weights were reported. Only same-length, single-token choices were compared. No free text was generated.
- The bilingual version allowed Latin or Cyrillic. The Russian-only version froze every retained Latin word. Both kept the local draft unless the model favored a valid alternative by over 10 to 1 in relative model scores. This is a conservative heuristic, not a calibrated probability. The spelling pass could score only three of the original 70 messages with tiny2. The other messages used the baseline unchanged.
- The separate diagnostic supplied correct surrounding Cyrillic text and two possible spellings. Tiny2 chose correctly on 21/26 scorable sentences. Tiny could score only six and got five right. These diagnostics use the same pairs as the end-to-end Latin test, so they do not count as additional independent messages.
- Without the neighboring-word heuristic or override threshold, the bilingual scorers got 62/70 for tiny and 55/70 for tiny2. Russian-only scoring on the plain frequency draft got 54 and 53 respectively. Two targets were absent even from the full spelling candidate list, `šas` → `щас` and `zabil` → `забыл`. A ranking model alone cannot supply those variants.

## On-device cost

Two CPU threads on a 16 GB M2 Pro, one warm-up, one sequential pass per method. Memory is process peak RSS on macOS, including Python, runtime, dictionaries when used and model weights. Timings include skipped model calls. No browser, application launch, or Core ML timing is included.

| Method | Weight file | Peak process RSS | Median on original 70 | Median on spelling set |
|---|---:|---:|---:|---:|
| Local context | — | 212 MiB | 0.08 ms | 0.15 ms |
| Character CTC direct | 11 MB | 341 MiB | 4.12 ms | — |
| RuBERT-tiny bilingual + context | 48 MB | 527 MiB | 2.31 ms | 2.47 ms |
| RuBERT-tiny2 bilingual + context | 118 MB | 617 MiB | 4.24 ms | 4.69 ms |
| RuBERT-tiny2 Russian only + context | 118 MB | 614 MiB | 0.11 ms | 4.44 ms |

The Russian-only method's 95th percentile on the spelling set was 8.48 ms. Creating the Python runtime, loading the libraries and warming the model is much slower. The measured tiny2 setup inside Python took about five seconds. Avoid starting a new Python process for each shortcut. Assess native inference separately if the spelling improvement proves useful on personal inputs.

## Artifacts

The local, Git-ignored experiments directory contains the benchmark scripts, JSON outputs, checkpoints' revision identifiers and standalone comparison viewer. The viewer opens on the spelling pairs. The model weights and temporary environment were removed. The previous Qwen and browser results remain in [the first feasibility report](FEASIBILITY.md).
