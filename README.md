# translitka

Type Russian in Latin letters, select a passage and convert it to Cyrillic in place on macOS. Conversion runs offline and only when you ask.

| You type | You get |
| --- | --- |
| `privet, kak dela?` | привет, как дела? |
| `privet Alex, ja budu v Zoom v 15:30` | привет Alex, я буду в Zoom в 15:30 |
| `poverni za ugol doma` | поверни за **угол** дома |
| `my kupili ugol dlya grilya` | мы купили **уголь** для гриля |

## Quick start

Requires an Apple silicon Mac, macOS 14+, Apple Command Line Tools and [mise](https://mise.jdx.dev/).

```sh
git clone https://github.com/iamtokarev/translitka.git
cd translitka
mise trust
mise install
mise run dev
```

The first run downloads dependencies and the model (about 121 MiB). This development build runs from the checkout. Keep it in place while the Service is installed.

1. Look for **Я** in the menu bar.
2. Select editable text and press **⌃⌥⌘T** (Control–Option–Command–T), or right-click and choose **Services → Convert with translitka**.
3. Review the result. Press **⌘Z** to undo in compatible editors.

Try the [local test page](tests/fixtures/editor.html) in Chrome. If the shortcut stops working after a rebuild, use the Services menu. Rich editors may change spacing or formatting.

## Teach it your spelling

Choose **Я → Correct last conversion…** and select a word. Saved rules match the exact spelling and capitalization in future conversions.

- **Prefer** favors `zabil` → `забыл` but allows `он забил гол` when the context fits.
- **Always keep** leaves a name like `GitHub` untouched.
- **Always replace** maps `šas` to `щас` every time.

Only confirmed rules are saved locally. The latest word pairs expire after five minutes, on the next conversion or when you quit. Use **Я → Remove dictionary entry** to forget a rule.

## Under the hood

A Swift Service sends the selection to a local Python worker. Word frequencies and nearby words help distinguish Russian from English. [RuBERT-tiny2](https://huggingface.co/cointegrated/rubert-tiny2) ranks ambiguous Cyrillic spellings on demand. The first scored conversion can take a few seconds. Names and mixed-language phrases can still be misread.

| Command | Purpose |
| --- | --- |
| `mise run dev` | Set up, build and launch |
| `mise run check` | Run Python and Swift tests |
| `mise run benchmark` | Compare 134 examples and measure speed and memory |
| `mise run stop` | Quit and unregister before moving or deleting the checkout |

See [model comparisons](research/ENCODERS.md), [browser trials](research/FEASIBILITY.md) and [dependency credits](NOTICE.md).
