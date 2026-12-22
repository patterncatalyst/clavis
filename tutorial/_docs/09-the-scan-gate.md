---
title: "The scan gate"
order: 9
part: Supply-chain integrity
description: "Fail the pipeline on fixable vulnerabilities with roxctl image check, run it against an offline vulnerability database in the air gap, and understand why the gate fails open when Central has no enforced policy."
duration: 40 minutes
---

## Learning objectives

By the end of this chapter you can:

- Read the `clavis-scan-gate` Task and explain how a non-zero `roxctl` exit becomes a failed pipeline.
- Say why the pipeline does not name policies, and where enforcement is configured.
- Explain the one condition under which this gate passes an image it should have stopped.
- Describe what "only as fresh as the last upload" means for the air-gapped lane.

## Diagram

{% include excalidraw.html file="java-pipeline-flow" alt="Pipeline flow from create-buildrun and await-buildrun through syft-sbom and scan-gate to emit-image, after which Tekton Chains signs the image" caption="Figure 9.1: The scan-gate task sits between the SBOM and the emit step. Nothing after it runs if it fails." %}

## Why this matters

A signature says who built an image. It says nothing about whether the image is safe to run. The gate is the step that turns "a scanner has an opinion" into "the pipeline stops". The task that does it matters less than its dependency on configuration that lives outside the pipeline. A gate that looks green while enforcing nothing is worse than no gate, so that dependency gets its own section.

