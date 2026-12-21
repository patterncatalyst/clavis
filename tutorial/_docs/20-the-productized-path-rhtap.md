---
title: "The productized path: RHTAP and Konflux"
order: 20
part: In the field and productized paths
description: "Map the hand-built clavis pipeline onto the supported Red Hat path: Konflux-based pipelines, Conforma, Trusted Artifact Signer, Trusted Profile Analyzer, RHACS, and OpenShift Builds."
duration: 25 minutes
---

## Learning objectives

By the end of this chapter you can:

- Map each hand-rolled clavis primitive to its productized counterpart
- Explain why Trusted Artifact Signer is the self-hosted answer to the keyless-signing problem in an air gap
- Describe where Conforma fits relative to the scan gate and admission policy
- Plan a swap one component at a time without rewriting the pipeline's shape

## Diagram

{% include excalidraw.html file="productized-swap" alt="Hand-rolled to productized mapping: StackRox to RHACS, Shipwright to OpenShift Builds, key-based cosign to Trusted Artifact Signer, with Konflux pipelines and Conforma above" caption="Figure 20.1: The productized swaps for the hand-rolled clavis components" %}

## Why this matters

clavis is built from upstream parts so you can read every piece and reproduce it
without a subscription. A program that ships to regulated partners usually wants
supported components, vendor patches, and a support contract. The sections below map each clavis primitive to
a productized equivalent, so the move is a
series of swaps instead of a redesign. It is documentation only.

<div class="callout">
  <p class="callout__title">Verify names against current Red Hat documentation</p>
  <p>Red Hat's supply-chain product names and packaging have changed more than once.
  The component names below reflect the intent of each product. Check the
  current product pages and release notes for the exact names, versions, and
  supported install paths before you plan a migration.</p>
</div>

## Konflux and the productized pipeline

Konflux is the upstream, open source project: a Kubernetes-based software
supply chain platform that builds on Tekton for pipelines and on Tekton Chains
for signed provenance, and that uses Conforma to check release
policy. Red Hat's trusted application pipeline offering, referred to here as
RHTAP, was the supported product built from that line of work. Product naming
and packaging in this area has shifted, so read it as "the supported
distribution of the Konflux approach" and confirm the current product name.

The correspondence to clavis is structural. Both use Tekton tasks to order
build, SBOM, scan, and sign steps. Both sign by digest and attach provenance
through Chains. Both decide on release with a declared policy instead of a
person. Konflux adds multi-component application modeling, integration tests,
and a release service. clavis does not model those, and this tutorial does not
cover them.

## The mapping

| clavis primitive | What it does here | Productized counterpart |
|---|---|---|
| Shipwright with a Buildah strategy | Builds the image from a Containerfile | OpenShift Builds, the supported Shipwright distribution |
| Tekton pipeline sequencing SBOM, gate, emit | Orders the steps around the build | Pipelines built on Konflux, delivered through the Red Hat trusted application pipeline offering |
| Syft SBOM task | Produces the bill of materials | SBOM generation as a pipeline stage, with storage and analysis in Trusted Profile Analyzer |
| StackRox with a `roxctl` gate | Scans and enforces policy at build and admission | Red Hat Advanced Cluster Security for Kubernetes (RHACS) |
| Policy-as-code and the emit-after-gate rule | Decides whether an image may be released | Conforma, which verifies signatures, provenance, and policy against an image |
| Key-based cosign through Tekton Chains | Signs by digest with a cluster-held key | Trusted Artifact Signer, a self-hosted sigstore stack |
| Hand-maintained signer trust list at admission | Admits only images signed by a known identity | Conforma and RHACS policy that reference the signer's trust root |

## Why the signing swap matters most

[Signing design]({{ '/docs/10-signing-design/' | relative_url }}) explains why clavis
uses key-based signing: keyless signing needs a public transparency log and an
identity provider, and an air-gapped cluster reaches neither. The cost is key
custody. Someone holds the private key, rotates it, and proves it never left the
cluster.

