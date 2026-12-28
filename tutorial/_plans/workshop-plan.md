---
title: "Workshop plan: chapters become hands-on modules"
render_with_liquid: false
---

# Workshop plan: chapters become hands-on modules

## Decision (owner, 2026-12-22)

The site reads as a design book: explanation, then status tables. It becomes a
hands-on workshop in the shape of the DDD observability workshop and the
TSSC workshop. This supersedes the earlier "separate workshop track
next to the concept chapters" plan: the chapters themselves become modules.

- Platform, Java lane, integrity, Python lane and delivery chapters become step
  modules. Orientation and the field chapters stay short and conceptual.
- Every module carries at least one diagram.
- A table stays only when the participant uses it during a step (which file to
  open, parameter values, the expected check results). Comparisons and
  inventories become diagrams; status grids are cut (they go stale: the scan
  gate chapter still said "needs a cluster" after the gate ran live).
- Stub chapters are never linked as if finished. A module with
  `status: in-progress` shows on the chapters page without a link.
- Every expected-output block is pasted from a real run on the cluster, taken
  while the module is written. No verification footers on reader pages; the run
  record goes in `reconciliation-plan.md`.

## Module spine

```
front matter: title, order, part, description, duration, label: "Module N", status
## Why this matters        <= 150 words, the problem this step solves
{% include excalidraw.html ... %}   Figure N.1 (one or more)
## Learning objectives     3-5 bullets, each an action the participant takes
## Before you start        prior module and one command that checks the state
## Step 1: <imperative>    1-3 sentences, a command block, an "Expected output"
                           block, then 1-3 sentences on what the output shows
## Step 2: ...
## Try it: <negative test> where the module has a control to break (gate, admission)
## Checkpoint              one command or script and its expected output
## For deeper coverage     books from the bibliography, upstream docs
```

`scripts/check_modules.py` enforces the spine in CI: for every doc with a
`label` of "Module N", there is a Learning objectives section, at least one
diagram include, at least one `## Step`, a Checkpoint, no "Verification status"
section, and no more than two tables. Conceptual chapters (label "Chapter")
need only the diagram.

## Module map (new order)

| # | Module | From | Kind | Live run needed |
|---|---|---|---|---|
| 0 | Start here: tools, OpenShift Local, the four repos | outline, demo prerequisites | hands-on | workstation only |
| 1 | The remediation loop | ch01 | concept | no |
| 2 | What runs where: CRC versus a FIPS cluster | ch02 | concept | no |
| 3 | Bootstrap the platform: operators, registry, identities | ch12, demo-01 | hands-on | fresh cluster |
| 4 | Read and check the pins | ch03 | hands-on | skopeo only |
| 5 | Build the Quarkus service image | ch04 | hands-on | local podman |
| 6 | Run the Java pipeline: Shipwright and Tekton | ch05, demo-02 | hands-on | yes |
| 7 | Generate and fetch the SBOM | ch08 | hands-on | yes |
| 8 | Gate on RHACS policy | ch09, demo-04 | hands-on + try it | yes |
| 9 | Sign with Tekton Chains and verify | ch10, ch13 | hands-on | yes |
| 10 | Enforce signed-only admission | ch14 | hands-on + try it | yes |
| 11 | The FastAPI service and system-OpenSSL crypto | ch06 | hands-on | local podman |
| 12 | Cross the transfer gate and build offline | ch07, demo-03 | hands-on + try it | yes, first Python run |
| 13 | Deliver with Argo CD and Rollouts | ch15, demo-05 | hands-on | yes, not built yet |
| 14 | Observe and close the loop | ch16, demo-06 | hands-on | yes, not built yet |
| 15 | FIPS: what OpenShift Local proves and what it cannot | ch11 | concept | no |
| 16-19 | Where clavis applies; Hummingbird; the productized path; AI-assisted remediation | ch18-21 | concept, trimmed | no |

The Java lane and the integrity controls come first because the Python lane
reuses the same gate, signing and admission, offline. Chapter 17 (the
walkthrough) folds into the Demos page, which stays as the run-it-in-one-go
path.

