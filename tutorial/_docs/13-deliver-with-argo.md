---
title: "Deliver with Argo CD and Rollouts"
description: "Promote a signed digest with one commit, watch an Argo Rollouts canary pause for a decision, see admission refuse a digest the pipeline did not sign, and roll back with git revert."
duration: 40 minutes
order: 13
part: "Delivery on the cluster"
label: "Module"
kind: module
permalink: /docs/deliver-with-argo/
---

## Why this matters

Until now a person put each image into `clavis-apps` by hand. Delivery replaces that with a record: the digest that should run is written in a file in `clavis-gitops`, Argo CD makes the cluster match the file, and Argo Rollouts moves traffic to a new digest in steps that stop for a decision. Promoting a build is one commit, and rolling it back is reverting that commit.

The admission policy from [Enforce signed-only admission]({{ '/docs/signed-only-admission/' | relative_url }}) still decides what runs. That only holds if admission sees what the controllers create, and RHACS admission does not evaluate requests from ServiceAccounts in `kube-system` or any `openshift-*` namespace. OpenShift GitOps installs its default Argo CD and its Rollouts controller in `openshift-gitops`, so a digest delivered through them would never be checked. clavis therefore runs its own Argo CD instance and Rollouts controller in `clavis-delivery`, and refuses workload changes in `clavis-apps` from any `openshift-*` ServiceAccount.

{% include excalidraw.html file="delivery-path" alt="Three columns. In your clavis-gitops clone, applications/clavis-java.yaml holds the lane commit and the signed digest; a git revert commit is the rollback. oc apply -k hands it to the Argo CD instance clavis in clavis-delivery, which syncs a Deployment holding the pod template with zero replicas into clavis-apps. The Argo Rollouts controller in clavis-delivery creates the canary ReplicaSets for a Rollout that steps 50 percent, pause, promote, 100 percent. Every write the controllers make in clavis-apps passes RHACS admission, which asks whether the image is signed by the Chains key." caption="Figure 13.1: A promotion is a commit; the controllers that carry it out are checked by admission like anyone else" %}

## Learning objectives

- Read how an Application pins a lane commit and a signed digest, and how a Rollout takes over a Deployment.
- Deliver both lanes' signed digests through Argo CD.
- Promote a new build through a paused canary.
- Watch admission refuse a digest the pipeline did not sign, and recover with `git revert`.
- Show why the delivery controllers run outside `openshift-*`.

## Before you start

Finish [The transfer gate and the offline build]({{ '/docs/transfer-gate-and-offline-build/' | relative_url }}); both lanes need a signed digest. The `clavis-java` Deployment you made by hand in module 10 is still running in `clavis-apps`. Run from the GitOps repo, in one shell for the whole module. The `oc argo rollouts` commands use the `kubectl-argo-rollouts` plugin from module 0:

```bash
cd "$CLAVIS_HOME/clavis-gitops"
eval "$(crc oc-env)"
```

## Step 1: Read the delivery layer

```bash
grep -E 'namespace:|targetRevision:|- clavis-java=|finalizers' argocd/applications/clavis-java.yaml
grep -A3 'steps:' ../clavis-java/deploy/rollout.yaml
grep -E '^  replicas:' ../clavis-java/deploy/rollout.yaml ../clavis-java/deploy/deployment.yaml
```

Expected output (your commit and digest differ):

```text
  namespace: clavis-delivery
  finalizers:
    targetRevision: 2d91fa55118b0fa202268928a696fd0736fc9f4a
        - clavis-java=image-registry.openshift-image-registry.svc:5000/clavis/clavis-java@sha256:68e54047b2d7e3f440b127309bb661f1ef076b5cc897070057624af154bc4103
    namespace: clavis-apps
      steps:
        - setWeight: 50
        - pause: {}
../clavis-java/deploy/rollout.yaml:  replicas: 2
../clavis-java/deploy/deployment.yaml:  replicas: 0
```

The Application lives in `clavis-delivery` and delivers into `clavis-apps`. It takes the manifests from the lane repository's `deploy/` directory at one commit (`targetRevision`, a SHA, never a branch) and sets the image to one digest. Those two values are the whole promotion record: a commit that changes them moves the cluster, and reverting it moves the cluster back. The finalizer makes deleting the Application also delete what it synced.

In the lane repository, the Deployment is only a pod template with zero replicas. The Rollout points at it (`workloadRef`), owns the two replicas, and on each new template runs one pod on the new digest beside one on the old (`setWeight: 50`), then waits (`pause: {}`) until someone promotes it.

