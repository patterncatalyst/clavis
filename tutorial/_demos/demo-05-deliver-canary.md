---
title: "Demo 05: Deliver and canary rollout"
demo_number: "05"
status: "CRC-provable"
runtime: "Argo CD / Argo Rollouts / clavis-gitops"
time: "~30 s"
demo_script: "demo-05-deliver-canary.sh"
run_command: "./demo-05-deliver-canary.sh"
cluster_required: true
prev_url: "/demos/demo-04-scan-gate/"
prev_title: "Demo 04: Scan and admission gate"
next_url: "/demos/demo-06-observe-close/"
next_title: "Demo 06: Observe and close the loop"
---

A promotion is one commit that changes the digest in an Argo CD Application. Argo Rollouts runs the new digest beside the old one and waits for a decision. The delivery controllers run in `clavis-delivery`, where RHACS admission checks them, so a digest the pipeline never signed cannot reach a pod through them either, and the fix is reverting the commit.

The promotions are commits in your `clavis-gitops` clone; Argo CD reads the Applications from what you apply. Run this step on a branch you can throw away. The script stops if the clone is on `main` or `argocd/` has uncommitted changes.

## What the script does

| Step | Commands | Result |
|---|---|---|
| 1 | `oc apply -k argocd/`, `oc get application`, `oc argo rollouts list rollouts` | Both lanes synced, healthy and at 100% |
| 2 | `sed` the newest signed digest into `argocd/applications/clavis-java.yaml`, `git commit`, `oc apply -k argocd/` | The Rollout pauses at 50% with one pod on each digest |
| 3 | readiness check on the canary pod, `oc argo rollouts promote`, then wait for the old pod to go | The new digest serves all traffic |
| 4 | commit an unsigned image as the digest and apply it | RHACS admission refuses Argo CD's patch; the pods do not change |
| 5 | `git revert`, apply, end the failed sync | The Application is back in sync with the signed digest |

## Captured output

Abridged; digests and names differ:

```text
Step 1: Delivery as it stands
NAME            SYNC STATUS   HEALTH STATUS
clavis-java     Synced        Healthy
clavis-python   Synced        Healthy

Step 2: Promote the newest signed digest
application.argoproj.io/clavis-java configured
rollout.argoproj.io/clavis-java condition met
Status:          ॥ Paused
Message:         CanaryPauseStep
  Step:          1/2
  SetWeight:     50
  ActualWeight:  50
Images:          image-registry.openshift-image-registry.svc:5000/clavis/clavis-java@sha256:286ef8583ea07cf9053f03c06e1717b1bb0c0c68f9c88abad4f32ab1754bcebb (stable)
                 image-registry.openshift-image-registry.svc:5000/clavis/clavis-java@sha256:fab813da72e62da435f431245ae9100e7957bf540435b422cf2c3a9156e9ec99 (canary)

Step 3: Check the canary and promote
{"status":"UP","checks":[]}
rollout 'clavis-java' promoted
Progressing - old replicas are pending termination
Healthy
pod/clavis-java-669ddc87b7-57rr6 condition met

Step 4: Promote a digest the pipeline never signed
NAME          SYNC STATUS   HEALTH STATUS
clavis-java   OutOfSync     Healthy
Policy: clavis: image not signed by the Chains key
    - Container 'clavis-java' image signature is not verified by the specified signature integration(s).
NAME           STRATEGY   STATUS        STEP  SET-WEIGHT  READY  DESIRED  UP-TO-DATE  AVAILABLE
clavis-java    Canary     Healthy       2/2   100         2/2    2        2           2

Step 5: Roll back with git revert
Revert "promote clavis-java (wrong digest)"
application.argoproj.io/clavis-java patched
NAME          SYNC     HEALTH    LAST-SYNC
clavis-java   Synced   Healthy   Failed
```

## What to watch

- The Rollout pauses with one pod on each digest; without a service mesh, 50% means one pod of two behind the same Service.
- After the wrong promotion the Application is `OutOfSync` while the Rollout stays `Healthy` on the signed digest: git and the cluster disagree until git is fixed.
- `LAST-SYNC: Failed` after the revert is the ended sync of the unsigned digest; the Application itself is `Synced`.

## CRC-provable vs needs a FIPS cluster

All of this step is CRC-provable.

## Reference

- [Deliver with Argo CD and Rollouts]({{ '/docs/deliver-with-argo/' | relative_url }})
- [Demo script](https://github.com/{{ site.github_username }}/{{ site.github_repo }}/tree/main/demo)