## New diagrams (one or more per module)

Existing: remediation-loop, four-repos, crc-vs-fips-split, multistage-build,
java-pipeline-flow, airgap-transfer-gate, emit-after-gate-chains,
productized-swap, ai-remediation-overlay.

New: workstation-and-cluster (0), platform-bootstrap-order (3),
pin-resolution (4), sbom-tag-by-digest (7), scan-gate-decision (8),
chains-sign-verify (9), admission-paths incl. break-glass (10),
openssl-boundary (11), offline-build-network (12), argo-canary-by-digest (13),
loop-closure-evidence (14).

## Slices (one commit each on the r01 branch, reviewed before commit)

A. Spine and site: `check_modules.py` + CI, chapters page (labels, duration,
   in-progress rows), outline rewritten as module 0, modules 1, 2, 4, 5, 11
   (local or no cluster).
B. Cluster modules 3, 6, 7, 8, 9, 10 with output from a fresh cluster
   (`crc delete` needs owner approval first).
C. Module 12: the first Python lane run, gate included.
D. Modules 13, 14 as the delivery and observability work lands.
E. Concept trims 15-19, Demos fold-in, then the deck.

## Status

| Slice | State |
|---|---|
| A | done, merged |
| B | done, merged: modules 3, 6-10 written from live runs on CRC 4.22.14 (2026-12-23, captures 00-43); new diagrams platform-bootstrap-order, sbom-tag-by-digest, scan-gate-decision, chains-sign-verify, admission-paths; modules 6 and 9 retitled (Run the Java pipeline, Sign with Tekton Chains) |
| Appendix A | Lightwell and clavis (concept): workshop track mapping, trust models, where it fits; diagrams lightwell-fit, signing-trust-roots; new Appendices part, `number` front matter overrides the displayed order |
| Appendix A detail | expanded to the full integration design (find candidate, Java and Python pin moves, provenance, retest, redeploy, Renovate, checklist); 10 new diagrams (12 on the page); deck section 09 added (clavis-r01.0.pptx, 50 slides) |
| Appendix B | dropped by the owner (2026-12-24); implementation moves to an internal project |
| C | done: module 12 written from a live run on CRC 4.22.14 (2026-12-28, captures in ~/.cache/clavis-run/m12). Hermetic build (owner decision): signed transfer bundle, ingest verify, clavis-transfer namespace, buildah under unshare with no network. First gate run failed on sqlite-libs CVEs in python-314-minimal; base bumped, passed, signed. New diagram hermetic-build-path. Dual review (0 BLOCK) fixes landed and re-run 2026-12-28 (captures in ~/.cache/clavis-run/m12b, run qhxzs after a second delta review): ingest verifies a private copy, key path resolved before entering the bundle, replay guard + key_id, publish takes only the last accepted bundle and re-unpacks it, strategy split pull/build/push with credential paths hidden from the build; airgap-transfer-gate and lane-inputs diagrams regenerated |
| D | not started |
| E | not started. Carry: deck.js still says "curated mirror"/"internal mirror" (Python lane notes, Lightwell section close); demo-03 script and page describe the mirror flow and call verify-bundle.sh with one argument (fix in the demo run) |

## Live-site link breakage (main, r00.0)

Reported 2026-12-23 from the published site. Root cause: links written as
`{% raw %}{{ '/docs/...' | relative_url }}{% endraw %}`. `raw` stops Liquid,
so the literal tag reaches kramdown: in prose it shows as `[text]({{ ...`, and
in a table its `|` also splits the cell. The branch's `check_links.py` run
against a build of origin/main reports 60 problems (39 unrendered links on
00-outline, 01, 02 and 03; 9 bare-number link texts on the examples index;
12 link texts naming a chapter number or an old title). The same checker on
the branch build: 42 pages, 0 broken, and CI runs it on every PR. The live
site is fixed when the r01 branch merges; nothing on main changes before then.
