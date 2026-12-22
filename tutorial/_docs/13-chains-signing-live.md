---
title: "Chains signing, live"
order: 13
part: Delivery on the cluster
description: "Sign built images with Tekton Chains and a key-based cosign signer, and verify the result."
---

## Planned scope

- Configuring Tekton Chains to store signatures in the OCI registry and sign with a cosign key.
- Keeping the private key in a cluster Secret and out of version control.
- Why the transparency log is off: an air-gapped cluster has no route to a public log.
- Watching a pipeline run emit its image reference and digest, and Chains sign it.
- Verifying the signature with `cosign verify --key`.
- What a failed scan gate looks like: no image result is emitted, so the pipeline signs nothing.
- Checking the signed provenance, since a signature alone shows only that some run named the image.

<div class="callout">
  <p class="callout__title">Not yet written - needs a live cluster</p>
  <p>This chapter covers delivery on OpenShift Local. Chains is configured and signing on OpenShift Local 4.22; the signed run of the whole gated pipeline waits on StackRox, and the chapter ships once that run is captured. The design behind it is in <a href="{{ '/docs/10-signing-design/' | relative_url }}">the signing design chapter</a>.</p>
</div>

