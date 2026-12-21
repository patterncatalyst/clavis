---
title: "Signing design"
order: 10
part: Supply-chain integrity
description: "Design signing so that a failed scan gate can never produce a signature: key-based cosign through Tekton Chains, no transparency log, and a late emit task that controls what Chains sees."
duration: 40 minutes
---

## Learning objectives

By the end of this chapter you can:

- Explain why clavis signs with a key-based cosign setup, with no Rekor and no Fulcio.
- Describe how Tekton Chains decides which images in a TaskRun are signable.
- Say why the await task emits `BUILT_REPO` and `BUILT_SHA` instead of `IMAGE_URL` and `IMAGE_DIGEST`.
- Trace why an image that fails the scan gate is never signed.

## Diagram

{% include excalidraw.html file="emit-after-gate-chains" alt="Task chain showing await-buildrun emitting BUILT_REPO and BUILT_SHA which Chains ignores, the scan gate, and the post-gate emit-image task emitting IMAGE_URL and IMAGE_DIGEST which Chains signs; a failed gate stops before emit-image" caption="Figure 10.1: Only the task after the gate emits results whose names Chains recognises. A failed gate means that task never runs." %}

## Why this matters

This is the chapter that carries the main lesson of the pipeline. Everything before it is plumbing you could reorder without much harm. The position of one task, and the spelling of two result names, decides whether the pipeline can sign an image that failed its scan.

