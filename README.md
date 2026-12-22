# translitka

Convert selected Russian translit in place on an Apple silicon Mac. Type normally, select the words to change, then press **Control–Option–Command–T** (⌃⌥⌘T) or right-click and choose **Services → Convert with translitka**. Use **Command–Z** to undo in compatible editors.

| Selection | Result |
| --- | --- |
| `privet, kak dela?` | привет, как дела? |
| `poverni za ugol doma` | поверни за угол дома |
| `my kupili ugol dlya grilya` | мы купили уголь для гриля |
| `privet Alex, ja budu v Zoom v 15:30` | привет Alex, я буду в Zoom в 15:30 |

## Start from a checkout

Use macOS 14 or newer on Apple silicon with Apple Command Line Tools (including Swift) and [mise](https://mise.jdx.dev/). Run from the repository root. Review `mise.toml` before trusting it.

```sh
mise trust
mise install
mise run dev
```

The first run needs internet access to install the pinned Python and uv tools, create `.venv` from `uv.lock`, and download the pinned model to `.models/rubert-tiny2` (about 121 MiB). Setup checks the tokenizer and masked prediction weights locally. The Service runs offline and needs no shell activation or llama.cpp server.

Look for **Я** in the menu bar. The development bundle at `~/Library/Services/TranslitkaDev.service` points to this checkout. Keep the checkout in place. Run `mise run dev` after code changes. Stop the old checkout before moving it. To change the shortcut, find **Convert with translitka** in System Settings → Keyboard → Keyboard Shortcuts → Services.

## Teach a spelling

Within five minutes, choose **Я → Correct last conversion…**. Select the numbered occurrence, enter a Cyrillic word if applicable, and save. Rules apply to future occurrences of the exact Latin spelling, including capitalization. Saving again replaces that rule.

| Mode | Example | Behavior |
| --- | --- | --- |
| Prefer (default) | zabil → забыл | Favor the saved spelling. Strong context can still select забил in `on zabil gol`. |
| Always keep | GitHub | Keep the exact input. |
| Always replace | šas → щас | Use the saved Cyrillic word even if another spelling scores higher. |

Use **Я → Remove dictionary entry** to forget a rule. The app keeps the latest word pairs in memory until the next request, five minutes or quit. Only confirmed rules are saved, in `~/Library/Application Support/translitka/dictionary.json`. Back up this file before removing or editing it manually.

## How conversion works

The Swift Service reads the private selection pasteboard. It sends a UTF-8 JSON line to one local Python child over pipes. The worker splits the text into spans, locks literals and explicit overrides, ranks Latin and Cyrillic options using word frequencies and neighboring words, then freezes the Latin decisions. It ranks eligible single-token Cyrillic alternatives with RuBERT-tiny2. Each masked word sees the same draft, bounded to its line and up to 96 tokens per side. An alternative needs greater than 10 to 1 odds to replace the draft.

No keystroke monitoring, shared clipboard automation, remote inference or message logging. Simple selections can skip the weights. The first scored request can take several seconds. The helper exits after ten idle minutes. Swift validates the request ID, ordered edits and literal bytes before writing. Limits are 16 KiB of input, 512 editable words and a 20-second worker deadline within a 30-second Service timeout.

## Development and recovery

| Command | Effect |
| --- | --- |
| `mise tasks ls` | List tasks. |
| `mise run setup` | Sync locked dependencies and verify the model. Reuse existing files. |
| `mise run dev` | Run setup, build, register and launch the development bundle. |
| `mise run check` | Run Python regression tests, compile the app, and test Swift and worker integration. |
| `mise run benchmark` | Compare outputs to both the intended text and prototype, report timing and peak process memory. |
| `mise run stop` | Quit and unregister this checkout's Service. Quitting from the menu alone leaves registration in place. |
| `mise run clean` | Stop and remove generated native builds. Keep the environment and model. |
| `mise run model:remove` | Stop and remove only this project's model cache. The next setup downloads it again. |

On failure check **Я!** for a short error. A failed worker is discarded. Retry the original selection, shorten it if necessary, or run `mise run dev` to restore missing files. For damaged weights, use `mise run model:remove` followed by `mise run dev`. For a dictionary read error, check the JSON file before restarting. No cleanup task erases the dictionary. To uninstall, stop the Service before removing the checkout.

## Verification and limits

Open [the local editor fixture](tests/fixtures/editor.html) in Chrome. Try both triggers on the textareas and undo once per conversion. Both worked in the initial Chrome test. After unregistering and rebuilding the Service, the shortcut did not consistently trigger in the automated browser session. If the shortcut does nothing, use **Services → Convert with translitka**, which worked after the rebuild.

Click **Select middle phrase**, convert and inspect the HTML below the rich editor. Chrome preserved the surrounding bold and italic text but changed the preceding space to a nonbreaking space. Undo restored the original. The Service returns plain text, so formatting inside a selection may be lost. Other editors, including messengers, need separate validation.

The synthetic benchmark reproduces all 134 recorded prototype outputs. Exact matches against intended text were 38/46 initial, 23/24 follow-up, 27/32 mixed and 21/32 spelling cases. Six spelling cases improved over the statistical draft. Marked spans stayed in place in 67/70 cases. The misses involved `ok`, `I'm on my way!` and `no problem`. Names, language boundaries, apostrophes and ambiguous spellings are best guesses. Unrelated text on the same line can change the ranking. Check before sending.

See [the encoder research](research/ENCODERS.md) and [feasibility trials](research/FEASIBILITY.md) for background. Runtime and tests need no files from the ignored experiments directory.

## Credits

Setup retains the model card for [cointegrated/RuBERT-tiny2](https://huggingface.co/cointegrated/rubert-tiny2/tree/e8ed3b0c8bbf4fb6984c3de043bf7d2f4e5969ae) (MIT). Installed packages retain their distribution notices. [wordfreq](https://github.com/rspeer/wordfreq#license) by Robyn Speer uses Apache 2.0 for code and includes CC BY-SA 4.0 data. Its sources include Google Books Ngrams, Leeds Internet Corpus, Wikipedia, ParaCrawl, OpenSubtitles and freely available SUBTLEX word lists by Marc Brysbaert and colleagues. See the installed wordfreq distribution metadata for full attribution.
