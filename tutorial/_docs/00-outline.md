---
title: "Outline"
order: 0
part: "Orientation"
description: "The full table of contents: eight Parts and 22 chapters, in reading order."
---

clavis is a reference build of a closed-loop vulnerability-remediation supply chain. A CVE found in a running image is fixed in a connected Java build, carried across an air gap to a Python build, signed, scanned, and delivered to OpenShift through GitOps. The loop closes when the scanner confirms the fixed image is the one running.

This page lists every chapter in reading order. The Orientation and Foundations chapters give you the map and the pinned versions. The two lanes and the integrity Part walk real code in the sibling repos. The later Parts depend on a live cluster or are documentation only, and each chapter says which.

## How to read this site

Read Orientation first, in order. After that, the Parts are largely independent: take the Java lane, the Python lane, or the integrity chapters in whatever order your interest runs.

Every chapter ends with a *Verification status* line. Most of the material here has been checked statically (manifests lint, pins resolve, code reads correctly) and has not yet run end to end on a cluster. [What runs where]({% raw %}{{ '/docs/02-what-runs-where/' | relative_url }}{% endraw %}) explains the two claim types you will see on every step: **CRC-provable** and **needs-FIPS-cluster**. Chapters marked "Not yet written" are placeholders for delivery work that needs a running OpenShift Local cluster.

The runnable code does not live on this site. It lives in the build repos: [clavis-java](https://github.com/patterncatalyst/clavis-java), [clavis-python](https://github.com/patterncatalyst/clavis-python), and [clavis-gitops](https://github.com/patterncatalyst/clavis-gitops). Chapters link to specific files there.

## Contents

| Part | Chapter | What it covers | State |
|---|---|---|---|
| **Orientation** | [0. Outline]({% raw %}{{ '/docs/00-outline/' | relative_url }}{% endraw %}) | This page | Written |
| | [1. The remediation loop]({% raw %}{{ '/docs/01-the-remediation-loop/' | relative_url }}{% endraw %}) | The closed loop, the four repos, the two trust boundaries | Written |
| | [2. What runs where]({% raw %}{{ '/docs/02-what-runs-where/' | relative_url }}{% endraw %}) | CRC-provable versus needs-FIPS-cluster, and how to read the banners | Written |
| **Foundations** | [3. Survey and pins]({% raw %}{{ '/docs/03-survey-and-pins/' | relative_url }}{% endraw %}) | Pin discipline and the actual version and digest tables | Written |
| **The connected Java lane** | [4. Quarkus service and UBI image]({% raw %}{{ '/docs/04-quarkus-service-and-ubi-image/' | relative_url }}{% endraw %}) | The Java service and its multi-stage UBI build | Written |
| | [5. Shipwright and Tekton, Java]({% raw %}{{ '/docs/05-shipwright-and-tekton-java/' | relative_url }}{% endraw %}) | The build strategy and the pipeline around it | Written |
| **The air-gapped Python lane** | [6. FastAPI service and air-gap crypto]({% raw %}{{ '/docs/06-fastapi-service-and-airgap-crypto/' | relative_url }}{% endraw %}) | The Python service and crypto compiled against system OpenSSL | Written |
| | [7. Building with no network]({% raw %}{{ '/docs/07-building-with-no-network/' | relative_url }}{% endraw %}) | Hashed locks, the transfer gate, offline builds | Written |
| **Supply-chain integrity** | [8. SBOM with Syft]({% raw %}{{ '/docs/08-sbom-with-syft/' | relative_url }}{% endraw %}) | Generating the bill of materials in the pipeline | Written |
| | [9. The scan gate]({% raw %}{{ '/docs/09-the-scan-gate/' | relative_url }}{% endraw %}) | Failing the build on fixable CVEs | Written |
| | [10. Signing design]({% raw %}{{ '/docs/10-signing-design/' | relative_url }}{% endraw %}) | Key-based cosign and why the image is emitted after the gate | Written |
| | [11. FIPS: provable and deferred]({% raw %}{{ '/docs/11-fips-provable-and-deferred/' | relative_url }}{% endraw %}) | What can and cannot be shown without a FIPS cluster | Written |
| **Delivery on the cluster** | [12. CRC bootstrap and operators]({% raw %}{{ '/docs/12-crc-bootstrap-and-operators/' | relative_url }}{% endraw %}) | Standing up OpenShift Local and pinned operators | Needs a cluster |
| | [13. Chains signing, live]({% raw %}{{ '/docs/13-chains-signing-live/' | relative_url }}{% endraw %}) | Tekton Chains signing a real build | Needs a cluster |
| | [14. StackRox policy and admission]({% raw %}{{ '/docs/14-stackrox-policy-and-admission/' | relative_url }}{% endraw %}) | Policy-as-code and the admission check | Needs a cluster |
| | [15. Argo CD and Rollouts]({% raw %}{{ '/docs/15-argocd-and-rollouts/' | relative_url }}{% endraw %}) | GitOps delivery and canary promotion by digest | Needs a cluster |
| | [16. Observability]({% raw %}{{ '/docs/16-observability/' | relative_url }}{% endraw %}) | OpenTelemetry traces and metrics into Grafana | Needs a cluster |
| **The walkthrough demo** | [17. The walkthrough]({% raw %}{{ '/docs/17-the-walkthrough/' | relative_url }}{% endraw %}) | The end-to-end run, step by step | Needs a cluster |
| **In the field and productized paths** | [18. Where clavis applies]({% raw %}{{ '/docs/18-where-clavis-applies/' | relative_url }}{% endraw %}) | The class of engagement this pattern fits | Documentation only |
| | [19. Hummingbird]({% raw %}{{ '/docs/19-hummingbird/' | relative_url }}{% endraw %}) | Minimal hardened bases versus UBI, and the FIPS caveat | Documentation only |
| | [20. The productized path]({% raw %}{{ '/docs/20-the-productized-path-rhtap/' | relative_url }}{% endraw %}) | Mapping the hand-built pieces onto supported products | Documentation only |
| | [21. AI-assisted remediation]({% raw %}{{ '/docs/21-ai-assisted-remediation/' | relative_url }}{% endraw %}) | Where an AI proposer fits and where it must not | Documentation only |

## Verification status

*Verification status: <span class="status status--unverified">unverified</span>. This page is a table of contents. The thing to confirm on each release is that every link resolves and that each chapter's State column still matches its banner.*