The sources are `tekton/README.md` ("Why a separate emit task"), `tekton/tasks/emit-image.yaml`, and `tekton/tasks/await-buildrun.yaml` in the [clavis-java repository](https://github.com/patterncatalyst/clavis-java). The live Chains configuration is not in this chapter. It is delivered on the cluster and is covered in a later chapter; this one is the design that configuration relies on.

## The signing model

clavis signs with a cosign key pair, driven by Tekton Chains. Three choices follow from the environment.

**Key-based, not keyless.** Keyless signing exchanges an OIDC identity for a short-lived certificate from Fulcio. That needs an identity provider reachable by Fulcio and, for the signature to be verifiable later, a public transparency log. The air-gapped lane has neither. A static key pair is the form of signing that works the same on the connected and disconnected sides. The cost is key custody: the private key is a Secret on the cluster, it is never committed, and rotating it is an operational task that keyless signing avoids.

**No Rekor.** Rekor is the public transparency log that gives keyless signatures their audit trail. Chains is configured with transparency disabled, so signing does not try to reach a log that does not exist in the gap. The trade-off is explicit: you lose a third-party witness that the signature existed at a given time. Verification relies on possession of the public key and on the integrity of where signatures are stored.

**No Fulcio.** Follows from the first choice. There are no certificates, only a key.

Chains stores signatures and attestations next to the image in the OCI registry, in the same referrer-adjacent way the SBOM was attached in the [SBOM chapter]({{ '/docs/08-sbom-with-syft/' | relative_url }}). The signing configuration is applied from the GitOps repository and is not written yet. The design it must implement has three settings:

```yaml
# chains-config ConfigMap, openshift-pipelines namespace (shape, not yet applied)
data:
  artifacts.oci.storage: "oci"        # signatures and attestations go to the registry
  artifacts.oci.signer: "x509"        # key-based cosign signer, no Fulcio
  transparency.enabled: "false"       # no Rekor upload
```

The private key is a Secret in the same `openshift-pipelines` namespace as the Chains controller, because Chains signs from there and nowhere else. Pipeline namespaces never hold it, so a compromised build pod cannot read it. The public half is the part other components receive: the admission policy that decides what may run uses it to verify signatures. `transparency.enabled=false` matters because Chains would otherwise attempt an upload to a log the gap cannot reach.

## How Chains finds the image to sign

Chains does not watch registries. It watches completed TaskRuns and looks at their results. To decide that a result is an image worth signing, it uses type hinting: a result whose name ends with `IMAGE_URL` is read as an image repository, and one ending with `IMAGE_DIGEST` is read as its digest. When a single TaskRun has both, Chains signs `url@digest`.

The matching is a suffix test and never an equality test. That detail is the whole story. Any result named `X_IMAGE_URL` is also picked up.

## The mistake this design avoids

The natural first draft of this pipeline has the await task emit the image it found:

```yaml
results:
  - name: IMAGE_URL
  - name: IMAGE_DIGEST
```

That works functionally. It also means Chains signs the image the moment the await TaskRun completes, which is before the SBOM and before the scan gate. The pipeline would then continue to the gate, the gate would fail, and the image would already carry a valid signature. Anyone verifying that image later would see a good signature and have no record that it failed policy.

Renaming to `BUILT_IMAGE_URL` does not fix it, because that still ends in `IMAGE_URL`. The comment in the real task says exactly this:

```yaml
results:
  # Named WITHOUT an IMAGE_URL / IMAGE_DIGEST suffix on purpose. Tekton Chains
  # type-hints signable images by strings.HasSuffix(name, "IMAGE_URL") and
  # HasSuffix(name, "IMAGE_DIGEST"), so BUILT_IMAGE_URL would still match and
  # Chains would sign this TaskRun's image BEFORE the scan gate. BUILT_REPO /
  # BUILT_SHA do not match; only the post-gate emit-image task emits IMAGE_*.
  - name: BUILT_REPO
    description: Image repository (no tag, no digest).
  - name: BUILT_SHA
    description: Pushed image digest, sha256:<64 hex>.
```

`BUILT_REPO` and `BUILT_SHA` end in `REPO` and `SHA`, so neither hint matches. The await TaskRun is invisible to the signer, while the downstream tasks can still consume its values through `$(tasks.await-buildrun.results.BUILT_REPO)`.

## The emit task

```yaml
results:
  - name: IMAGE_URL
  - name: IMAGE_DIGEST
steps:
  - name: emit
    script: |
      #!/bin/bash
      set -euo pipefail
      [[ "$DIGEST" =~ ^sha256:[0-9a-f]{64}$ ]] || { echo "bad digest: $DIGEST" >&2; exit 1; }
      printf '%s' "$URL" > "$(results.IMAGE_URL.path)"
      printf '%s' "$DIGEST" > "$(results.IMAGE_DIGEST.path)"
      echo "emitted ${URL}@${DIGEST}"
```

The task does no work on the image. Its job is to republish the reference under the names Chains recognises. The pipeline places it after the gate:

```yaml
- name: emit-image
  runAfter: [scan-gate]
```

Because Tekton skips a task whose predecessor failed, a failed gate means `emit-image` never executes, never produces `IMAGE_*` results, and Chains has nothing to sign. The safety property is structural. It does not rely on a conditional that someone could edit away or on Chains being told "skip this one". The only way to get a signature is to pass the gate.

The digest check is a small second guard. The value is validated against `sha256:` plus 64 hex characters before it is written, so a malformed or empty digest cannot be emitted as a signable reference. Parameters are passed as environment variables, as in the gate task, so their content is never interpreted as shell.

The pipeline also exposes `IMAGE_URL` and `IMAGE_DIGEST` as pipeline-level results, sourced from `emit-image`, which are present only if every task, gate included, succeeded.

## Fragile bits

- The design depends on Chains' suffix matching behaving as described. If a future Chains release changes type hinting, the naming guard needs revisiting. A test that runs a failing gate and confirms no signature appears is the check that matters.
- Any new task that someone adds with a result ending in `IMAGE_URL` or `IMAGE_DIGEST` before the gate reopens the hole. Result naming is part of the security contract here.
- Key-based signing without a transparency log means verification trusts your key handling. Plan for rotation before you need it.

## What is provable where

The result naming and task ordering are readable in the YAML and can be checked statically. That Chains signs on `IMAGE_*`, that it does not sign on `BUILT_*`, and that a failed gate leaves no signature are all runtime behaviours. They need Chains running on a cluster, and have not been observed yet.

## What you learned

- Chains signs by suffix-matching result names, so naming is a control.
- The await task emits `BUILT_REPO` and `BUILT_SHA`, which Chains ignores. Only the post-gate `emit-image` emits `IMAGE_URL` and `IMAGE_DIGEST`.
- A failed gate prevents `emit-image` from running, so no signature exists for an image that failed.
- Key-based cosign with no Rekor and no Fulcio is what works in the air gap, at the cost of owning the key.

The last chapter in this part takes on a different kind of claim: which of these properties you can show on a laptop-class cluster, and which need FIPS hardware.

## For deeper coverage

- The Tekton Chains documentation on type hinting, signer configuration, and storage backends.
- The cosign documentation on key-based signing and verification.
- The SLSA specification, for how signed provenance fits into build integrity levels.

---

*Verification status: <span class="status status--unverified">unverified</span>. The task and pipeline definitions are authored and parse, but Chains has not run against them. The first thing to confirm on a cluster is the negative case: run a pipeline whose gate fails and check that no signature is stored for that digest.*
