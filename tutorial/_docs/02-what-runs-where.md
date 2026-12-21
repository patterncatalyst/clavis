---
title: "What runs where"
order: 2
part: "Orientation"
description: "Which clavis claims a local OpenShift Local cluster can prove, which need a real FIPS-enabled cluster, and how to read the banners."
duration: 15 minutes
---

## Learning objectives

By the end of this chapter you can:

- Sort any clavis claim into **CRC-provable** or **needs-FIPS-cluster**.
- Explain why OpenShift Local cannot run a FIPS-mode cluster.
- Read a chapter's banner and verification footer to see how far a claim has been checked.
- Name the static checks that stand in for what a cluster would prove.

## Diagram

{% raw %}{% include excalidraw.html file="crc-vs-fips-split" alt="Two columns. Left, CRC-provable: build, sign, scan, deliver, observe. Right, needs a FIPS cluster: FIPS module active, Java TLS handshake under the FIPS filter, and no bundled crypto for CMVP." caption="Figure 2.1: What a local cluster proves and what needs a FIPS cluster" %}{% endraw %}

## Why this matters

A reference build that claims FIPS compliance without a FIPS cluster is quietly misleading. clavis targets regulated environments, so the cost of an overclaim is real. The project draws one line and keeps to it: it states what it has demonstrated, what it has only read correctly, and what it cannot show on the hardware at hand.

This chapter sets the vocabulary the later chapters use.

## The two claim types

**CRC-provable.** OpenShift Local (CRC) runs a single-node OpenShift cluster on a workstation. Anything that works the same on a non-FIPS cluster can be demonstrated there: a Shipwright build producing a digest, a Syft SBOM, a scan that fails on a fixable CVE and passes when clean, a signature verified with `cosign verify --key`, an Argo CD sync, a canary promoted by digest, and traces arriving in Grafana.

**Needs-FIPS-cluster.** CRC cannot start with `fips: true`, so nothing that depends on the FIPS cryptographic module being active can be shown there. That covers three claims:

| Claim | Why CRC cannot show it |
|---|---|
| The FIPS provider is active and weak algorithms are unreachable | The check inspects the running module. Without FIPS mode there is no module state to inspect. |
| Java TLS 1.3 succeeds under the FIPS filter with the post-quantum hybrid group excluded | The failure the exclusion avoids only occurs when the FIPS security filter is in force. |
| The image carries no bundled cryptography | The certification boundary is the platform module. Whether the image stays inside that boundary is a statement about a FIPS deployment. |

Some pieces of the third claim have a static half. A check that the Containerfile starts from UBI only and vendors no crypto wheels reads files and needs no cluster, so it is CRC-provable. What it cannot show is that the deployed image behaves inside a validated module.

## Where each piece executes

The claim split is about the cluster. The repo split is about which lane runs what, and it determines which inputs each piece may touch.

| Piece | Lives in | Runs on | Inputs it may use |
|---|---|---|---|
| Quarkus service, Shipwright build, Tekton pipeline (SBOM, scan gate, emit) | `clavis-java` | Connected side | Public registries and dependency feeds, with digest-pinned base images |
| Transfer gate (`verify-bundle.sh`) | `clavis-python` | The boundary, on ingest | A bundle with a checksum manifest and a detached signature, checked against a pre-trusted public key |
| FastAPI service, air-gap build strategy, Tekton pipeline | `clavis-python` | Air-gapped side | Only the internal mirrors that the verified bundle populated |
| Operators, signing, scanning, Argo CD and Rollouts, observability | `clavis-gitops` | The cluster | Desired state committed to the repo |

Both build repos use the same pipeline stages: create the build, wait for it, generate an SBOM, scan, and emit the image. The difference is where the inputs come from. The Python lane's build strategy is a separate air-gap variant, and its builder image is mirrored internally rather than pulled from a public registry.

Two consequences follow. First, a pass on the connected side says nothing about the air-gapped build, because the same code runs against different inputs. Second, the transfer gate is the only place that lets bytes cross, so its checks (signature first, then every checksum, rejecting the whole bundle on any mismatch) carry the trust of everything the high side builds. It is currently a skeleton that shows that shape and has not been exercised against a real bundle.

## How to read the banners

Each chapter carries two signals.

A **callout banner** appears on deferred material. A chapter titled "Not yet written, needs a live cluster" describes delivery that depends on OpenShift Local running the full operator set. Nothing in it should be read as a captured result.

The italic **Verification status** footer closes every chapter. It carries one of the status labels and names the highest-risk thing to confirm on a real run. Today most chapters read "unverified" because the manifests and code have been read and linted but not exercised on a cluster. The footer tells you what observation would change that label.

In practice: when a step says CRC-provable, expect it to work on a workstation once the cluster is up. When it says needs-FIPS-cluster, treat the description as the design and the pass condition as unmet.

## How it works

The split shapes the code as well as the labels. Two choices follow from it.

First, the FIPS-sensitive behaviour is isolated in self-test endpoints. The Java service exposes `/crypto-selftest` and `/tls-selftest`, and the Python service has a matching crypto self-test, so the needs-FIPS-cluster assertions can be run later by calling an endpoint, without rebuilding anything. On CRC those endpoints still start and return, but their FIPS assertions cannot pass, and the tutorial says so.

Second, the static checks carry as much weight as they can. Every manifest image is pinned by digest, the Containerfiles draw only from UBI, and the lock files are fully hashed. A script can verify each of those by reading files, which is why they sit on the provable side. [Survey and pins]({% raw %}{{ '/docs/03-survey-and-pins/' | relative_url }}{% endraw %}) lists them.

One limit applies to the provable side as well. A single-node CRC cluster is tight on memory once the build engine, pipeline, signer, scanner, registry, and observability stack all run together, so the walkthrough is phased: build and sign, then scan, then deliver and observe, tearing down heavy parts between phases. Provable here means provable in phases on a sized-up workstation, not all at once on defaults.

## What you learned

- Claims split into CRC-provable and needs-FIPS-cluster, and CRC cannot run FIPS mode.
- The three FIPS claims are an active module, the Java TLS handshake under the FIPS filter, and no bundled crypto.
- Banners mark deferred material and the Verification status footer says how far each chapter has been checked.
- Self-test endpoints and static digest, base-image, and hash checks keep the unprovable part small.

Next, [Survey and pins]({% raw %}{{ '/docs/03-survey-and-pins/' | relative_url }}{% endraw %}) lists the exact versions and digests everything else rests on.

## For deeper coverage

- *Cryptographic Module Validation Program* documentation at csrc.nist.gov for what a validated module boundary means.
- Red Hat's RHEL documentation on switching the system to FIPS mode, for the platform side of the claim.
- [FIPS: provable and deferred]({% raw %}{{ '/docs/11-fips-provable-and-deferred/' | relative_url }}{% endraw %}) in this tutorial for the full treatment of each needs-FIPS-cluster claim.

---

*Verification status: <span class="status status--unverified">unverified</span>. The split is a design statement. Confirm the CRC-provable column by running each step on a cluster, and the other column by running the self-test endpoints on a cluster started with FIPS enabled.*
