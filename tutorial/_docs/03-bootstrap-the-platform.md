---
title: "Bootstrap the platform"
description: "Bring up OpenShift Local and install the pinned operators the pipeline needs."
order: 3
part: "Platform"
label: "Module"
kind: module
permalink: /docs/bootstrap-the-platform/
status: in-progress
---

## Planned scope

- Sizing and starting OpenShift Local for a stack that runs builds, a scanner, GitOps and observability on one node.
- Installing each operator from a pinned version, with manual approval of only the named install plan, one operator at a time.
- Waiting for each operator to report a succeeded state before the next one starts.
- Laying out the three-stage Helm phasing: operators first, then secrets, then infrastructure.
- Standing up the internal registry, package mirror and object store that simulate the air gap.

<div class="callout">
  <p class="callout__title">Not yet written - needs a live cluster</p>
  <p>This chapter covers delivery on OpenShift Local. The pinned operators and the high-side infrastructure are installed and checked on OpenShift Local 4.22; the chapter ships once the full bootstrap run is captured.</p>
</div>