Trusted Artifact Signer removes that trade-off by running the sigstore
components inside your boundary: a certificate authority, a transparency log,
and the identity wiring. You keep keyless-style signing, with short-lived
certificates and a log, without calling out to public infrastructure. The
signing identity becomes an identity-provider claim you manage instead of a key
file you guard. The verification side changes to match, because a verifier now
trusts your own log and certificate authority rather than a single public key.

## Where Conforma fits

clavis enforces its rules in three places: the scan gate at build, the merge
check on a proposed change, and admission on the cluster. Conforma, the project
formerly called Enterprise Contract, is a policy verifier that can run at the
first two. It takes an image reference,
fetches the signature and attestations, and evaluates a policy bundle against
them. That policy can require a valid signature, a provenance statement from the
expected pipeline, an SBOM, and no unwaived findings above a threshold.

Treat it as the productized home for the policy that clavis keeps as scan-gate
thresholds and trusted-signer rules. The principle carries over unchanged: one
declared policy, evaluated more than once, with the engine and not a person
deciding. [AI-assisted remediation]({{ '/docs/21-ai-assisted-remediation/' | relative_url }})
builds on that.

## Trusted Profile Analyzer

Detection in clavis stops at the scan result. Trusted Profile Analyzer takes the
SBOMs and vulnerability advisories the pipeline produces and keeps them
queryable over time. That answers the question a scanner at build time cannot:
which of the images already in the field contain a library that was just
reported vulnerable. It complements RHACS, which watches what is running, by
giving you the inventory view across everything you built.

## What does not map

The productized path replaces the build, scan, sign, and policy components. It
does not replace the transfer gate between the connected and air-gapped lanes.
Verifying the checksum and signature of what crosses the boundary, and
mirroring registries and package indexes inside it, remains a program
responsibility. A supported pipeline product also does not make the partner
cluster FIPS-enabled, so the limits stated in the FIPS chapter still apply.

## Planning the migration

Swap one component per step, and keep the pipeline's shape:

1. **Builds.** Move from upstream Shipwright to OpenShift Builds. The `Build`
   and `BuildRun` resources keep their form, so the pipeline tasks that create
   and await a `BuildRun` change little.
2. **Scanning.** Point the gate at RHACS in place of upstream StackRox. The
   `roxctl` check and the policy export keep working with a matching CLI
   version.
3. **Signing.** Introduce Trusted Artifact Signer, then change the verifier and
   admission policy to trust its roots. Run both signers in parallel for a
   release so a rollback is available.
4. **Policy.** Express the release rules as an Conforma policy and
   evaluate them on the merge check as well as in the pipeline.
5. **Inventory.** Add Trusted Profile Analyzer once SBOMs flow reliably.

Each step is reversible, and the emit-after-gate rule from signing design holds
across all of them: only a passed image is announced for signing.

## What you learned

- Every clavis primitive has a supported counterpart, and the pipeline's structure survives the swap.
- Trusted Artifact Signer is the self-hosted sigstore alternative to key-based cosign, and it trades key custody for running a certificate authority and a log.
- Conforma is the productized policy verifier for the rules clavis keeps in gate thresholds and signer lists.
- Migrate one component at a time, and verify product names against current Red Hat documentation first.

The final chapter adds an AI proposer to the loop without giving it any authority.

## For deeper coverage

- Red Hat documentation for OpenShift Builds, Red Hat Advanced Cluster Security for Kubernetes, Trusted Artifact Signer, and Trusted Profile Analyzer.
- The Konflux project documentation and the Conforma documentation (the `ec` CLI and policy bundles).
- The sigstore project documentation for Fulcio, Rekor, and the cosign verification model.
- The SLSA specification for provenance levels that these attestations target.

---

*Verification status: <span class="status status--unverified">unverified</span>.
This chapter is design and documentation only and is not backed by a cluster
run, because the productized components need subscriptions this tutorial does
not use. Verify each product name, packaging, and version compatibility against
current Red Hat documentation.*
