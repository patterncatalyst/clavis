---
title: "What runs where"
description: "Which steps OpenShift Local can prove, which need a FIPS-enabled cluster, and which inputs each lane is allowed to touch."
duration: 10 minutes
order: 2
part: "Orientation"
label: "Chapter"
kind: concept
permalink: /docs/what-runs-where/
---

## Learning objectives

By the end of this chapter you can:

- Sort any step in this workshop into one that OpenShift Local proves and one that needs a FIPS-enabled cluster.
- Say which inputs the connected lane, the air-gapped lane and the cluster may use.
- Explain why the transfer gate carries the trust of everything the air-gapped side builds.

## Why this matters

clavis targets regulated environments, so a claim it cannot show is a claim it must not make. You run every hands-on module on OpenShift Local, a single-node cluster on your workstation. That cluster runs the whole supply chain, but it cannot start in FIPS mode, so a few properties stay out of reach. Knowing which ones before you start tells you what a green checkpoint means and what it does not.

{% include excalidraw.html file="crc-vs-fips-split" alt="Two columns. Left, provable on OpenShift Local: build, sign, scan, deliver, observe. Right, needs a FIPS cluster: FIPS module active, Java TLS handshake under the FIPS filter, and no bundled crypto for CMVP." caption="Figure 2.1: What OpenShift Local proves and what needs a FIPS cluster" %}

## What OpenShift Local proves

Anything that behaves the same on a non-FIPS cluster runs here, and every hands-on module ends with a checkpoint that shows it: a Shipwright build that produces a digest, an SBOM stored next to that digest, a scan gate that stops a build with a fixable CVE, a Tekton Chains signature that verifies with `cosign verify --key`, an admission policy that refuses an unsigned image, an Argo CD sync and a canary promoted by digest.

## What needs a FIPS cluster

OpenShift Local has no `fips: true` install option. Three claims depend on the FIPS cryptographic module being active, so they wait for a real FIPS cluster:

- **The FIPS provider is active and weak algorithms are refused.** The check reads the running module's state, and without FIPS mode there is none to read.
- **Java completes a TLS 1.3 handshake under the FIPS security filter.** The failure that the post-quantum group exclusion avoids only happens when the filter is enforced.
- **The image stays inside the platform's validated module.** The static half of this one runs anywhere: the Containerfiles start from UBI and the Python lane vendors no crypto wheels, which a script confirms by reading files.

Both services expose self-test endpoints (`/crypto-selftest` and `/tls-selftest` in Java, a crypto self-test in Python), so on a FIPS cluster these claims are an HTTP call, not a rebuild. [FIPS: provable and deferred]({{ '/docs/fips-provable-and-deferred/' | relative_url }}) runs them.

## What each lane may touch

The cluster split is about FIPS. The lane split is about inputs, and it decides what each piece is allowed to read.

{% include excalidraw.html file="lane-inputs" alt="Three bands across the top. Connected side, clavis-java: public registries feed the Shipwright build and its Tekton pipeline, and make-bundle.sh, which collects every input of the Python build and signs it. The boundary: ingest-bundle.sh checks the signature, then every checksum. Air-gapped side, clavis-python: only the verified bundle's base images and source image feed a hermetic build with no network, then the same Tekton stages. Below, the cluster band from clavis-gitops: operators and identities, Chains signing and RHACS, Argo CD and Rollouts, observability." caption="Figure 2.2: Which inputs each lane may use" %}

The connected Java lane reads public registries and Maven Central, with every base image pinned by digest. It also curates the Python wheels: it resolves them once, hashes them into a lock and packs a bundle.

The air-gapped Python lane reads only inputs that crossed the transfer gate: base images from the internal registry, and RPMs, wheels and crates from a verified bundle. It runs the same pipeline stages as the Java lane (create the build, wait, SBOM, scan gate, emit) against different inputs, so a green Java run says nothing about the Python build.

Between them, `verify-bundle.sh` is the only path for bytes to cross. It checks the bundle's signature against a key the high side already trusts, then every checksum, and rejects the whole bundle on any mismatch. Everything the air-gapped side builds inherits its trust from that check, which is why it gets a module of its own.

## What you learned

- OpenShift Local proves build, SBOM, gate, signing, admission and delivery; FIPS mode needs a real FIPS cluster.
- Three claims wait for that cluster, and self-test endpoints make each one a single call.
- Each lane may read only its own inputs, and the transfer gate is the one crossing point.

Next, [Bootstrap the platform]({{ '/docs/bootstrap-the-platform/' | relative_url }}) brings up the cluster the hands-on modules run on.

## For deeper coverage

- NIST, *Cryptographic Module Validation Program* (csrc.nist.gov), for what a validated module boundary covers.
- Red Hat, *Security hardening* guide for RHEL, the chapter on switching the system to FIPS mode, for the platform side of the claim.
