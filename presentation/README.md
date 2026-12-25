# Presentation

The clavis slide deck, built with the house deck tooling (`lgtm-presentation`:
Red Hat-branded 16:9 `.pptx` via `pptxgenjs`).

The talk walks the remediation loop from a found CVE to a re-scanned, confirmed
fix, runs the six-step walkthrough demo, and closes with a section on Lightwell
remediated dependencies: where a backported fix enters the loop, how each lane
moves the pin, and how the change is retested and redeployed. The deck follows the
tutorial's arc and the talk structure in `../demo/PRESENTER-GUIDE.md`.

## Files

| Path | Contents |
| --- | --- |
| `deck.js` | The deck builder (one block per slide). |
| `deck-helpers.js` | House helper library (fonts, color, slide helpers). |
| `assets/` | Cover and divider panels, Red Hat logos. |
| `png/` | Diagram PNGs, converted from the tutorial's paired SVGs. |
| `clavis-r01.0.pptx` | The built deck (51 slides). |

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

Built (r01.0), 51 slides with speaker notes on every slide. The Lightwell
section presents the integration design from the tutorial's appendix; it has
not been run against the Lightwell repositories. A closing slide maps each
stage to the Red Hat product behind it. The walkthrough demo
has not been run live end to end yet, so the deck frames the walkthrough
as the run to perform; it quotes no measured results. Timings in the presenter guide
are estimates until the first live run.