The task is `tekton/tasks/scan-gate.yaml` in the [clavis-java repository](https://github.com/patterncatalyst/clavis-java). The air-gapped variant is `tekton/task-scan-gate.yaml` in [clavis-python](https://github.com/patterncatalyst/clavis-python).

## How the Task works

### Parameters

```yaml
params:
  - name: image-url
  - name: image-digest
  - name: central-endpoint        # StackRox Central host:port
  - name: central-token-secret    # default: stackrox-roxctl-token, key "token"
  - name: central-ca-configmap    # default: stackrox-central-ca, key "ca.pem"
  - name: roxctl-image            # Red Hat roxctl 5.0.2, pinned by digest
```

The image is again `repo@digest`, built from the await task's `BUILT_REPO` and `BUILT_SHA` results. Central evaluates that exact image, and the later signature covers the same digest.

The API token comes from a Secret named `stackrox-roxctl-token` by default (key `token`), referenced by name and injected as `ROX_API_TOKEN`, the variable `roxctl` reads. The Task never sees the token value in its parameters, so it does not appear in the PipelineRun spec or in the task's logged command line. The token carries StackRox's built-in Continuous Integration role, which can run image checks and little else, and it expires after 90 days. Each lane gets its own token, one for `clavis` and one for `clavis-highside`, so revoking one lane's token leaves the other running.

roxctl verifies Central's TLS certificate against the CA in ConfigMap `stackrox-central-ca`, mounted into the step and named by `ROX_CA_CERT_FILE`. Central's certificate is issued by its own CA for `central.stackrox.svc`, the service name the pipeline uses, so verification needs no exception. There is no option to skip it.

`roxctl-image` is Red Hat's roxctl 5.0.2 on UBI 9, pinned by digest, matching the Central version the survey pins. The step also compares `roxctl version` with 5.0.2 and fails before the check when they differ. A client that is newer or older than its Central is a common source of confusing failures, so the match is deliberate.

### The step

```yaml
script: |
  #!/bin/bash
  set -euo pipefail
  args=(image check --endpoint "$CENTRAL" --image "$IMAGE" --namespace "$NAMESPACE" --output table --send-notifications=false)
  echo "roxctl ${args[*]}"
  roxctl "${args[@]}"
```

Parameters reach the script through environment variables (`CENTRAL`, `IMAGE`, `NAMESPACE`, and `ROX_API_TOKEN` from the Secret) instead of being substituted into the script text. A parameter value containing a quote or a semicolon is then just data, not shell syntax. The command is built as a bash array for the same reason: each element stays one argument.

`set -euo pipefail` is what makes the gate a gate. `roxctl image check` exits non-zero when a violated policy is enforced at the build stage. Under `set -e` that exit code ends the script, the step fails, the Task fails, and Tekton skips every task that runs after it. There is no explicit `if` or `exit 1`, because the tool's own exit status is the decision.

`--namespace` matters because Central cannot read the OpenShift internal registry. Scans of that registry are delegated to the cluster's Sensor, which pulls the image with the pull secrets of the namespace named here. `NAMESPACE` comes from `$(context.taskRun.namespace)`, so the task always names its own namespace. That is not a boundary: anyone holding the API token can name any namespace, so the token's role and expiry are what limit it.

`--output table` prints a readable violation list into the task log, which is where a developer looks first. `--send-notifications=false` stops a pipeline check from paging anyone through Central's notifiers.

### No policy flag

`roxctl image check` has no option to select policies. It evaluates every policy that applies to the build stage and fails if one of them has enforcement set to "fail the build". The pipeline therefore cannot say "block on fixable CVEs". It can only ask Central for its verdict.

The policy that matters here, fixable CVEs at or above a chosen severity, is configured in Central. clavis keeps that configuration as policy-as-code in the GitOps repository so it is reviewed and versioned like anything else. "Fail on fixable" is attractive because it is actionable: the finding has a patch available, so blocking is a request the team can satisfy. Blocking on unfixable CVEs would stall every build on problems nobody can resolve yet.

## The gate depends on Central enforcement

<div class="callout">
  <p class="callout__title">The gate fails open</p>
  <p><code>roxctl image check</code> exits 0 when no enforced build-stage policy exists. If Central is reachable but unconfigured, this task passes every image, including ones with known fixable critical CVEs. Nothing in the pipeline will tell you.</p>
</div>

The failure mode is quiet, and an empty Central is the plainest case of it: a fresh install has no enforced build-stage policy, so it passes every image it is asked about. The token is valid, the endpoint answers, the table prints, and the exit code is zero, because from Central's point of view nothing was violated: no policy was asking for enforcement. A fresh Central install, a policy edited from "fail the build" to "inform", or a policy that was disabled during an incident all produce the same green result.

The consequence is a dependency that is hard to spot. The enforced fixable-CVE policy in Central is a hard prerequisite of the signing chapter that follows, because a signature after a gate that enforced nothing is a signature on an unchecked image. Treat the policy as part of the pipeline's contract even though it is configured elsewhere.

clavis checks it outside the pipeline. `stackrox/verify-stackrox.sh` in clavis-gitops asserts that the fixable-CVE policy is accepted by Central and set to fail the build, then runs the same roxctl, token and CA against an old UBI image with known fixable CVEs and expects the check to fail. That negative test is the only proof the gate can stop anything; run it after any change to Central.

## The air-gapped variant

The Python lane's task is the same check with one difference that changes what the result means. There is no live feed. Central's scanner matches images against a vulnerability database that was uploaded to it offline, from a bundle carried across the gap.

```yaml
description: >-
  ... Central's Scanner V4 matches against the vulnerability DB that was
  uploaded OFFLINE (no live feed); the gate result is only as fresh as that upload.
```

A pass in the air gap means "no fixable CVE known as of the last database upload". A CVE published yesterday is invisible until the next bundle arrives. That is a property of the environment and not a bug in the task, but it should shape operations: record the database date, upload on a cadence, and treat a stale database as a finding in its own right.

That variant passes `--namespace=$(context.taskRun.namespace)` directly as an argument and takes the roxctl image by digest, noting it should be mirrored internally. In the gap, the image reference must point at a registry the cluster can reach.

## What is provable where

| Claim | Status |
|---|---|
| The Task YAML parses and the command line is built correctly | Provable locally |
| A violated enforced policy fails the task and skips emit-image | Needs a cluster running Central |
| The gate stops an image with a fixable CVE | Needs a cluster, with the enforced policy applied |
| Offline database upload and matching in the gap | Needs a cluster, with an uploaded bundle |

## What you learned

- The gate is one `roxctl image check` whose exit code, under `set -e`, decides the pipeline.
- Policy selection is not in the pipeline. Enforcement is configured in Central, and the gate fails open if it is not.
- In the air gap the verdict is only as current as the last offline database upload.

The next chapter explains why the emit task comes after this gate, and how that ordering decides what gets signed.

## For deeper coverage

- The StackRox and Red Hat Advanced Cluster Security documentation for `roxctl image check`, build-stage policies, and offline vulnerability updates.
- NIST SP 800-190, Application Container Security Guide, on image vulnerability management.

---

*Verification status: <span class="status status--verified">Java lane verified on OpenShift Local 4.22.14</span> with Red Hat Advanced Cluster Security 5.0.2. The gate passes a patched image and fails one with a fixable Important CVE, and a failed gate leaves nothing signed: `emit-image` is skipped, Chains produces no signature, and a Deployment of that digest is denied with "clavis: image not signed by the Chains key". The Python variant has not run on a cluster yet.*
