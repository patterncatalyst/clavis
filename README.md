# clavis

The umbrella repository for **clavis**, a public reference build of a
closed-loop vulnerability-remediation supply chain for OpenShift in regulated,
FIPS and air-gapped environments.

**Live site:** https://patterncatalyst.github.io/clavis/

A CVE found in a running image is remediated in a connected (low-side) Java
build, carried across an air gap to a Python build on the high side, and
delivered to OpenShift through a signed, scanned, GitOps-driven pipeline. The
loop closes when the fixed image is running and a re-scan of its digest comes
back clean. The codename means "key": signing uses a key held on the cluster
through Tekton Chains, so verification works with no network.

This repository ties the project together and teaches it:

| Path | Contents |
|---|---|
| [`tutorial/`](tutorial/) | The hands-on site (Jekyll): step-by-step modules, concept pages, and appendices including Lightwell remediated dependencies |
| [`presentation/`](presentation/) | The slide deck and its builder |
| [`demo/`](demo/) | The six-step walkthrough scripts and the presenter guide |
| [`docs/RENOVATE.md`](docs/RENOVATE.md) | Setting up Renovate, and the token it needs, on your own forks |

## The four repositories

| Repository | Role |
|---|---|
| [clavis-java](https://github.com/patterncatalyst/clavis-java) | Connected, low-side build: Quarkus on UBI 10 with the Red Hat build of OpenJDK 25 |
| [clavis-python](https://github.com/patterncatalyst/clavis-python) | Air-gapped, high-side build: FastAPI on UBI 10 with Python 3.14 |
| [clavis-gitops](https://github.com/patterncatalyst/clavis-gitops) | Shared delivery: pinned operators, Tekton Chains settings, RHACS policies, admission and network policies, tool images |
| **clavis** (this repository) | Tutorial site, presentation and demo scripts |

The three build and delivery repositories hold the runnable code. Start here:
read the site, run the modules, present the deck.

## Status

- Modules 3 to 12 (platform bootstrap, the Java lane, SBOM, scan gate, Chains
  signing, signed-only admission, the FastAPI image, the air-gapped Python
  build) were run on OpenShift Local 4.22.14, and each module quotes the
  recorded output.
- Delivery with Argo CD and Argo Rollouts, and closing the loop with a
  re-scan, are still being written.
- The walkthrough demo scripts have not been run end to end.
- The Lightwell appendix is an integration design; it has not been run against
  the Lightwell repositories.

## What runs where

clavis separates what OpenShift Local (CRC) can prove from what needs a
FIPS-mode cluster. The site and the demo label every step **CRC-provable** or
**needs a FIPS cluster**: CRC cannot be installed with `fips: true`, so the
FIPS module check and the Java TLS 1.3 handshake under FIPS stay in the second
group until they run on such a cluster.

## License

Code is licensed under the Apache License 2.0; see [LICENSE](LICENSE).
Written content is licensed under CC BY 4.0; see [LICENSE-docs.md](LICENSE-docs.md).
