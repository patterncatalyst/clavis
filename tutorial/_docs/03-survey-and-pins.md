---
title: "Survey and pins"
order: 3
part: "Foundations"
description: "The pin discipline behind clavis (latest upstream, pinned exactly, images by digest) and the actual version and digest tables from both build repos."
duration: 25 minutes
---

## Learning objectives

By the end of this chapter you can:

- State the pin discipline and the reason for each of its three rules.
- Read the tool, scanner, and image tables from each repo's `docs/SURVEY.md`.
- Explain why a tag names a moving target and a digest names exact bytes.
- Tell which pins are confirmed and which are still waiting on a live cluster.

## Diagram

{% raw %}{% include excalidraw.html file="four-repos" alt="The four clavis repos: clavis-java on the connected side, clavis-python on the air-gapped side, clavis-gitops as shared delivery, and the clavis umbrella. Each build repo carries its own SURVEY.md with the same pin tables." caption="Figure 3.1: Each build repo records its pins in docs/SURVEY.md" %}{% endraw %}

## Why this matters

The remediation loop (see [the first chapter]({% raw %}{{ '/docs/01-the-remediation-loop/' | relative_url }}{% endraw %})) only works if "the image we scanned" and "the image we deployed" are provably the same bytes. That property starts here. Before any code runs, the project fixes exactly which tools and base images it builds from and records them where a script can check them.

