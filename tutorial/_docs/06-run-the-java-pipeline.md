---
title: "Run the Java pipeline"
description: "Apply the Shipwright build and the Tekton pipeline for the Java service, run it on a pinned commit, and follow one digest from the BuildRun through the SBOM, the scan gate and the results Chains signs."
duration: 30 minutes
order: 6
part: "The connected Java lane"
label: "Module"
kind: module
permalink: /docs/run-the-java-pipeline/
---

## Why this matters

A `podman build` on a laptop leaves no record of which commit produced the image, and nothing stops a vulnerable image from moving on. In this module the build becomes cluster resources with a pipeline around it. From the moment the registry assigns a digest, every task addresses the image by that digest, and the results Tekton Chains signs appear only after the scan gate has passed.

{% include excalidraw.html file="java-pipeline-flow" alt="The Java pipeline as a left-to-right flow: create-buildrun, then await-buildrun which produces BUILT_REPO and BUILT_SHA, then syft-sbom, then scan-gate using roxctl, then emit-image which produces IMAGE_URL and IMAGE_DIGEST, which Tekton Chains signs." caption="Figure 6.1: The Java pipeline; only emit-image produces the results Chains signs" %}

## Learning objectives

- Apply the Shipwright build and the Tekton pipeline, with the tool image digests your cluster recorded.
- Run the pipeline on a commit SHA and follow its five tasks in the log.
- Read the digest the BuildRun recorded and trace it to the pipeline's results.
- Watch the build task refuse a revision that could inject YAML.

## Before you start

Finish [Bootstrap the platform]({{ '/docs/bootstrap-the-platform/' | relative_url }}); its checkpoint must pass. You need `tkn` from [Start here]({{ '/docs/start-here/' | relative_url }}). Run the steps from the Java repo:

```bash
cd "$CLAVIS_HOME/clavis-java"
eval "$(crc oc-env)"
```

## Step 1: Apply the build and the pipeline

```bash
oc apply -k shipwright/
../clavis-gitops/tools/with-tool-images.sh tekton/ | oc apply -f -
```

Expected output:

```text
build.shipwright.io/clavis-java created
clusterbuildstrategy.shipwright.io/clavis-buildah unchanged
role.rbac.authorization.k8s.io/clavis-buildrun-driver created
rolebinding.rbac.authorization.k8s.io/clavis-buildrun-driver created
pipeline.tekton.dev/clavis-java-build created
task.tekton.dev/clavis-await-buildrun created
task.tekton.dev/clavis-create-buildrun created
task.tekton.dev/clavis-emit-image created
task.tekton.dev/clavis-scan-gate created
task.tekton.dev/clavis-syft-sbom created
```

The strategy is unchanged because module 3 applied it. Shipwright splits a build three ways: the `ClusterBuildStrategy` says how to build (here, buildah), the `Build` says what to build, and each `BuildRun` is one execution. The `Build` here is the default for running a build by hand; the pipeline gives each BuildRun its own inline spec instead (step 3). The Pipeline, Tasks and Build can be written only by `clavis-release-admins`, so if the apply is refused with `only clavis-release-admins or Argo CD may create ...`, your session does not carry the group from module 3 step 4 yet. The SBOM task runs the Syft and ORAS images your cluster built in module 3, so the helper adds their recorded digests; the manifests in git name them without one.

## Step 2: Read the build step's privileges

```bash
grep -A9 'securityContext:' shipwright/clusterbuildstrategy-buildah.yaml | head -10
```

Expected output:

```text
      securityContext:
        privileged: false
        runAsUser: 0
        capabilities:
          add: ["SETFCAP"]
      env:
        - name: STORAGE_DRIVER
          value: $(params.storage-driver)
        - name: BUILDAH_ISOLATION
          value: chroot
```

