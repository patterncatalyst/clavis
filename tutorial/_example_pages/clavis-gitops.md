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
  <p class="callout__title">Delivery is partly built</p>
  <p>The pinned operators, the high-side air-gap infrastructure, the admission
  rules and the Tekton Chains signing configuration are applied and checked on
  OpenShift Local 4.22. StackRox, Argo CD and Rollouts, and observability are not
  built yet, so the delivery has not been run end to end.</p>
</div>

## What is inside

- `operators/` and `bootstrap/`: pinned operator Subscriptions and the script
  that approves only the named InstallPlans.
- `infrastructure/`: the high-side namespaces, the package mirror, egress and
  ingress NetworkPolicies, the BuildRun admission policies and the Chains
  configuration, with `verify-airgap.sh` and `verify-signing.sh` to check them.
- `docs/SURVEY.md`: the tool, operator, and base-image versions the builds pin.
- `_plans/`: the full build plan.
- The license files for code (Apache 2.0) and written content (CC BY 4.0).

## Chapters that use it

These chapters ship as each delivery phase is run on the cluster:

- [Bootstrap the platform]({{ '/docs/bootstrap-the-platform/' | relative_url }})
- [Sign with Tekton Chains]({{ '/docs/sign-with-chains/' | relative_url }})
- [Enforce signed-only admission]({{ '/docs/signed-only-admission/' | relative_url }})
- [Deliver with Argo CD and Rollouts]({{ '/docs/deliver-with-argo/' | relative_url }})
- [Observe and close the loop]({{ '/docs/observe-and-close/' | relative_url }})
- [Walkthrough demo]({{ '/demos/' | relative_url }})

The build chapters that come first are complete, and the signing design in
[Sign with Tekton Chains]({{ '/docs/sign-with-chains/' | relative_url }}) describes what the delivery layer will enforce.

Back to [all examples]({{ '/examples/' | relative_url }}).