## Step 2: Write your signed digests into the Applications

The digests in git were built on another cluster and do not exist on yours. Take the newest signed digest from each lane:

{% raw %}
```bash
signed_digest() {  # <namespace>: IMAGE_DIGEST of the newest Succeeded PipelineRun
  oc get pipelinerun -n "$1" --sort-by=.metadata.creationTimestamp \
    -o jsonpath='{range .items[?(@.status.conditions[0].reason=="Succeeded")]}{.status.results[?(@.name=="IMAGE_DIGEST")].value}{"\n"}{end}' | tail -1
}
java=$(signed_digest clavis); python=$(signed_digest clavis-highside)
if [ -n "$java" ] && [ -n "$python" ]; then
  sed -i "s|clavis/clavis-java@sha256:[0-9a-f]\{64\}|clavis/clavis-java@$java|" argocd/applications/clavis-java.yaml
  sed -i "s|clavis-highside/clavis-python@sha256:[0-9a-f]\{64\}|clavis-highside/clavis-python@$python|" argocd/applications/clavis-python.yaml
else
  echo "no signed digest yet: finish the transfer gate module first"
fi
grep -h -- '- clavis-' argocd/applications/*.yaml
git commit -qam "deliver both lanes' signed digests"
```
{% endraw %}

Expected output (your digests differ):

```text
        - clavis-java=image-registry.openshift-image-registry.svc:5000/clavis/clavis-java@sha256:a3383132911ba842153263ee65c40eaccd22e9335c0210f1350552dc84e8461d
        - clavis-python=image-registry.openshift-image-registry.svc:5000/clavis-highside/clavis-python@sha256:84ea24ae4c56ae16f03d143432e5364e623aee0e6ebf74fe340c630aaa1a737d
```

Only a run that passed the scan gate has an `IMAGE_DIGEST` result, so these are digests Chains signed. The commit stays in your clone: Argo CD reads the Applications from what you apply, and reads only the lane manifests from GitHub.

## Step 3: Hand delivery to Argo CD

The Deployment from module 10 has a different label selector, which Kubernetes does not let anyone change, so remove it first. `clavis-java` is down until Argo CD syncs:

```bash
oc delete deployment clavis-java -n clavis-apps
oc apply -k argocd/
oc wait application/clavis-java application/clavis-python -n clavis-delivery \
  --for=jsonpath='{.status.health.status}'=Healthy --timeout=600s
oc get pods -n clavis-delivery
oc argo rollouts list rollouts -n clavis-apps
```

Expected output (abridged; names and ages differ):

```text
deployment.apps "clavis-java" deleted
appproject.argoproj.io/clavis created
application.argoproj.io/clavis-java created
application.argoproj.io/clavis-python created
rolloutmanager.argoproj.io/clavis created
argocd.argoproj.io/clavis created
application.argoproj.io/clavis-java condition met
application.argoproj.io/clavis-python condition met
NAME                                  READY   STATUS    RESTARTS   AGE
argo-rollouts-7bcd57bc66-zbfc6        1/1     Running   0          2m
clavis-application-controller-0       1/1     Running   0          2m
clavis-redis-7f6598bc5d-b949d         1/1     Running   0          2m
clavis-repo-server-74875444f9-hn24j   1/1     Running   0          2m
clavis-server-6d8894756d-87vg5        1/1     Running   0          2m
NAME           STRATEGY   STATUS        STEP  SET-WEIGHT  READY  DESIRED  UP-TO-DATE  AVAILABLE
clavis-java    Canary     Healthy       2/2   100         2/2    2        2           2
clavis-python  Canary     Healthy       2/2   100         2/2    2        2           2
```

The GitOps operator started the clavis Argo CD instance and the Rollouts controller in `clavis-delivery`. Argo CD synced each lane's Service, Route, Deployment and Rollout into `clavis-apps`, and RHACS admitted both signed digests. A first sync has no stable version to compare against, so each Rollout went straight to 100%.

The AppProject `clavis` limits these Applications to the two lane repositories, to `clavis-apps`, and to Deployments, Rollouts, Services and Routes, so a change to a lane repository cannot add a RoleBinding or a cluster-wide object.

## Step 4: Build a new digest

Run the Java pipeline again, as in [Run the Java pipeline]({{ '/docs/run-the-java-pipeline/' | relative_url }}), from an unmodified `clavis-java` clone:

