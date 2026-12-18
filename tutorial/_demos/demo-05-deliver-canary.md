---
title: "Demo 05: Deliver and canary rollout"
demo_number: "05"
status: "CRC-provable"
runtime: "Argo CD / Argo Rollouts / clavis-gitops"
time: "~15 min"
demo_script: "demo-05-deliver-canary.sh"
run_command: "./demo-05-deliver-canary.sh"
cluster_required: true
prev_url: "/demos/demo-04-scan-gate/"
prev_title: "Demo 04: Scan and admission gate"
next_url: "/demos/demo-06-observe-close/"
next_title: "Demo 06: Observe and close the loop"
---

Delivery reads manifests pinned by digest from clavis-gitops, so what runs is exactly what was gated and signed. A canary limits the blast radius of a bad release.

<div class="callout">
  <p class="callout__title">Not yet run, needs a live cluster</p>
  <p>This step runs on OpenShift Local (CRC 5), which is not yet stood up. The script and narration are written and reviewed; the captured output lands once the cluster is up. The commands below have not been run end to end yet.</p>
</div>

## What the script does

1. `oc apply -f argocd/application.yaml`. Registers the clavis-gitops Application.
2. `argocd app sync clavis --prune` and `argocd app wait clavis --health`. Reconciles the digest-pinned manifests.
3. `oc argo rollouts get rollout clavis-java --watch`. Shows the canary stepping through its weights.
4. `oc argo rollouts promote clavis-java`. Advances past the pause to full traffic.
5. A second release, then `oc argo rollouts abort clavis-java` and `oc argo rollouts undo clavis-java`. Rolls back to the previous revision.

## What to watch

- The Application is `Synced` and `Healthy`, and the image field holds a `@sha256:` digest.
- The canary ReplicaSet receives a fraction of traffic before promotion.
- After rollback the stable ReplicaSet serves all traffic and the Application stays in sync with Git.

## CRC-provable vs needs a FIPS cluster

All of this step is CRC-provable.

## Reference

- [Chapter 15: Argo CD and Rollouts]({{ '/docs/15-argocd-and-rollouts/' | relative_url }})
- [Demo script](https://github.com/{{ site.github_username }}/{{ site.github_repo }}/tree/main/demo)
