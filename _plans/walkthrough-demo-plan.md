# Walkthrough demo build plan (feature/walkthrough-demo)

Modeled on `~/Dev/quarkus-optimization` (`_demos/` collection + `java-optimization-demos/*/demo.sh` + `presentation/PRESENTER-GUIDE.md`). Authored now; the live run needs CRC 5, so every page and script is marked not-yet-run until the cluster is up.

## The 6 demo steps (shared contract)

| N | slug | title | script | status |
|---|---|---|---|---|
| 01 | demo-01-bootstrap | Bring up the cluster | demo/demo-01-bootstrap.sh | CRC-provable |
| 02 | demo-02-build-sign-java | Build and sign, Java lane | demo/demo-02-build-sign-java.sh | CRC-provable |
| 03 | demo-03-airgap-python | Air-gap transfer and Python build | demo/demo-03-airgap-python.sh | CRC-provable (transfer simulated) |
| 04 | demo-04-scan-gate | Scan and admission gate | demo/demo-04-scan-gate.sh | CRC-provable |
| 05 | demo-05-deliver-canary | Deliver and canary rollout | demo/demo-05-deliver-canary.sh | CRC-provable |
| 06 | demo-06-observe-close | Observe and close the loop | demo/demo-06-observe-close.sh | CRC-provable; FIPS-module + no-bundled-crypto confirmations are needs-FIPS-cluster |

## Steps (disjoint file sets, parallel)

- **A — site plumbing**: `tutorial/_config.yml` (add `demos` collection, default layout `demo`), `tutorial/_layouts/demo.html` (clavis tokens), `tutorial/assets/css/site.css` (demo classes in amber palette), `tutorial/_includes/header.html` + `footer.html` (Demos nav), `tutorial/_demos/index.html` (table listing).
- **B — demo step pages**: `tutorial/_demos/demo-0N-*.md` (6), quarkus demo-02 format, front-matter contract below.
- **C — control scripts**: `demo/lib.sh`, `demo/demo-0N-*.sh` (6), `demo/run-all.sh`, `demo/DEMO-PREREQUISITES.md`, rewrite `demo/README.md`. shellcheck --severity=warning clean.
- **D — presenter guide**: `demo/PRESENTER-GUIDE.md` mapping 6 steps to the deck close (deck is S12, next).
- **E — chapter 17 overview**: rewrite `tutorial/_docs/17-the-walkthrough.md` to link `/demos/`, keep honest banner.

## demo page front-matter contract
`title, demo_number, status (CRC-provable|needs-FIPS-cluster), runtime, time, demo_script, run_command, cluster_required: true, prev_url/prev_title, next_url/next_title`

## Acceptance
- `cd tutorial && bundle exec jekyll build --baseurl ""` exits 0.
- /demos/ renders; 6 pages render; prev/next chain intact; Demos in nav.
- Every demo page + chapter 17 carries the not-yet-run (needs CRC 5) callout.
- `shellcheck --severity=warning demo/*.sh` clean.
- Voice: 0 ban-tier on new prose; no leaked codes (S#, Band N, Lightwell, meridien, B1-B4).
