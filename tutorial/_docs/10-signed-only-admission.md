---
title: "Enforce signed-only admission"
description: "Watch RHACS admission refuse an image the Chains key did not sign, admit and run the image the pipeline signed, and see who may use the break-glass bypass."
duration: 25 minutes
order: 10
part: "Supply-chain integrity"
label: "Module"
kind: module
permalink: /docs/signed-only-admission/
---

## Why this matters

The scan gate and the signature are only claims until the cluster acts on them. In `clavis-apps`, the namespace the delivery layer deploys into, RHACS admission control refuses any workload whose image lacks a signature from the Chains key. An image built outside the pipeline, or one that failed the gate and so was never signed, cannot start there. The one way around the check, a break-glass annotation for emergencies, is refused to anyone who is not a release admin or a cluster administrator.

{% include excalidraw.html file="admission-paths" alt="A Deployment created in clavis-apps. An image signed by the Chains key, by digest, passes the RHACS admission webhook, which checks the signature against the clavis-chains integration and fails closed, and the pod runs. An image without that signature is denied with clavis: image not signed by the Chains key. A break-glass annotation first meets a ValidatingAdmissionPolicy: anyone outside clavis-release-admins is denied, and a release admin bypasses the RHACS check." caption="Figure 10.1: Three ways a workload can arrive in clavis-apps" %}

## Learning objectives

- Read the deploy-time policy and the admission controller settings that enforce it.
- Watch admission refuse an unsigned image and admit the signed one.
- Confirm the admitted image runs and serves.
- Show that only release admins may use the break-glass annotation.

## Before you start

Finish [Sign with Tekton Chains]({{ '/docs/sign-with-chains/' | relative_url }}); its checkpoint must pass, and it removes that module's registry session. Run from the GitOps repo:

```bash
cd "$CLAVIS_HOME/clavis-gitops"
eval "$(crc oc-env)"
```

## Step 1: Read the policy and the admission settings

```bash
grep -E 'policyName|lifecycleStages|enforcementActions|namespace: "|fieldName' stackrox/policies/trusted-signer.yaml.tmpl
grep -A8 'admissionControl:' stackrox/secured-cluster.yaml
```

Expected output:

```text
  policyName: "clavis: image not signed by the Chains key"
  lifecycleStages: [DEPLOY]
  enforcementActions: [SCALE_TO_ZERO_ENFORCEMENT]
    - namespace: "^clavis-apps$"
        - fieldName: Image Signature Verified By
  admissionControl:
    listenOnCreates: true
    listenOnUpdates: true
    listenOnEvents: true
    enforcement: Enabled
    failurePolicy: Fail
    bypass: BreakGlassAnnotation
    contactImageScanners: ScanIfMissing
    timeoutSeconds: 20
```

The policy applies at deploy time, scoped to `clavis-apps`, and passes only images whose signature is verified by the signature integration `bootstrap.sh` created from `cosign.pub` in module 3. With admission control enabled, `SCALE_TO_ZERO_ENFORCEMENT` refuses a violating workload when it is created or updated, and scales one that already exists down to zero. `failurePolicy: Fail` means that if the admission controller cannot answer, the request is refused, so an outage of RHACS does not open the namespace. The webhook covers every namespace except `stackrox`, `kube-system`, `kube-public` and `istio-system`, so the same outage blocks creates and updates across the cluster, including `openshift-*`; restoring the `admission-control` pods in `stackrox` restores service. `bypass: BreakGlassAnnotation` keeps an emergency route, which step 5 limits.

## Step 2: Deploy an unsigned image

A current UBI image from Red Hat, pinned by digest, that the clavis pipeline did not build:

```bash
oc create deployment unsigned-probe -n clavis-apps \
  --image=registry.access.redhat.com/ubi10/ubi-minimal:10.3@sha256:e4afdd8e55559329964e4935c83bfe0dafe65dd3ece550c4e5f531127b6c31ae
```

