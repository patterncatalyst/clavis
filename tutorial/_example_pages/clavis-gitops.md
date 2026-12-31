---
title: "clavis-gitops"
description: "The shared delivery repository: cluster bootstrap, signing, scanning, Argo CD and Rollouts, observability, and the project plan."
---

The delivery repository deploys both build lanes. It holds the OpenShift Local
bootstrap, the air-gap infrastructure, Tekton Chains signing, StackRox scanning
and admission, Argo CD and Argo Rollouts delivery, and observability.

Repository:

https://github.com/patterncatalyst/clavis-gitops

## What is inside

- `operators/` and `bootstrap/`: pinned operator Subscriptions and the script
  that approves only the named InstallPlans.
- `infrastructure/`: the high-side namespaces, the package mirror, egress and
  ingress NetworkPolicies, the BuildRun admission policies and the Chains
  configuration, with `verify-airgap.sh` and `verify-signing.sh` to check them.
- `tools/`: the pipeline's tool images, pinned per cluster by digest.
- `stackrox/`: RHACS Central and the secured cluster, the offline vulnerability
  bundle, the scan-gate and signed-only policies, and `verify-stackrox.sh`.
- `argocd/`: the clavis Argo CD instance, the Rollouts controller and the two
  Applications that hold each lane's signed digest.
- `observability/`: the OpenTelemetry collector, Grafana behind the OpenShift
  oauth-proxy, and `verify-observability.sh`.
- `docs/SURVEY.md`: the tool, operator, and base-image versions the builds pin.
- `_plans/`: the full build plan.
- The license files for code (Apache 2.0) and written content (CC BY 4.0).

## Chapters that use it

- [Bootstrap the platform]({{ '/docs/bootstrap-the-platform/' | relative_url }})
- [Sign with Tekton Chains]({{ '/docs/sign-with-chains/' | relative_url }})
- [Enforce signed-only admission]({{ '/docs/signed-only-admission/' | relative_url }})
- [Deliver with Argo CD and Rollouts]({{ '/docs/deliver-with-argo/' | relative_url }})
- [Observe and close the loop]({{ '/docs/observe-and-close/' | relative_url }})
- [Walkthrough demo]({{ '/demos/' | relative_url }})

Back to [all examples]({{ '/examples/' | relative_url }}).
