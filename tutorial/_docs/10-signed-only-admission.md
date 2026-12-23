---
title: "Enforce signed-only admission"
description: "Enforce vulnerability and signer policy as code, at build time and at admission."
order: 10
part: "Supply-chain integrity"
label: "Module"
kind: module
permalink: /docs/signed-only-admission/
status: in-progress
---

## Planned scope

- Deploying upstream StackRox (Central, Scanner V4 and Sensor) on the cluster.
- Loading the vulnerability database offline, as an air-gapped cluster must.
- Policy as code: block fixable CVEs, and admit only images signed by a trusted key.
- Running the build-time scan gate against a failing image and a clean one.
- Seeing the admission controller refuse an unsigned image, referenced by digest.
- How the same policy maps onto Red Hat Advanced Cluster Security for production.

<div class="callout">
  <p class="callout__title">Not yet written - needs a live cluster</p>
  <p>This chapter covers delivery on OpenShift Local. The cluster is up, but this part of the delivery layer has not been run yet; the chapter ships once that run is captured. The gate task itself is covered in <a href="{{ '/docs/scan-gate/' | relative_url }}">the scan gate chapter</a>.</p>
</div>
