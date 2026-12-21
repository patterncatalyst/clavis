---
title: "The remediation loop"
order: 1
part: "Orientation"
description: "The closed remediation loop end to end, the four repos that implement it, and the two trust boundaries it crosses."
duration: 20 minutes
---

## Learning objectives

By the end of this chapter you can:

- Trace a CVE from detection in a running image to a confirmed fix, naming each stage of the loop.
- Name the four repos and say what each one owns.
- Identify the two trust boundaries and explain why the repo layout models them.
- Explain why the loop is only closed by a re-scan, not by a merged fix.

## Diagram

{% raw %}{% include excalidraw.html file="remediation-loop" alt="A closed loop. A CVE is found in a running image, remediated in the connected Java build, carried across the air gap, rebuilt in the Python build, signed, scan-gated, delivered by Argo CD, observed, and the loop closes when the re-scan is clean." caption="Figure 1.1: The remediation loop" %}{% endraw %}

## Why this matters

Fixing a vulnerability is the short part. In a regulated environment the long part is proving the fix reached production: that the patched artifact was built from known inputs, scanned, signed, and is the one running. clavis builds that whole path as one loop, so each stage hands evidence to the next and the last stage feeds the first.

Every later chapter zooms into one stage of this loop. This chapter gives you the whole picture first, so the later detail has somewhere to attach.

## The loop, stage by stage

Read Figure 1.1 clockwise from the top.

1. **Detect.** A scanner matches the digests of running images against a vulnerability feed. A new CVE in a package that is already deployed produces a finding. Detection is continuous because the feed changes even when the image does not.
2. **Remediate in the connected lane.** The Java build lives on the connected, low side. It can reach public registries and dependency feeds, so a fix (a library bump, a rebased image) is made and tried here first.
3. **Carry across the air gap.** The high side has no route to the internet. Whatever it builds from must be curated on the low side, hashed, and moved through a verified transfer step. The transfer is a gate with a checksum and signature check.
4. **Rebuild in the air-gapped lane.** The Python build runs on the high side with no network. It installs only from the hashed lock that crossed the gap.
5. **Sign and scan-gate.** The pipeline produces a software bill of materials, runs the scanner against the image, and fails if a fixable CVE remains. Only an image that passes the gate is emitted for signing, and it is signed with a key you control.
6. **Deliver.** A signed digest is written to a Git repo and Argo CD reconciles the cluster to it. A canary rollout promotes by digest.
7. **Observe.** Both services emit OpenTelemetry traces and metrics, so you can see the new image serving traffic.
8. **Close.** The scanner re-checks the digest that is now running. If it is clean, the loop is closed. If it is not, the finding is still open and the loop runs again.

The codename means "key": the design depends on key-based cosign signing through Tekton Chains rather than keyless signing, because keyless signing needs a public transparency log that an air-gapped site cannot reach. [Signing design]({% raw %}{{ '/docs/10-signing-design/' | relative_url }}{% endraw %}) covers that choice.

## The four repos

{% raw %}{% include excalidraw.html file="four-repos" alt="Four repos arranged across two trust boundaries. clavis-java on the connected low side, clavis-python on the air-gapped high side, with the air gap between them. clavis-gitops is the shared delivery layer. clavis is the umbrella holding the tutorial, presentation, and demo scripts." caption="Figure 1.2: The four repos and the two trust boundaries" %}{% endraw %}

| Repo | Side | Owns |
|---|---|---|
| [clavis-java](https://github.com/patterncatalyst/clavis-java) | Connected (low) | A Quarkus service on UBI 10 and OpenJDK 25, its Shipwright build, and the Tekton pipeline that sequences SBOM, scan gate, and emit. |
| [clavis-python](https://github.com/patterncatalyst/clavis-python) | Air-gapped (high) | A FastAPI service on UBI 10 and Python 3.14, built offline from a hashed lock, with its own pipeline. |
| [clavis-gitops](https://github.com/patterncatalyst/clavis-gitops) | Shared | Cluster bootstrap, Shipwright, Tekton Chains, StackRox, Argo CD and Rollouts, and observability. |
| [clavis](https://github.com/patterncatalyst/clavis) | Umbrella | This tutorial, the presentation, and the scripts that drive the walkthrough across the other three. |

The two build repos are the runnable examples. The tutorial chapters point at their files by path rather than copying code into this site.

## The two trust boundaries

The repo boundaries are not tidiness. Each one marks a place where trust changes.

**Connected versus air-gapped.** `clavis-java` pulls from public sources and is updated by a dependency bot. `clavis-python` can only pull from an internal mirror whose contents were verified on the way in. Keeping them as separate repos means the high-side repo never has a dependency on anything the high side cannot reach. A monorepo would blur which inputs are allowed where.

**Source versus desired state.** Application source lives in the two build repos. What should be running lives in `clavis-gitops`. A commit there is both the deployment and the audit record. Keeping these apart means a source change does not deploy itself, and a deployment change always leaves a reviewable commit.

## How it works

The loop has one property that shows in code: each stage consumes the previous stage's output by digest, never by tag. A tag such as `1.24` can move. A digest such as `sha256:1eaf...` names exact bytes. The build emits a digest, the SBOM and scan run against that digest, the signature binds to that digest, and the GitOps commit records that digest. If any stage used a tag, the evidence from earlier stages would no longer describe what runs.

This is also why a merged fix does not close the loop. A merge proves that source changed. It says nothing about which bytes a cluster is running, because a build can fail, a sync can lag, and a canary can be rolled back. The scanner's re-check is the only stage that reads the running digest and compares it to the feed, so it is the only stage whose result describes production. The scan gate in stage 5 is a different control: it runs before delivery and stops a bad image from shipping, while the re-scan in stage 8 confirms what shipped.

The gate in stage 5 also fails closed. A scan that errors or cannot reach its data produces no passing result, so the image is not emitted. An unknown state is treated the same as a failing one.

The fragile parts are the transfer gate and the cluster side. The transfer gate between the lanes is a stub at this point: it shows the shape of the check but does not yet define a vetted bundle format. The cluster-side stages have not been run on a live cluster. [What runs where]({% raw %}{{ '/docs/02-what-runs-where/' | relative_url }}{% endraw %}) separates what has been shown from what has not.

## What you learned

- The loop runs detect, remediate, carry across, rebuild, sign and scan, deliver, observe, and closes only on a clean re-scan.
- Four repos split the work: two builds, one shared delivery layer, and the umbrella that teaches it.
- The two trust boundaries are connected versus air-gapped, and source versus desired state.
- Every stage hands off by digest so earlier evidence still describes what runs.

Next, [What runs where]({% raw %}{{ '/docs/02-what-runs-where/' | relative_url }}{% endraw %}) sorts the claims in this loop into what a laptop cluster can prove and what needs a FIPS-enabled one.

## For deeper coverage

- *Software Supply Chain Security*, Cassie Crossley, O'Reilly. Background on build provenance and the attestations this loop produces.
- The SLSA specification at slsa.dev for the provenance levels the signing stage works toward.
- The Shipwright documentation at shipwright.io for the build abstraction used in both lanes.
- The Tekton Chains documentation at tekton.dev for how signing attaches to pipeline results.

---

*Verification status: <span class="status status--unverified">unverified</span>. This chapter is a design description. Confirm the loop by running the full path on a cluster and checking that the digest recorded in the GitOps commit is the digest the scanner re-checks as clean.*
