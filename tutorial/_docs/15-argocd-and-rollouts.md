---
title: "Argo CD and Rollouts"
order: 15
part: Delivery on the cluster
description: "Deliver signed images through Argo CD and promote them with an Argo Rollouts canary."
---

## Planned scope

- Defining an Argo CD project and one application per environment, driven from the shared GitOps repository.
- Pinning deployments to an image digest rather than a tag.
- A canary rollout that shifts traffic in steps and pauses for a promotion decision.
- Rolling back automatically when the canary fails its checks.
- Where the admission policy from the previous chapter sits in the delivery path.

<div class="callout">
  <p class="callout__title">Not yet written - needs a live cluster</p>
  <p>This chapter covers delivery that runs on OpenShift Local (CRC 5), which is not yet stood up. The build and signing chapters it depends on are complete; this one ships once the cluster run is captured.</p>
</div>

