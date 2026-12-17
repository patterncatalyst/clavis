# clavis

The umbrella repo for **clavis**, a public reference build of a closed-loop
vulnerability-remediation supply chain for regulated, FIPS, and partly
air-gapped environments.

A CVE found in a running image is remediated in a connected (low-side) Java
build, carried across an air gap to a Python build on the high side, and
delivered to OpenShift through a signed, scanned, GitOps-driven pipeline. The
loop closes when the fixed image is running and the scanner confirms it. The
codename means "key": the design turns on key-based cosign signing through
Tekton Chains, not keyless.

This repo holds the material that ties the project together and teaches it:

- **[`tutorial/`](tutorial/)** — the chapter-based tutorial site (Jekyll), the
  primary way to read and learn clavis end to end.
- **[`presentation/`](presentation/)** — the accompanying slide deck.
- **[`demo/`](demo/)** — the demo-control scripts that drive the walkthrough
  across the three build and delivery repos, step by step.

## The four repos

| Repo | Role |
|------|------|
| [clavis-java](https://github.com/patterncatalyst/clavis-java) | Connected, low-side build (Quarkus on UBI 10, OpenJDK 25). |
| [clavis-python](https://github.com/patterncatalyst/clavis-python) | Air-gapped, high-side build (FastAPI on UBI 10, Python 3.14). |
| [clavis-gitops](https://github.com/patterncatalyst/clavis-gitops) | Shared delivery: CRC bootstrap, Shipwright, Tekton Chains, StackRox, Argo CD and Rollouts, observability. |
| **clavis** (this repo) | Tutorial, presentation, and demo-control scripts. |

The three build and delivery repos are the runnable examples. This repo is the
front door: read the tutorial, run the demo, present the deck.

## Status

r00 is in progress. The build plan lives in
[`clavis-gitops/_plans/r00-plan.md`](https://github.com/patterncatalyst/clavis-gitops/blob/main/_plans/r00-plan.md).

## What runs where

clavis separates claims that a local OpenShift Local (CRC) cluster can prove
from claims that need a real FIPS-enabled cluster. The tutorial and demo mark
every step as **CRC-provable** or **needs-FIPS-cluster** so the reference stays
honest about what has been demonstrated.

## License

Code is licensed under the Apache License 2.0; see [LICENSE](LICENSE).
Written content is licensed under CC BY 4.0; see [LICENSE-docs.md](LICENSE-docs.md).
