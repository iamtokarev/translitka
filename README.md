# translitka

Type Russian in Latin letters, select a passage and convert it to Cyrillic in place on macOS. Conversion runs offline and only when you ask.

| You type | You get |
| --- | --- |
| `privet, kak dela?` | привет, как дела? |
| `privet Alex, ja budu v Zoom v 15:30` | привет Alex, я буду в Zoom в 15:30 |
| `poverni za ugol doma` | поверни за **угол** дома |
| `my kupili ugol dlya grilya` | мы купили **уголь** для гриля |

## Quick start

Build locally on an Apple silicon Mac with macOS 14+, Apple Command Line Tools and [mise](https://mise.jdx.dev/).

```sh
git clone https://github.com/iamtokarev/translitka.git
cd translitka
mise trust
mise install
mise run install
```

This builds, checks and opens `~/Applications/translitka.app`. The app includes Python and RuBERT-tiny2 (about 710 MiB total). Only the first build needs downloads. The installed app runs independently of the checkout and is signed locally for personal use.

1. Launch **translitka** from Spotlight or Finder. Choose **Я → Settings…** for Launch at Login, model status and dictionary management.
2. Select editable text and press **⌃⌥⌘T** (Control–Option–Command–T), or right-click and choose **Services → Convert with translitka**.
3. Review the result. Press **⌘Z** to undo in compatible editors.

Try the [local test page](tests/fixtures/editor.html) in Chrome. If the shortcut stops working after a rebuild, use the Services menu. Rich editors may change spacing or formatting.

## Teach it your spelling

Choose **Я → Correct last conversion…** and select a word. Saved rules match the exact spelling and capitalization in future conversions.

- **Prefer** favors `zabil` → `забыл` but allows `он забил гол` when the context fits.
- **Always keep** leaves a name like `GitHub` untouched.
- **Always replace** maps `šas` to `щас` every time.

The latest word pairs expire after five minutes, on the next conversion or when you quit. Saved rules live in `~/Library/Application Support/translitka/dictionary.json` and survive app updates.

## Updates and removal

Run `mise run install` from an updated checkout to replace the app. To uninstall, disable Launch at Login, quit from the Я menu and move the app to Trash. The dictionary stays on your Mac.

## Under the hood

A Swift Service sends the selection to a local Python worker. Word frequencies and nearby words help distinguish Russian from English. [RuBERT-tiny2](https://huggingface.co/cointegrated/rubert-tiny2) ranks ambiguous Cyrillic spellings on demand. The first scored conversion can take a few seconds. Names and mixed-language phrases can still be misread.

| Command | Purpose |
| --- | --- |
| `mise run build` | Build and test `.build/translitka/release/translitka.app` |
| `mise run check:installed` | Verify the installed app and its macOS Service with sample text |
| `mise run dev` | Run from source, using a separate Dev menu item if the app is installed |
| `mise run check` | Run Python and Swift tests |
| `mise run benchmark` | Compare 134 examples and measure speed and memory |
| `mise run stop` | Quit and unregister the development Service only |

See [model comparisons](research/ENCODERS.md), [browser trials](research/FEASIBILITY.md) and [dependency credits](NOTICE.md).