The survey is the first artifact in each build repo: [clavis-java/docs/SURVEY.md](https://github.com/patterncatalyst/clavis-java/blob/main/docs/SURVEY.md) and [clavis-python/docs/SURVEY.md](https://github.com/patterncatalyst/clavis-python/blob/main/docs/SURVEY.md). This chapter reads both.

## The pin discipline

Three rules, each with its reason.

1. **Track the latest upstream release.** Older pins accumulate known CVEs, and a remediation project that starts on stale versions is chasing its own tail. When a newer version of a tool or base exists, move up to it. Do not relax a pin to dodge an incompatibility without understanding it first.
2. **Pin exactly, never by range.** A range such as `>=1.2` lets two builds on different days resolve different code. An exact version makes a rebuild reproduce the earlier result, and makes a change to the pin a visible diff.
3. **Reference images by digest.** A tag is a pointer the registry owner can move. A digest is the SHA-256 of the image manifest, so it names exact content. Every image reference carries `@sha256:...`. Where a tag appears beside the digest, it is only a human-readable hint, and the registry resolves the digest. The Containerfiles go further and omit the tag, so the survey is where the human-readable name lives.

The cost of the third rule is that digests are unreadable and need tooling to update. clavis accepts that cost and relies on a dependency bot to propose digest bumps as reviewable pull requests.

## How it works

### The environment

Both SURVEY files record the same workstation environment, verified on 2026-12-16:

| Tool | Pin |
|---|---|
| CRC (OpenShift Local) | 2.65.0 |
| OpenShift | 5.0.0 (Kubernetes 1.36, RHCOS on RHEL 10.2) |
| `oc` | 5.0.4 |
| `tkn` | 0.31.1 |
| `opc` | 1.11.0 |
| `argocd` | 3.6.7 |
| `shp` (Shipwright CLI) | 0.20.0 |
| `roxctl` | deferred |

`roxctl` is the one blank, and the blank is deliberate. The scanner CLI must match the version of the StackRox Central it talks to, and Central only exists once a cluster and StackRox are running. Installing a guess now would create exactly the version skew the pin is meant to prevent. The pin is recorded when Central is up.

### Scanner and build engine

| Role | Pin | Notes |
|---|---|---|
| Scanner | Upstream StackRox 5.0.2 | RHACS is the documented production swap. Scanner V4 is the only scanner, because the legacy V2 scanner is removed in this release. |
| Build engine | Upstream Shipwright Builds operator and `shp` 0.20.0 | The OpenShift Builds operator is the documented production swap. |

Scanner V4 matters to the design because it reads language package metadata directly: Python `dist-info` and `egg-info`, and Java `MANIFEST.MF`. That is how it sees dependencies inside an image that the OS package database does not list.

### Image pins

The four base images, identical in both SURVEY files:

| Role | Image | Digest |
|---|---|---|
| Build base | `registry.access.redhat.com/ubi10/ubi:10.3` | `sha256:7494c76b006644073236523ae5c1f5fb45755746848438ea614460fab0094767` |
| Python runtime | `registry.access.redhat.com/ubi10/python-314-minimal:10.3` | `sha256:a855d75519bd86810b7ae14b12002388e300c14902a9355cac77dacfbd9635b7` |
| OpenJDK builder | `registry.access.redhat.com/ubi10/openjdk-25:1.24` | `sha256:9b2952a5c28173a7017aeeb78ee69f97846f8d0967d1fe704362b254913d91b6` |
| OpenJDK runtime | `registry.access.redhat.com/ubi10/openjdk-25-runtime:1.24` | `sha256:21c2251e4f3a405eaed17b50a4d844b4d8603bd56c6ccd4023bea844a0048827` |

Read the table against the multi-stage pattern. Each lane has a fuller image to build in and a smaller one to run in. Java builds on `openjdk-25` and runs on `openjdk-25-runtime`. Python builds against `ubi` and runs on `python-314-minimal`. The runtime images carry no compilers or build tools, which keeps the deployed surface small. [The Quarkus service and UBI image]({% raw %}{{ '/docs/04-quarkus-service-and-ubi-image/' | relative_url }}{% endraw %}) walks the Java Containerfile, and [the FastAPI service]({% raw %}{{ '/docs/06-fastapi-service-and-airgap-crypto/' | relative_url }}{% endraw %}) walks the Python one.

### Tool images in the pipelines

The four base images are not the only digests. The Tekton tasks pull tool images, and each is pinned by digest too: Syft (v1.58.0) for the SBOM and ORAS (v1.5.0) to attach it, both rebuilt on UBI 10 from `clavis-gitops/tools/`; Red Hat `roxctl` 5.0.2 for the scan gate; Red Hat `ose-cli` 4.22 for the BuildRun steps; and `ubi-minimal` 10.3 for the emit step. The Shipwright build strategies pin their builder image the same way. The reason is the same as for base images: a pipeline step that pulled a moving tag would change what scans and signs the image without any commit saying so.

This resolves an apparent conflict in the table above. The workstation `roxctl` is deferred, but the scan-gate task already runs a pinned `roxctl` 5.0.2 image, matching the StackRox pin. The deferred item is the local CLI, which has to be matched against a running Central before it is installed.

### One resolved question

The Python lane needs Python 3.14 from the UBI 10 stream. The survey checked and found it generally available as `ubi10/python-314-minimal`, tracking the 10.2 and 10.3 releases, which also matches the RHEL 10.2 base of OpenShift 5. The earlier assumption of a 10.1 base is superseded by this. There is no fallback to an older Python, and the project would have stopped to ask rather than downgrade silently.

### uv

`uv` manages the Python environment and lock. It is installed locally, and its exact version is pinned in the lockfile of each repo rather than in the survey. The lock is fully hashed, which [Building with no network]({% raw %}{{ '/docs/07-building-with-no-network/' | relative_url }}{% endraw %}) depends on.

## What is still open

The SURVEY files end with a to-do that marks the edge of what has been confirmed:

```text
TODO(verify-on-cluster): operator CSV channels
  OpenShift Pipelines, Shipwright, Argo CD/GitOps,
  Argo Rollouts, StackRox, OpenTelemetry
```

Operator channels are only visible from a running cluster. The command that fills them in is `oc get packagemanifest <name> -o jsonpath='{.status.channels}'`, run once per operator on the live cluster, with the result recorded in the survey. Until then, the operator versions in `clavis-gitops` are intended pins, not confirmed ones. [CRC bootstrap and operators]({% raw %}{{ '/docs/12-crc-bootstrap-and-operators/' | relative_url }}{% endraw %}) picks this up.

The pins above are also static facts. They record what was installed and what the registry reported on the survey date. They do not show the images build and run together, which is what the later chapters exercise.

## What you learned

- The discipline is latest upstream, exact pins, and images by digest, because a digest names bytes and a tag names a pointer.
- The environment, scanner, build engine, and four base images are fixed in each repo's `docs/SURVEY.md`.
- `roxctl` and the operator channels are unpinned until a cluster exists to match them against.
- Every lane builds on a fuller UBI image and runs on a smaller one.

Next, [The Quarkus service and UBI image]({% raw %}{{ '/docs/04-quarkus-service-and-ubi-image/' | relative_url }}{% endraw %}) starts the connected Java lane by building against these pins.

## For deeper coverage

- The OCI Image Specification at github.com/opencontainers/image-spec for what an image digest covers.
- Red Hat's documentation of the Universal Base Image catalog for the image variants and their release streams.
- The uv documentation at docs.astral.sh/uv for lockfiles and hash pinning.
- *Software Supply Chain Security*, Cassie Crossley, O'Reilly, on dependency pinning as a control.

---

*Verification status: <span class="status status--unverified">unverified</span>. The tables were recorded from a survey on 2026-12-16 and have not been re-resolved since. Confirm by pulling each image reference and checking the returned digest matches, and by filling in the operator channels and the `roxctl` version once a cluster is running.*