Expected output:

```text
error: failed to create deployment: admission webhook "policyeval.stackrox.io" denied the request:
The attempted operation violated one or more enforced policies, described below:

Policy: clavis: image not signed by the Chains key
- Description:
    ↳ A workload in clavis-apps runs an image without a signature from the Tekton
      Chains key.
- Rationale:
    ↳ Only images built and signed by the clavis pipelines may run in the delivery
      namespace.
- Remediation:
    ↳ Deploy the image by the digest the pipeline signed.
- Violations:
    - Container 'ubi-minimal' image signature is not verified by the specified signature integration(s).


In case of emergency, add the annotation {"admission.stackrox.io/break-glass": "ticket-1234"} to your deployment with an updated ticket number
```

The image is pinned by digest and comes from a trusted registry. What it lacks is the one property this namespace requires: a signature from the clavis key, which only a pipeline run that reached `emit-image` produces.

## Step 3: Deploy the signed image

{% raw %}
```bash
digest=$(oc get pipelinerun -n clavis --sort-by=.metadata.creationTimestamp \
  -o jsonpath='{range .items[?(@.status.conditions[0].reason=="Succeeded")]}{.status.results[?(@.name=="IMAGE_DIGEST")].value}{"\n"}{end}' | tail -1)
oc create deployment clavis-java -n clavis-apps \
  --image="image-registry.openshift-image-registry.svc:5000/clavis/clavis-java@$digest"
oc rollout status deploy/clavis-java -n clavis-apps --timeout=180s
```
{% endraw %}

Expected output (abridged):

```text
deployment.apps/clavis-java created
Waiting for deployment "clavis-java" rollout to finish: 0 of 1 updated replicas are available...
deployment "clavis-java" successfully rolled out
```

The same webhook admitted this one: RHACS fetched the `.sig` beside the digest and verified it with the public key. The deployment names the image by digest, the form the policy's remediation asks for; a tag could move to an image nobody signed. `clavis-apps` may pull from `clavis` because module 3 bound its ServiceAccounts to `system:image-puller` there.

## Step 4: Check that it runs

```bash
oc logs deploy/clavis-java -n clavis-apps | grep -m1 'started in'
oc exec deploy/clavis-java -n clavis-apps -- curl -s localhost:8080/q/health/ready
```

Expected output (timings differ):

```text
22:07:48 INFO  [io.quarkus] (main) clavis-java 0.1.0-SNAPSHOT on JVM (powered by Quarkus 3.40.2.1) started in 1.436s. Listening on: http://0.0.0.0:8080 and https://0.0.0.0:8443
{
    "status": "UP",
    "checks": [
    ]
}
```

The Quarkus service from [Build the Quarkus image]({{ '/docs/build-the-quarkus-image/' | relative_url }}) is running from the gated, signed digest. Its log also shows OpenTelemetry export warnings, because no collector is deployed yet.

## Step 5: Try the break-glass annotation

Write a Deployment for the unsigned image with the break-glass annotation, then submit it as a cluster administrator who is not a release admin, and as yourself. Both submissions are server-side dry runs; never drop `--dry-run=server` here, because the second one would then create the unsigned workload:

```bash
work=$(mktemp -d "${XDG_RUNTIME_DIR:-${TMPDIR:-/tmp}}/clavis.XXXXXX")
trap 'rm -rf -- "$work"' EXIT
oc create deployment bg-probe -n clavis-apps --dry-run=client -o yaml \
  --image=registry.access.redhat.com/ubi10/ubi-minimal:10.3@sha256:e4afdd8e55559329964e4935c83bfe0dafe65dd3ece550c4e5f531127b6c31ae |
  oc annotate --local -f - admission.stackrox.io/break-glass=ticket-1234 -o yaml > "$work/bg-probe.yaml"
oc create -f "$work/bg-probe.yaml" --dry-run=server \
  --as=clavis-probe --as-group=system:cluster-admins --as-group=system:authenticated
oc create -f "$work/bg-probe.yaml" --dry-run=server
```

