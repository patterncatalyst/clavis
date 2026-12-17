---
title: "CRC bootstrap and operators"
order: 12
part: Delivery on the cluster
description: "Bring up OpenShift Local and install the pinned operators the pipeline needs."
---

## Planned scope

- Sizing and starting OpenShift Local for a stack that runs builds, a scanner, GitOps and observability on one node.
- Installing each operator from a pinned version, with manual approval of only the named install plan, one operator at a time.
- Waiting for each operator to report a succeeded state before the next one starts.
- Laying out the three-stage Helm phasing: operators first, then secrets, then infrastructure.
- Standing up the internal registry, package mirror and object store that simulate the air gap.

<div class="callout">
  <p class="callout__title">Not yet written - needs a live cluster</p>
  <p>This chapter covers delivery that runs on OpenShift Local (CRC 5), which is not yet stood up. The build and signing chapters it depends on are complete; this one ships once the cluster run is captured.</p>
</div>

