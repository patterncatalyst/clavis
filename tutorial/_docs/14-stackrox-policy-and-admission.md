---
title: "StackRox policy and admission"
order: 14
part: Delivery on the cluster
description: "Enforce vulnerability and signer policy as code, at build time and at admission."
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
  <p>This chapter covers delivery that runs on OpenShift Local (CRC 5), which is not yet stood up. The build and signing chapters it depends on are complete; this one ships once the cluster run is captured. The gate task itself is covered in <a href="{{ '/docs/09-the-scan-gate/' | relative_url }}">the scan gate chapter</a>.</p>
</div>

