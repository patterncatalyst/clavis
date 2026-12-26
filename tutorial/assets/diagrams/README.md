# Diagrams

Each figure is a pair: `name.svg`, embedded in a page through the
`excalidraw.html` include, and `name.excalidraw`, the editable source.

Both come from `../../scripts/generate_diagram.py`. Most figures have a
function in `../../scripts/diagrams.py`; nine early ones (`remediation-loop`,
`four-repos`, `java-pipeline-flow`, `multistage-build`, `airgap-transfer-gate`,
`emit-after-gate-chains`, `crc-vs-fips-split`, `productized-swap`,
`ai-remediation-overlay`) were generated once and are edited from their
`.excalidraw` source. Regenerate the rest from the `tutorial/` directory:

```sh
python3 -I scripts/diagrams.py           # every figure it defines
python3 -I scripts/diagrams.py <name>    # one figure
```

The catalogue is the site's Diagrams page, generated from the figures the
pages embed by `scripts/build_diagrams_page.py`. CI fails if it is out of date.
The deck uses PNG copies of these figures in `presentation/png/`.
