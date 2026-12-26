<!--
  Repository README for the tutorial site. Jekyll excludes this file from the
  built site (see _config.yml `exclude`), so it never renders as a page.
-->

# clavis tutorial site

The hands-on site for clavis: a closed-loop vulnerability-remediation supply
chain for OpenShift in regulated, FIPS and air-gapped environments.

**Live site:** https://patterncatalyst.github.io/clavis/

## What this is

A sequence of step-by-step modules that stand up the supply chain on OpenShift
Local and run it: bootstrap the platform, check the pins, build the Quarkus
image, run the Java pipeline, generate the SBOM, gate on RHACS, sign with
Tekton Chains, enforce signed-only admission, and build the FastAPI image
against the system OpenSSL. Concept pages cover the FIPS split, where the
pattern applies, Project Hummingbird, the productized Red Hat path and
AI-assisted remediation. Appendix A covers Lightwell remediated dependencies.

Each module states why it matters, shows a diagram, lists objectives, walks the
steps with the real output, and ends with a checkpoint.

## Prerequisites

OpenShift Local (CRC) on the OpenShift 4.22.14 bundle, `oc`, `tkn`, `cosign`,
`oras`, `roxctl` 5.0.2, and clones of the three other clavis repositories
beside this one. The "Start here" module lists versions, sizing and install steps.

## Reading the site locally

```sh
cd tutorial
bundle install
bundle exec jekyll serve
```

## Checks

CI runs the same commands:

```sh
bundle exec jekyll build --baseurl /clavis -d _ci/clavis
python3 scripts/check_links.py _ci /clavis      # no broken internal links
python3 scripts/check_modules.py _docs          # module spine, captions, Liquid in code
python3 scripts/test_check_modules.py           # tests for the checker
python3 -I scripts/build_diagrams_page.py .     # regenerate diagrams.html; CI fails if it changes
```

## Diagrams

Figures are paired `assets/diagrams/<name>.svg` and `.excalidraw` files made
with `scripts/generate_diagram.py`. Most have a function in
`scripts/diagrams.py`; nine early figures (the loop, the four repositories, the
Java pipeline and others) were generated once and are edited from their
`.excalidraw` source. Regenerate the rest:

```sh
python3 -I scripts/diagrams.py                 # every figure it defines
python3 -I scripts/diagrams.py lightwell-fit   # one figure
```

The Diagrams page (`diagrams.html`) is generated from the figures the pages
embed, so it always matches them.

## Layout

| Path | Contents |
| --- | --- |
| `_docs/` | Modules, concept pages and appendices (`NN-*.md`) |
| `_parts/` | Part landing pages |
| `_demos/` | One page per walkthrough demo step |
| `assets/diagrams/` | Paired `.svg` and `.excalidraw` figures |
| `scripts/` | Diagram generator, gallery builder and site checks |
| `_plans/` | Iteration plans and verification log (not published) |

## Status

Modules 3 to 11 were run on OpenShift Local 4.22.14 and quote the recorded
output. Module 12, the offline Python build, is published with no recorded run
yet. Modules 13 and 14, delivery with Argo CD and Argo Rollouts and the closing
re-scan, are drafts marked in-progress.

## License

Code is licensed under the Apache License 2.0 and written content under CC BY
4.0; see the repository root.
