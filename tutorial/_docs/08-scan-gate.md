---
title: "The scan gate"
description: "Check that Central has an enforced build-stage policy, run the same roxctl image check the pipeline runs against the image you built and against an old image with fixable CVEs, and read why the gate passes everything when no policy is enforced."
duration: 30 minutes
order: 8
part: "Supply-chain integrity"
label: "Module"
kind: module
permalink: /docs/scan-gate/
---

## Why this matters

A signature says which key signed an image, not whether the image is safe to run. The scan gate is the step that turns a scanner's findings into a stopped pipeline: `roxctl image check` asks Central to evaluate its build-stage policies against the digest, and exits non-zero when an enforced one is violated. The gate's strength lives outside the pipeline, in which policies Central enforces. With none enforced, every image passes and the gate still looks green, so this module checks the policies before it trusts a result.

{% include excalidraw.html file="scan-gate-decision" alt="One scan-gate run. roxctl image check sends repo@sha256 to RHACS Central, which runs offline. Scanner V4 finds the packages and CVEs, and the build-stage policies decide. With no enforced violation roxctl exits 0 and emit-image runs; with an enforced violation it exits 1 and emit-image is skipped. If no build-stage policy is enforced at all, every image passes." caption="Figure 8.1: Only enforced build-stage policies can fail the gate" %}

## Learning objectives

- Confirm that Central has accepted and enforces the clavis build-stage policy.
- Run `roxctl image check` from your workstation with the same token and namespace the pipeline uses.
- Watch the gate pass the image you built and fail an old UBI image with fixable CVEs.
- Count the fixable Important and Critical CVEs with `roxctl image scan`.

## Before you start

Finish [Run the Java pipeline]({{ '/docs/run-the-java-pipeline/' | relative_url }}) so the cluster holds a gated image, and the checkpoint of [SBOM with Syft]({{ '/docs/generate-the-sbom/' | relative_url }}) so its registry session is gone, and have `roxctl` 5.0.2 and `jq` from [Start here]({{ '/docs/start-here/' | relative_url }}). Central's vulnerability data must be loaded; if the [Bootstrap the platform]({{ '/docs/bootstrap-the-platform/' | relative_url }}) checkpoint reported `the matcher is not initialized`, wait for it to pass first.

## Step 1: Confirm the gate is armed

{% raw %}
```bash
eval "$(crc oc-env)"
oc get securitypolicy -n stackrox -o 'custom-columns=NAME:.metadata.name,STAGES:.spec.lifecycleStages,ENFORCE:.spec.enforcementActions,ACCEPTED:.status.conditions[?(@.type=="AcceptedByCentral")].status'
grep -A16 '^spec:' "$CLAVIS_HOME/clavis-gitops/stackrox/policies/fixable-cve-build-gate.yaml" | grep -E 'policyName|lifecycle|enforcement|fieldName|value:'
```
{% endraw %}

Expected output:

```text
NAME                            STAGES     ENFORCE                       ACCEPTED
clavis-fixable-cve-build-gate   [BUILD]    [FAIL_BUILD_ENFORCEMENT]      True
clavis-trusted-signer           [DEPLOY]   [SCALE_TO_ZERO_ENFORCEMENT]   True
  policyName: "clavis: fixable Important or Critical CVE"
  lifecycleStages: [BUILD]
  enforcementActions: [FAIL_BUILD_ENFORCEMENT]
        - fieldName: Fixed By
          values: [{value: ".*"}]
        - fieldName: Severity
          values: [{value: ">=IMPORTANT"}]
```

The policies live in git as `SecurityPolicy` resources and Central accepted both. The build gate fires on any vulnerability of Important severity or higher that has a fixed version; `FAIL_BUILD_ENFORCEMENT` is what makes `roxctl image check` exit non-zero for it. A vulnerability with no fix yet does not stop the build, because rebuilding could not remove it. The second policy acts at deploy time and is the subject of [Enforce signed-only admission]({{ '/docs/signed-only-admission/' | relative_url }}).

## Step 2: Open a roxctl session

The pipeline task reaches Central through its in-cluster service. From your workstation, use Central's route and the CA Central signs it with, and read the scan gate's API token only into the environment of each `roxctl` command:

{% raw %}
```bash
work=$(mktemp -d "${XDG_RUNTIME_DIR:-${TMPDIR:-/tmp}}/clavis.XXXXXX")
trap 'rm -rf -- "$work"' EXIT
oc get secret central-tls -n stackrox -o jsonpath='{.data.ca\.pem}' | base64 -d > "$work/central-ca.pem"
central=$(oc get route central -n stackrox -o jsonpath='{.spec.host}'):443
rox() {
  ROX_API_TOKEN="$(oc get secret stackrox-roxctl-token -n clavis -o jsonpath='{.data.token}' | base64 -d)" \
    roxctl "$@" --endpoint "$central" --ca "$work/central-ca.pem"
}
reg=image-registry.openshift-image-registry.svc:5000
```
{% endraw %}

The token is the one [Bootstrap the platform]({{ '/docs/bootstrap-the-platform/' | relative_url }}) created for the `clavis` namespace, with RHACS's Continuous Integration role. The `rox` function never stores it in a shell variable or prints it.

## Step 3: Check the image you built

{% raw %}
```bash
digest=$(oc get pipelinerun -n clavis --sort-by=.metadata.creationTimestamp \
  -o jsonpath='{range .items[?(@.status.conditions[0].reason=="Succeeded")]}{.status.results[?(@.name=="IMAGE_DIGEST")].value}{"\n"}{end}' | tail -1)
rox image check --image "$reg/clavis/clavis-java@$digest" --namespace clavis --send-notifications=false --output table
echo "exit=$?"
```
{% endraw %}