Expected output:

```text
Error from server (Forbidden): error when creating "/run/user/1000/clavis.Wd7Fq2nXbA/bg-probe.yaml": deployments.apps "bg-probe" is forbidden: ValidatingAdmissionPolicy 'clavis-apps-break-glass' with binding 'clavis-apps-break-glass' denied request: only clavis-release-admins may set admission.stackrox.io/break-glass in clavis-apps
deployment.apps/bg-probe created (server dry run)
```

RHACS honours the annotation from anyone, so `stackrox/admission-breakglass.yaml` puts a ValidatingAdmissionPolicy in front of it: in `clavis-apps`, only `clavis-release-admins` (and `system:masters`) may set it, on a workload or its pod template. A cluster administrator outside the group is refused. You are in the group, so your dry run is admitted and would bypass the signature check. `--dry-run=server` runs every admission check without creating anything; the impersonation (`--as`) works only because you are already a cluster administrator. The policy stops namespace editors and administrators who are not in the group, not a determined cluster administrator, who can add themselves to `clavis-release-admins` or change the policy. Membership of that group is the trust root, so keep it small and audit changes to it. Pods that workload controllers create, as `kube-system` and `openshift-infra` ServiceAccounts, are not checked again, because their template was checked when the workload was created or changed. Treat each real use as an incident with a ticket number, because it puts an unsigned image into the namespace.

## Try it: change an admitted workload to an unsigned image

Admission also checks updates. Point the running deployment at the unsigned image:

```bash
oc set image deploy/clavis-java -n clavis-apps \
  clavis-java=registry.access.redhat.com/ubi10/ubi-minimal:10.3@sha256:e4afdd8e55559329964e4935c83bfe0dafe65dd3ece550c4e5f531127b6c31ae 2>&1 | grep -E '^Policy|denied'
oc get deploy/clavis-java -n clavis-apps -o jsonpath='{.spec.template.spec.containers[0].image}{"\n"}'
```

Expected output:

```text
error: failed to patch image update to pod template: admission webhook "policyeval.stackrox.io" denied the request:
Policy: clavis: image not signed by the Chains key
image-registry.openshift-image-registry.svc:5000/clavis/clavis-java@sha256:f4443d5aa5651c622a33de54c87d9ced331737716998a23f05bc60d3f0b6a630
```

The update is refused and the deployment keeps the signed digest. Admission checks signatures, not provenance: an image signed by some other run on this cluster would be admitted. [Sign with Tekton Chains]({{ '/docs/sign-with-chains/' | relative_url }}) explains why, and the admission policies on the pipeline namespaces limit who can start such a run.

## Checkpoint

```bash
rm -rf -- "$work"
SIGNED_IMAGE="image-registry.openshift-image-registry.svc:5000/clavis/clavis-java@$digest" \
  stackrox/verify-stackrox.sh
```

22 result lines start with `PASS`: the 19 checks from module 3, the gate passing the signed image, admission admitting it, and, now that a pod runs in `clavis-apps`, the check that a cluster admin outside `clavis-release-admins` cannot add an ephemeral container to it. One line still prints `SKIP` until [Deliver with Argo CD and Rollouts]({{ '/docs/deliver-with-argo/' | relative_url }}) applies the delivery controllers. Leave `clavis-java` running in `clavis-apps`; a later module replaces this hand-made deployment with Argo CD.

## For deeper coverage

- Red Hat, *Red Hat Advanced Cluster Security for Kubernetes: Operating*, the chapters on admission controller enforcement and verifying image signatures.
- The StackRox project (github.com/stackrox/stackrox), for signature integrations and the admission controller.
- The Kubernetes documentation on ValidatingAdmissionPolicy and dynamic admission control.
- The Sigstore cosign documentation (docs.sigstore.dev), for the signature format RHACS verifies.
