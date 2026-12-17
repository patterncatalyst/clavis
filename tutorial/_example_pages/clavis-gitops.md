---
title: "clavis-gitops"
description: "The shared delivery repository: cluster bootstrap, signing, scanning, Argo CD and Rollouts, observability, and the project plan."
---

The delivery repository deploys both build lanes. It is designed to hold the
OpenShift Local bootstrap, Shipwright builds with Tekton Chains signing,
StackRox scanning, Argo CD and Argo Rollouts delivery, and observability.

Repository:

https://github.com/patterncatalyst/clavis-gitops

<div class="callout">
  <p class="callout__title">Delivery is not stood up yet</p>
  <p>The live delivery has not been run on a cluster. The cluster bootstrap,
  signing, scanning, Argo CD and Rollouts, and observability chapters are
  placeholders until a cluster run is captured. The repository today holds the
  pinned-version survey, the build plan, and the licenses. Nothing here has
  been proven end to end on a cluster.</p>
</div>

## What is inside

- `docs/SURVEY.md`: the tool, operator, and base-image versions the builds pin.
- `_plans/`: the full build plan.
- The license files for code (Apache 2.0) and written content (CC BY 4.0).

## Chapters that use it

These chapters are placeholders for now:

- [CRC bootstrap and operators]({{ '/docs/12-crc-bootstrap-and-operators/' | relative_url }})
- [Chains signing, live]({{ '/docs/13-chains-signing-live/' | relative_url }})
- [StackRox policy and admission]({{ '/docs/14-stackrox-policy-and-admission/' | relative_url }})
- [Argo CD and Rollouts]({{ '/docs/15-argocd-and-rollouts/' | relative_url }})
- [Observability]({{ '/docs/16-observability/' | relative_url }})
- [The walkthrough]({{ '/docs/17-the-walkthrough/' | relative_url }})

The build chapters that come first are complete, and the signing design in
[Signing design]({{ '/docs/10-signing-design/' | relative_url }}) describes what the delivery layer will enforce.

Back to [all examples]({{ '/examples/' | relative_url }}).