Expected output (the table is wider than shown):

```text
Policy check results for image: image-registry.openshift-image-registry.svc:5000/clavis/clavis-java@sha256:f4443d5a...
(TOTAL: 1, LOW: 1, MEDIUM: 0, HIGH: 0, CRITICAL: 0)

+----------------------------------+----------+--------------+-------------------------------
|              POLICY              | SEVERITY | BREAKS BUILD |                    DESCRIPTION
+----------------------------------+----------+--------------+-------------------------------
| Red Hat Package Manager in Image |   LOW    |      -       | Alert on deployments with comp
+----------------------------------+----------+--------------+-------------------------------
WARN:	A total of 1 policies have been violated
exit=0
```

This is the check the pipeline's `scan-gate` task ran. Central cannot read the internal registry itself, so `--namespace clavis` tells it to have the cluster's Sensor read the image with that namespace's pull secrets. The one violation is a built-in RHACS policy with a `-` under BREAKS BUILD: it is reported, and it does not fail the check. The runtime image keeps `microdnf` so the `microdnf upgrade` in its Containerfile can apply errata.

## Step 4: Check an image with fixable CVEs

Import a 2022 build of `ubi9/ubi-minimal` into the internal registry, where the gate looks, and check it:

```bash
src=registry.access.redhat.com/ubi9/ubi-minimal@sha256:058913b247adb61e488c14ee8ab0f5c8022fd08dc945a9d900a02f32effde5c2
oc import-image gate-probe:old -n clavis --from="$src" --confirm | head -1
rox image check --image "$reg/clavis/gate-probe@${src#*@}" --namespace clavis --send-notifications=false --output table > "$work/old.txt" 2>&1
echo "exit=$?"
tail -4 "$work/old.txt"
```

Expected output (abridged):

```text
imagestream.image.openshift.io/gate-probe imported
exit=1
ERROR:	failed policies found: 2 policies violated that are failing the check
ERROR:	Policy "Fixable Severity at least Important" - Possible remediation: "Use your package manager to update to a fixed version in future builds or ...
ERROR:	Policy "clavis: fixable Important or Critical CVE" - Possible remediation: "Rebuild on the patched base image or dependency; Renovate opens the change."
ERROR:	checking image failed: failed policies found: 2 policies violated that are failing the check
```

If you stop here or this step fails, delete the probe with `oc delete imagestream gate-probe -n clavis`; it is an image with known fixable CVEs.

Two policies break the build: the clavis policy from step 1 and RHACS's built-in "Fixable Severity at least Important", which this Central also enforces at build time. In the pipeline, the same exit status fails `scan-gate`, and `emit-image` is skipped, so the image never gets `IMAGE_URL` and `IMAGE_DIGEST` results and Chains never signs it.

The policy's remediation text names Renovate, which is configured in the build repos but does not run against them yet; today a person raises the change.

## Try it: count what the gate is counting

`roxctl image scan` returns the vulnerabilities behind the policy result. Count the fixable Important and Critical ones in both images:

{% raw %}
```bash
for img in "clavis-java@$digest" "gate-probe@${src#*@}"; do
  printf '%s ' "${img%%@*}"
  rox image scan --image "$reg/clavis/$img" --namespace clavis --output json |
    jq '[.result.vulnerabilities[] | select(.cveSeverity == "CRITICAL" or .cveSeverity == "IMPORTANT")
         | select(.componentFixedVersion != "")] | length'
done
```
{% endraw %}

Expected output:

```text
clavis-java 0
gate-probe 84
```

The image you built has none: its base is pinned to a recent build and the Containerfile applies errata on top. The 2022 image has 84 findings (a CVE that affects two packages counts twice), each with a fixed version a rebuild would pick up. Replace `length` with `.[0:3]` to see the CVE IDs, components and fixed versions. Central matched these offline, against the vulnerability bundle you loaded in module 3, so the gate knows only the CVEs published before that bundle was built. A newer bundle can add findings, and a stale one lets an image with a newer CVE through; on an air-gapped cluster, carrying a fresh bundle across is part of running the gate.

## Checkpoint

Remove the probe image and the session directory, then confirm the gate still behaves:

```bash
oc delete imagestream gate-probe -n clavis
rm -rf -- "$work"
"$CLAVIS_HOME/clavis-gitops/stackrox/verify-stackrox.sh"
```

Expected output: the `imagestream ... deleted` line, then 19 result lines that start with `PASS` and the two `SKIP` lines from module 3, among them:

```text
PASS  fixable-CVE build gate                                     (enforced)
PASS  image check: old UBI image with fixable CVEs               (fails)
```

The script checks the build policy is still enforced, imports its own old image, confirms the gate fails it, and cleans up. A `FAIL` line names the check and the result it got. Next, [Sign with Tekton Chains]({{ '/docs/sign-with-chains/' | relative_url }}) verifies the signature Chains added to the image that passed.

## For deeper coverage

- Red Hat, *Red Hat Advanced Cluster Security for Kubernetes: Operating*, the chapters on build-time policy enforcement and `roxctl image check`.
- The StackRox project (github.com/stackrox/stackrox), for the policy model and Scanner V4.
- Red Hat, *Red Hat Advanced Cluster Security for Kubernetes: Configuring*, on policy as code with `SecurityPolicy` resources.
- Red Hat Product Security, the severity ratings page (access.redhat.com/security/updates/classification), for what Important and Critical mean.