The build step is not privileged. It runs as UID 0 inside its container with one added capability, `SETFCAP`, which buildah needs to set file capabilities while it unpacks layers. Chroot isolation and the `vfs` storage driver (the strategy's default) need no user namespaces or kernel privileges, at the cost of slower builds. OpenShift Pipelines binds the `pipeline` ServiceAccount in each namespace to `pipelines-scc`, which admits at least this, and the build pod runs under it.

## Step 3: Run the pipeline on a commit

The build clones `github.com/patterncatalyst/clavis-java` at the commit you pass, so run this from an unmodified clone whose HEAD exists on GitHub; a local or forked commit fails the clone.

```bash
tkn pipeline start clavis-java-build -n clavis --use-param-defaults \
  --param git-revision="$(git rev-parse HEAD)" \
  --param central-endpoint=central.stackrox.svc:443 \
  --workspace name=sbom,volumeClaimTemplateFile=tekton/sbom-pvc.yaml \
  --workspace name=dockerconfig,secret=clavis-registry-auth \
  --showlog
```

Expected output (abridged; names and digests differ):

```text
PipelineRun started: clavis-java-build-run-tl7xj
Waiting for logs to be available...
[create-buildrun : create] created BuildRun clavis-java-87xrr

[await-buildrun : await] BuildRun clavis-java-87xrr: running (reason=Running)
...
[await-buildrun : await] built image-registry.openshift-image-registry.svc:5000/clavis/clavis-java@sha256:f4443d5aa5651c622a33de54c87d9ced331737716998a23f05bc60d3f0b6a630

[syft-sbom : attach] Pushed [registry] image-registry.openshift-image-registry.svc:5000/clavis/clavis-java:sha256-f4443d5aa5651c622a33de54c87d9ced331737716998a23f05bc60d3f0b6a630.sbom
[syft-sbom : attach] ArtifactType: application/spdx+json

[scan-gate : image-check] Policy check results for image: image-registry.openshift-image-registry.svc:5000/clavis/clavis-java@sha256:f4443d5a...
[scan-gate : image-check] (TOTAL: 1, LOW: 1, MEDIUM: 0, HIGH: 0, CRITICAL: 0)
...
[scan-gate : image-check] WARN:	A total of 1 policies have been violated

[emit-image : emit] emitted image-registry.openshift-image-registry.svc:5000/clavis/clavis-java@sha256:f4443d5aa5651c622a33de54c87d9ced331737716998a23f05bc60d3f0b6a630
```

The run takes about two minutes once the build images are cached; the first run also pulls them. `git-revision` is a commit SHA, never a branch name, so the run says exactly which source it built. The `sbom` workspace gets a fresh volume per run from `sbom-pvc.yaml`, and `dockerconfig` mounts the registry credential module 3 created. Admission requires `central-endpoint` to be the in-cluster Central service, so a run cannot point its gate at a Central of its own.

The five tasks run in a line:

- **create-buildrun** creates a BuildRun whose inline spec pins this one commit, so concurrent runs never edit a shared `Build`.
- **await-buildrun** polls the BuildRun, fails on any status it does not recognise, and returns the repository and digest.
- **syft-sbom** writes an SPDX SBOM of that digest and stores it in the registry beside the image; [SBOM with Syft]({{ '/docs/generate-the-sbom/' | relative_url }}) fetches it.
- **scan-gate** runs `roxctl image check` on the digest. The one LOW violation is RHACS's "Red Hat Package Manager in Image" policy, which does not break builds; [The scan gate]({{ '/docs/scan-gate/' | relative_url }}) covers what does. A later build can fail the gate where this one passed: each build applies the errata of the day, and each new vulnerability bundle can add findings.
- **emit-image** checks that the digest is well formed and writes it as `IMAGE_URL` and `IMAGE_DIGEST`. It does not scan again; it carries the gate's verdict only because it runs after `scan-gate`.

`tkn pipeline start --showlog` exits 0 even when the run fails, so read the outcome from the run itself, as the next step does.

## Step 4: Follow the digest

```bash
pr=$(oc get pipelinerun -n clavis --sort-by=.metadata.creationTimestamp -o name | tail -1)
tkn pipelinerun describe "${pr#*/}" -n clavis | sed -n '/^Status/,/^Timeouts/p;/^Results/,/^Workspaces/p'
oc get buildrun -n clavis --sort-by=.metadata.creationTimestamp -o jsonpath='{.items[-1:].status.output.digest}{"\n"}'
oc get taskrun "${pr#*/}-await-buildrun" -n clavis \
  -o jsonpath='{range .status.results[*]}{.name}={.value}{"\n"}{end}'
```

Expected output:

```text
Status

STARTED         DURATION   STATUS
2 minutes ago   1m47s      Succeeded

Timeouts
Results

 NAME           VALUE
 IMAGE_URL      image-registry.openshift-image-registry.svc:5000/clavis/clavis-java
 IMAGE_DIGEST   sha256:f4443d5aa5651c622a33de54c87d9ced331737716998a23f05bc60d3f0b6a630

Workspaces
sha256:f4443d5aa5651c622a33de54c87d9ced331737716998a23f05bc60d3f0b6a630
BUILT_REPO=image-registry.openshift-image-registry.svc:5000/clavis/clavis-java
BUILT_SHA=sha256:f4443d5aa5651c622a33de54c87d9ced331737716998a23f05bc60d3f0b6a630
```

One digest appears four times. The buildah step wrote it into the BuildRun's `status.output.digest` when it pushed, `await-buildrun` read it from there as `BUILT_SHA`, every later task received it as a parameter, and `emit-image` published it as the pipeline's `IMAGE_DIGEST`. No task after the push ever handles a tag.

The two pairs of names differ because Tekton Chains signs any image named by a result whose name ends in `IMAGE_URL` and `IMAGE_DIGEST`. If `await-buildrun` used those names, Chains would sign the image as soon as it was built, before the gate. `BUILT_REPO` and `BUILT_SHA` stay out of its reach, and `emit-image` runs only after `scan-gate` succeeds. [Sign with Tekton Chains]({{ '/docs/sign-with-chains/' | relative_url }}) verifies the signature.

## Try it: pass a revision that could inject YAML

`create-buildrun` writes the revision into a YAML document it pipes to `oc create`. Pass one with a quote and a shell command in it:

```bash
tkn pipeline start clavis-java-build -n clavis --use-param-defaults \
  --param git-revision='main"; touch /tmp/x' \
  --param central-endpoint=central.stackrox.svc:443 \
  --workspace name=sbom,volumeClaimTemplateFile=tekton/sbom-pvc.yaml \
  --workspace name=dockerconfig,secret=clavis-registry-auth \
  --showlog
pr=$(oc get pipelinerun -n clavis --sort-by=.metadata.creationTimestamp -o name | tail -1)
oc get "$pr" -n clavis -o jsonpath='{.status.conditions[0].reason}  skipped: {.status.skippedTasks[*].name}{"\n"}'
```

Expected output:

```text
PipelineRun started: clavis-java-build-run-rvjkv
Waiting for logs to be available...
[create-buildrun : create] invalid revision

failed to get logs for task create-buildrun : container step-create has failed  : [...]
Failed  skipped: await-buildrun syft-sbom scan-gate emit-image
```

The task receives each parameter as an environment variable and checks it against an allow-list before use; the revision may hold only letters, digits, `.`, `_`, `/` and `-`. Without that check the quote would close the YAML string and the rest of the value would land in the BuildRun. The four later tasks never run, so nothing is built, scanned or signed.

## Checkpoint

```bash
oc get pipelinerun -n clavis \
  -o 'custom-columns=NAME:.metadata.name,REASON:.status.conditions[0].reason,SIGNED:.metadata.annotations.chains\.tekton\.dev/signed'
```

Expected output (your names differ, and each earlier run adds a line):

```text
NAME                          REASON      SIGNED
clavis-java-build-run-rvjkv   Failed      true
clavis-java-build-run-tl7xj   Succeeded   true
```

The good run succeeded. Chains sets the annotation shortly after a run finishes, so if SIGNED is empty, wait a few seconds and run the command again. `signed=true` means Chains has processed a run, and it appears on the failed run too; only the good run produced `IMAGE_URL` and `IMAGE_DIGEST`, so only its image has a signature and provenance in the registry. Next, [SBOM with Syft]({{ '/docs/generate-the-sbom/' | relative_url }}) fetches the SBOM stored beside that digest.

## For deeper coverage

- The Shipwright documentation (shipwright.io), the `Build`, `BuildRun` and `ClusterBuildStrategy` references.
- Red Hat, *Red Hat OpenShift Pipelines*, on Tekton task results, workspaces and `pipelines-scc`.
- The Tekton Chains documentation (tekton.dev/docs/chains), on type hinting with `IMAGE_URL` and `IMAGE_DIGEST` results.
- The buildah documentation, on chroot isolation and the `vfs` storage driver.
