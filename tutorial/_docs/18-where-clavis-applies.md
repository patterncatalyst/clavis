---
title: "Where clavis applies in the field"
order: 18
part: In the field and productized paths
description: "Map the clavis patterns onto a generic engagement archetype: a multi-step remediation program that delivers rebuilt, signed, scanned images to partners in regulated, air-gapped FIPS environments."
duration: 25 minutes
---

## Learning objectives

By the end of this chapter you can:

- Describe the engagement archetype clavis is shaped for and the constraints that define it
- Map each clavis mechanism (two build lanes, transfer gate, emit-after-gate signing, scan gate, GitOps delivery) to the problem it answers in that archetype
- Decide which clavis patterns carry over to your own program and which you would replace
- State which claims in this tutorial are demonstrable on a laptop-scale cluster and which need a FIPS-enabled cluster you do not have

## Diagram

{% include excalidraw.html file="remediation-loop" alt="The remediation loop: a CVE is found in a running image, remediated in the connected Java lane, carried across the air gap, rebuilt in the Python lane, signed, scan-gated, delivered by Argo CD, observed, and the loop closes when the re-scan is clean" caption="Figure 18.1: The remediation loop applied to a field program" %}

## Why this matters

The earlier chapters build and verify the pieces one at a time. The final chapter
steps back and asks where the whole assembly pays off. It is
documentation only: nothing here runs, and nothing here names a real program.
The archetype is generic because the shape recurs across many
organizations.

## The archetype

Picture a program with these properties:

- **The product is a remediated build.** A partner runs software they did not
  write. A scanner reports a CVE in a library or base image. The program's job
  is to hand back a rebuilt artifact in which that CVE is fixed, with evidence.
- **Remediation has several steps and several actors.** Someone triages the
  finding, someone chooses the fix, someone rebuilds, someone verifies, someone
  delivers. The steps repeat for every finding and every partner.
- **The partner environment is regulated.** Cryptography must come from a
  validated module. The cluster may run with FIPS mode on. Nothing may bundle
  its own crypto.
- **The partner environment is air-gapped, or close to it.** Build inputs
  arrive through a controlled transfer. The partner cannot pull from public
  registries or package indexes.
- **Delivery must be auditable.** The partner wants to know what was built,
  from what, by whom, and what the scanner said at the time.

Every one of these is a constraint, and each constraint rules out a shortcut.
That is why the clavis repositories look the way they do.

## Constraint to mechanism

| Field constraint | Shortcut it rules out | clavis mechanism | Chapter |
|---|---|---|---|
| Fixes are found where the internet is | Building where the partner runs | Connected lane curates and builds first, then crosses a gate | 4, 5 |
| The target cannot reach public indexes | `pip install` from the network | Hashed lockfile, mirror, `--no-index --require-hashes` | 7 |
| Inputs cross a trust boundary | Trusting whatever arrives | Verified transfer gate: checksum and signature on ingest | 7 |
| Crypto must be validated, not bundled | Prebuilt wheels with vendored OpenSSL | Compile against the system OpenSSL in the build stage | 6, 11 |
| A scanner finding must stop delivery | Advisory scanning | Scan gate runs before the artifact is declared | 9 |
| Evidence must match what shipped | Signing everything the build produced | Emit the image reference only after the gate, so this pipeline signs only passed images, and verifiers check the signed provenance | 10 |
| The partner pulls by what was approved | Mutable tags | Deliver by digest through a GitOps commit | 15 |
| Running state drifts from approved state | One-time scan at build | Continuous re-scan of the running digest closes the loop | 14 |

## How the two lanes divide the work

The connected Java lane and the air-gapped Python lane model one pattern, not
two products. The first lane runs where package indexes and registries are
reachable, so it is where the fix is found and first built. The second lane
runs where they are not, so it consumes only what the transfer gate admitted.
The repository boundary between `clavis-java` and `clavis-python` is the trust
boundary made visible. A program with a single environment can collapse the
lanes. A program with a hard boundary needs both, because the boundary is
where integrity is decided.

The shared `clavis-gitops` repository is the third piece. It holds desired
state: manifests by digest, the policy that gates admission, and the signing
identity. Build repositories never write to the cluster. They produce a signed
digest, and a commit to the GitOps repository is what deploys it. In a
multi-partner program, that separation lets each partner environment track its
own approved digest while the build lanes stay shared.

## Scanner data crosses the gate too

An air gap affects the scan gate as well as the build inputs. A scanner can
only match against the vulnerability data it has. In a disconnected
environment that data arrives through the same controlled transfer as
packages, on a schedule, so a clean result means "clean as of the last
imported feed." Record the feed date with each scan result, and set a maximum
age after which the gate fails closed. Without that, a stale feed turns the
gate into a source of false confidence.

## What carries over and what you would swap

Most of the structure transfers directly. Three decisions are specific to how
clavis was built for a public tutorial:

- **Key-based signing.** Keyless signing needs a transparency log, which an
  air-gapped site cannot reach. clavis uses a cosign key held as a cluster
  Secret. A program with a reachable internal log, or a self-hosted sigstore,
  would choose differently. [The productized path]({{ '/docs/20-the-productized-path-rhtap/' | relative_url }})
  covers that swap.
- **Upstream components.** clavis uses upstream Shipwright and StackRox so the
  tutorial is reproducible without a subscription. A production program
  usually runs the supported distributions of both.
- **The base image.** clavis builds on UBI. A program that wants a smaller
  runtime surface can adopt a minimal hardened base for the final stage, with a
  FIPS condition covered in [Hummingbird]({{ '/docs/19-hummingbird/' | relative_url }}).

## What is demonstrable and what is not

<div class="callout">
  <p class="callout__title">Design and documentation only</p>
  <p>The field mapping describes how the mechanisms apply to a regulated,
  air-gapped program. It is not a deployment record. Build, sign, scan, deliver,
  and observe are provable on the single-node cluster used for this tutorial.
  FIPS-mode crypto behavior, a Java TLS handshake under the FIPS provider, and
  the claim that the image carries no bundled crypto need a FIPS-enabled
  cluster. <a href="{{ '/docs/11-fips-provable-and-deferred/' | relative_url }}">the FIPS chapter</a>
  draws the line.</p>
</div>

Keep that split in any claim you make to a partner. Evidence from a cluster
without FIPS mode shows the pipeline works. It does not show the cryptography
is validated in the partner environment, and a program that blurs the two
creates audit risk for itself.

## What you learned

- The clavis structure follows from five constraints: a remediated artifact as the product, repeatable multi-step remediation, validated crypto, an air gap, and auditable delivery.
- Each mechanism removes one shortcut: the transfer gate, the hashed install, the emit-after-gate signing, and digest-based GitOps delivery.
- Signing key handling, scanner and build-engine choice, and the base image are the usual swap points.
- Pipeline behavior is provable on a small cluster. FIPS behavior is not.

The next chapter looks at the base image decision for the runtime stage.

## For deeper coverage

- NIST SP 800-218, the Secure Software Development Framework, for the control framing behind gated, evidenced builds.
- The SLSA specification at slsa.dev for provenance levels that the signing and emit-after-gate design maps onto.
- NIST Cryptographic Module Validation Program documentation for what "validated, not bundled" requires.
- The Argo CD and Shipwright upstream documentation for the delivery and build engines used here.

---

*Verification status: <span class="status status--unverified">unverified</span>.
This chapter is design and documentation only and is not backed by a cluster
run. The claims to confirm against your own program are the constraint-to-mechanism
mapping and that each referenced chapter's mechanism behaves as described there.*