```bash
(cd ../clavis-java && tkn pipeline start clavis-java-build -n clavis --use-param-defaults \
  --param git-revision="$(git rev-parse HEAD)" \
  --param central-endpoint=central.stackrox.svc:443 \
  --workspace name=sbom,volumeClaimTemplateFile=tekton/sbom-pvc.yaml \
  --workspace name=dockerconfig,secret=clavis-registry-auth \
  --showlog | grep -E 'PipelineRun started|emitted')
```

Expected output (names and digests differ):

```text
PipelineRun started: clavis-java-build-run-wtqjs
[emit-image : emit] emitted image-registry.openshift-image-registry.svc:5000/clavis/clavis-java@sha256:68e54047b2d7e3f440b127309bb661f1ef076b5cc897070057624af154bc4103
```

The same commit builds to a new digest, because each build applies the errata of the day. The gate passed it, so Chains signs it a few seconds after the run ends.

## Step 5: Promote it

{% raw %}
```bash
digest=$(signed_digest clavis)
[ -n "$digest" ] || echo "no signed digest: check the run from step 4"
[ -n "$digest" ] && sed -i "s|clavis/clavis-java@sha256:[0-9a-f]\{64\}|clavis/clavis-java@$digest|" argocd/applications/clavis-java.yaml
git commit -qam "promote clavis-java ${digest:7:12}"
oc apply -k argocd/
sleep 60
oc argo rollouts get rollout clavis-java -n clavis-apps
```
{% endraw %}

Expected output (abridged; digests and names differ):

```text
application.argoproj.io/clavis-java configured
Name:            clavis-java
Namespace:       clavis-apps
Status:          ॥ Paused
Message:         CanaryPauseStep
Strategy:        Canary
  Step:          1/2
  SetWeight:     50
  ActualWeight:  50
Images:          image-registry.openshift-image-registry.svc:5000/clavis/clavis-java@sha256:68e54047b2d7e3f440b127309bb661f1ef076b5cc897070057624af154bc4103 (canary)
                 image-registry.openshift-image-registry.svc:5000/clavis/clavis-java@sha256:a3383132911ba842153263ee65c40eaccd22e9335c0210f1350552dc84e8461d (stable)
...
⟳ clavis-java                            Rollout     ॥ Paused      44h
├──# revision:8
│  └──⧉ clavis-java-7db6bd6c94           ReplicaSet  ✔ Healthy     59s  canary
│     └──□ clavis-java-7db6bd6c94-v4zjz  Pod         ✔ Running     59s  ready:1/1
├──# revision:7
│  └──⧉ clavis-java-6689565ccf           ReplicaSet  ✔ Healthy     15h  stable
│     └──□ clavis-java-6689565ccf-zkqvd  Pod         ✔ Running     15h  ready:1/1
```

Argo CD wrote the new digest into the Deployment's template. The Rollouts controller saw the new template, started one pod on it in a new ReplicaSet, scaled the stable ReplicaSet to one, and stopped at the pause. RHACS admitted the canary ReplicaSet because the controller that created it runs in `clavis-delivery`, where admission checks it. Without a service mesh, "50%" means one pod of two: the Service sends requests to both.

## Step 6: Check the canary and promote

```bash
canary=$(oc get rollout clavis-java -n clavis-apps -o jsonpath='{.status.currentPodHash}')
oc exec -n clavis-apps "$(oc get pod -n clavis-apps -l rollouts-pod-template-hash="$canary" -o name | head -1)" \
  -- curl -s localhost:8080/q/health/ready
oc argo rollouts promote clavis-java -n clavis-apps
oc argo rollouts status clavis-java -n clavis-apps --timeout 180s
```

Expected output:

```text
{
    "status": "UP",
    "checks": [
    ]
}
rollout 'clavis-java' promoted
Progressing - old replicas are pending termination
Healthy
```

The pause is where the decision goes: here a readiness check on the canary pod, in practice whatever evidence the team trusts. `promote` moves past the pause to the last step, 100%, and the controller replaces the old pod. `status` returns once the Rollout is healthy, in a few seconds.

## Step 7: Promote the wrong digest

A digest copied from the wrong place, here the unsigned UBI image from module 10:

```bash
sed -i "s|- clavis-java=.*|- clavis-java=registry.access.redhat.com/ubi10/ubi-minimal@sha256:e4afdd8e55559329964e4935c83bfe0dafe65dd3ece550c4e5f531127b6c31ae|" \
  argocd/applications/clavis-java.yaml
git commit -qam "promote clavis-java (wrong digest)"
oc apply -k argocd/
sleep 45
oc get application clavis-java -n clavis-delivery
oc get application clavis-java -n clavis-delivery \
  -o jsonpath='{range .status.operationState.syncResult.resources[?(@.kind=="Deployment")]}{.status}: {.message}{"\n"}{end}' |
  grep -E 'SyncFailed|^Policy|signature'
oc argo rollouts list rollouts -n clavis-apps
```

