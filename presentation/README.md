# Presentation

The clavis slide deck, built with the house deck tooling (`lgtm-presentation`:
Red Hat-branded 16:9 `.pptx` via `pptxgenjs`).

The talk walks the remediation loop from a found CVE to a re-scanned, confirmed
fix, then closes with the six-step walkthrough demo. The deck follows the
tutorial's arc and the talk structure in `../demo/PRESENTER-GUIDE.md`.

## Files

| Path | Contents |
| --- | --- |
| `deck.js` | The deck builder (one block per slide). |
| `deck-helpers.js` | House helper library (fonts, color, slide helpers). |
| `assets/` | Cover and divider panels, Red Hat logos. |
| `png/` | Diagram PNGs, converted from the tutorial's paired SVGs. |
| `clavis-r00.0.pptx` | The built deck (32 slides). |

## Build

```sh
cd presentation
npm install
export NODE_PATH="$(npm root -g):$(pwd)/node_modules"
node deck.js
```

The diagram PNGs are generated from `../tutorial/assets/diagrams/*.svg` with
`lgtm-diagram-generator`'s `svg_to_png.py`; regenerate them if the source
diagrams change.

## Status

Built (r00.0), 32 slides with speaker notes on every slide. The demo it closes
with has not been run live yet (needs CRC 5), so the deck frames the walkthrough
as the run to perform, not as measured results. Timings in the presenter guide
are estimates until the first live run.