Expected output (abridged):

```text
application.argoproj.io/clavis-java configured
NAME          SYNC STATUS   HEALTH STATUS
clavis-java   OutOfSync     Healthy
SyncFailed: error when patching "/dev/shm/3645149693": admission webhook "policyeval.stackrox.io" denied the request:
Policy: clavis: image not signed by the Chains key
    ↳ A workload in clavis-apps runs an image without a signature from the Tekton
    - Container 'clavis-java' image signature is not verified by the specified signature integration(s).
NAME           STRATEGY   STATUS        STEP  SET-WEIGHT  READY  DESIRED  UP-TO-DATE  AVAILABLE
clavis-java    Canary     Healthy       2/2   100         2/2    2        2           2
clavis-python  Canary     Healthy       2/2   100         2/2    2        2           2
```

Admission refused Argo CD's patch to the Deployment, so the template never changed, no canary started, and both pods still run the signed digest. The Application reports `OutOfSync`: git and the cluster disagree, which is the correct state until someone fixes git.

## Step 8: Roll back with git revert

```bash
git revert --no-edit HEAD
oc apply -k argocd/
if [ "$(oc get application clavis-java -n clavis-delivery -o jsonpath='{.status.operationState.phase}')" = Running ]; then
  oc patch application clavis-java -n clavis-delivery --type merge \
    -p '{"status":{"operationState":{"phase":"Terminating"}}}'
fi
sleep 10
oc get application clavis-java -n clavis-delivery \
  -o 'custom-columns=NAME:.metadata.name,SYNC:.status.sync.status,HEALTH:.status.health.status,LAST-SYNC:.status.operationState.phase'
```

Expected output (abridged; your commit differs):

```text
[main 8a6a7d2] Revert "promote clavis-java (wrong digest)"
 Date: Wed Dec 30 10:57:43 2026 -0500
 1 file changed, 1 insertion(+), 1 deletion(-)
application.argoproj.io/clavis-java configured
application.argoproj.io/clavis-java patched
NAME          SYNC     HEALTH    LAST-SYNC
clavis-java   Synced   Healthy   Failed
```

The revert puts the signed digest back in git, and the Application is in sync again at once because the cluster never left it. The `if` ends the failed sync. An automated sync keeps the source it started with, image included, and retries it when it fails, so without this step Argo CD would keep resubmitting the unsigned digest (admission refusing each attempt) and hold off the next promotion until the retries ran out. Patching the phase to `Terminating` is what `argocd app terminate-op` does. Patch it only while the phase is `Running`: on a sync that has already ended, the phase stays stuck at `Terminating`.

## Try it: abort a canary

Promote the digest from step 2 again (`$java`, still set in this shell), then abort at the pause instead of promoting:

```bash
sed -i "s|clavis/clavis-java@sha256:[0-9a-f]\{64\}|clavis/clavis-java@$java|" argocd/applications/clavis-java.yaml
git commit -qam "promote clavis-java (to abort)" && oc apply -k argocd/ && sleep 50
oc argo rollouts abort clavis-java -n clavis-apps
git revert --no-edit HEAD && oc apply -k argocd/ && sleep 30
oc argo rollouts status clavis-java -n clavis-apps --timeout 120s
```

Expected output (abridged):

```text
rollout 'clavis-java' aborted
[main 6c2571e] Revert "promote clavis-java (to abort)"
application.argoproj.io/clavis-java configured
Healthy
```

`abort` scales the canary ReplicaSet to zero and sends all traffic to the stable one, and the Rollout reports `Degraded` until git agrees. Reverting the commit makes git match the stable digest again, and the Rollout returns to `Healthy`. An abort is the fast stop; the revert is what keeps Argo CD from trying the same digest again. The digest from step 2 is older than the one running since step 5, so this canary is a downgrade; Argo CD and the Rollout treat it like any other change, and the abort leaves every pod on the newer digest.

## Try it: which controllers admission checks

Submit the same unsigned Deployment as three controllers. `--as-group=system:masters` gives each one full RBAC, so only admission differs. These are server-side dry runs; never drop `--dry-run=server`:

```bash
work=$(mktemp -d "${XDG_RUNTIME_DIR:-${TMPDIR:-/tmp}}/clavis.XXXXXX")
trap 'rm -rf -- "$work"' EXIT
oc create deployment probe -n clavis-apps --dry-run=client -o yaml \
  --image=registry.access.redhat.com/ubi10/ubi-minimal:10.3@sha256:e4afdd8e55559329964e4935c83bfe0dafe65dd3ece550c4e5f531127b6c31ae > "$work/probe.yaml"
for sa in kube-system:replicaset-controller \
          openshift-gitops:openshift-gitops-argocd-application-controller \
          clavis-delivery:clavis-argocd-application-controller; do
  echo "== $sa"
  oc create -f "$work/probe.yaml" --dry-run=server --as="system:serviceaccount:$sa" --as-group=system:masters 2>&1 |
    grep -E 'created|denied|^Policy'
done
```

Expected output (lines cut at the right):

```text
== kube-system:replicaset-controller
deployment.apps/probe created (server dry run)
== openshift-gitops:openshift-gitops-argocd-application-controller
The deployments "probe" is invalid: : ValidatingAdmissionPolicy 'clavis-apps-platform-controllers' with binding 'clavis-apps-platform-controllers' denied request: clavis-apps: openshift-* ServiceAccou...
== clavis-delivery:clavis-argocd-application-controller
Error from server (Failed currently enforced policies from RHACS): error when creating "/run/user/1000/clavis.pxyyek/probe.yaml": admission webhook "policyeval.stackrox.io" denied the request:
Policy: clavis: image not signed by the Chains key
```

The first line is the gap: RHACS admitted an unsigned image because the request came from `kube-system`. For `kube-system` that is acceptable in `clavis-apps`, because those controllers only expand objects RHACS already checked, such as the ReplicaSets of an admitted Deployment. The second identity is the default Argo CD, which this module does not use; RHACS would have skipped it too, so `infrastructure/admission-apps-controllers.yaml` refuses it instead. The third is the clavis Argo CD, and RHACS checks it.

Moving the controllers out of `openshift-*` creates its own risk. The cluster-scoped Rollouts ServiceAccount can read every Secret on the cluster, the Chains key included, so whoever can run a pod as it, or read its token, can forge a signature. `infrastructure/admission-delivery.yaml` lets only the GitOps operator, `kube-system` controllers and `clavis-release-admins` create workloads in `clavis-delivery`, keeps `exec`, port-forward, ephemeral containers and new tokens to release admins, and the TektonConfig keeps the Pipelines operator from giving its `pipeline` ServiceAccount `edit` there.

## Checkpoint

```bash
rm -rf -- "$work"
SIGNED_IMAGE="image-registry.openshift-image-registry.svc:5000/clavis/clavis-java@$(signed_digest clavis)" \
  stackrox/verify-stackrox.sh
```

All 23 result lines start with `PASS`. The two that printed `SKIP` earlier now run: a cluster admin outside `clavis-release-admins` cannot start a pod as `argo-rollouts`, nor add an ephemeral container in `clavis-apps`. The end of the output:

```text
PASS  clavis-apps: unsigned via clavis-delivery Argo CD          (rhacs)
PASS  clavis-apps: unsigned via clavis-delivery Rollouts         (rhacs)
PASS  clavis-apps: unsigned via openshift-gitops Argo CD         (vap)
PASS  clavis-delivery: who can read Secrets, exec, proxy or mint tokens (expected)
PASS  clavis-delivery: applied, not requested as a project       (applied)
PASS  clavis-delivery: pod as argo-rollouts from outside release admins (denied)
PASS  clavis-apps: ephemeral container from outside release admins (denied)
```

Check 20 asks the API server who may read Secrets, exec, attach, port-forward, proxy or mint tokens in `clavis-delivery`, and fails on anyone who is not a platform component, a delivery controller or a release admin. Admission cannot stop a Secret read, and each ServiceAccount's `dockercfg` Secret holds a token for it, so RBAC there is the control and this check watches it.

## For deeper coverage

- The Argo CD documentation (argo-cd.readthedocs.io), on Applications, AppProjects, automated sync and sync retries.
- The Argo Rollouts documentation (argoproj.github.io/argo-rollouts), on canary steps, `workloadRef` and abort.
- Red Hat, *Red Hat OpenShift GitOps*, on namespace-scoped Argo CD instances and the RolloutManager.
- Red Hat, *Red Hat Advanced Cluster Security for Kubernetes: Operating*, the chapters on admission controller enforcement.
