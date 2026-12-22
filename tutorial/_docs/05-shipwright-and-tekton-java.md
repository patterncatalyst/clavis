---
title: "Shipwright and Tekton for the Java build"
order: 5
part: "The connected Java lane"
description: "Walk the Shipwright ClusterBuildStrategy, Build, and BuildRun, then the Tekton pipeline that drives them: create-buildrun, await-buildrun, syft-sbom, scan-gate, and emit-image."
duration: 45 minutes
---

## Learning objectives

By the end of this chapter you can:

- Explain the division of labor between a Shipwright `ClusterBuildStrategy`, `Build`, and `BuildRun`.
- Read the `clavis-buildah` strategy and say what each step and security setting is for.
- Trace one commit SHA through the five tasks of the `clavis-java-build` pipeline and name the result each task hands on.
- Explain why `await-buildrun` fails on status shapes it does not recognize.
- Say which parts of the pipeline have run on a cluster and which have only been checked statically.

## Diagram

{% include excalidraw.html file="java-pipeline-flow" alt="The Java pipeline as a left-to-right flow: create-buildrun, then await-buildrun which produces BUILT_REPO and BUILT_SHA, then syft-sbom, then scan-gate using roxctl, then emit-image which produces IMAGE_URL and IMAGE_DIGEST, which Tekton Chains signs." caption="Figure 5.1: The Java pipeline. Only emit-image produces results Chains will sign." %}

## Why this matters

The previous chapter produced a `Containerfile`. A laptop `podman build` is not a supply chain, though: nobody can say which commit produced the image, and nothing stops a vulnerable image from moving on. This chapter turns the build into cluster resources with a pipeline around it. The new idea is that the pipeline addresses the image by digest from the moment the registry assigns one, and exposes signable results only after the scan gate passes.

The manifests are in [clavis-java](https://github.com/patterncatalyst/clavis-java): `shipwright/clusterbuildstrategy-buildah.yaml`, `shipwright/build.yaml`, `shipwright/buildrun.yaml`, `tekton/pipeline.yaml`, `tekton/tasks/*.yaml`, `tekton/rbac.yaml`, and `tekton/README.md`. Raw URLs follow `https://raw.githubusercontent.com/patterncatalyst/clavis-java/main/<path>`.

## Three Shipwright resources, three jobs

Shipwright separates how to build from what to build from one execution of a build:

| Resource | Scope | Holds |
|---|---|---|
| `ClusterBuildStrategy` | cluster | the build steps (here: buildah) and their parameters |
| `Build` | namespace | source repo, strategy reference, parameter values, output image |
| `BuildRun` | namespace | one execution of a `Build` |

### The strategy: `clavis-buildah`

The strategy declares three parameters (`dockerfile`, `storage-driver`, `tls-verify`) with defaults, and one step, `build-and-push`. The step image is Red Hat's `ubi9/buildah`, pinned by digest. The comment in the file explains the choice: it is the UBI-based buildah image that pulls from `registry.access.redhat.com` without a subscription login. The strategy's own tool image is different from the application's base images, which the `Containerfile` pins separately.

The security context is the part to read carefully:

```yaml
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

The step is not privileged. It runs as UID 0 inside the container with a single added capability, `SETFCAP`, which lets buildah set file capabilities when it unpacks layers. `BUILDAH_ISOLATION=chroot` avoids needing user namespaces for nested containers, and `STORAGE_DRIVER=vfs` needs no kernel privileges at all. The cost is speed: vfs copies instead of using overlay. The trade is slower builds for a smaller privilege request. The README records the consequence: the `pipeline` service account still has to be bound to an SCC that allows UID 0 with `SETFCAP`, and that is a cluster step.

The script then does three things in order:

1. Copies the service CA into `/tmp/registry-certs` if present, so the push to the in-cluster registry verifies TLS instead of disabling it.
2. Runs `buildah build --file <context>/<dockerfile> --tag $(params.shp-output-image)`. The `shp-` parameters are injected by Shipwright, and `shp-source-root` places the step in the cloned source.
3. Runs `buildah push --digestfile /tmp/image-digest`, then writes the digest and image size into `$(results.shp-image-digest.path)` and `$(results.shp-image-size.path)`.

That last step is the contract with Shipwright. Shipwright reads those result files into `BuildRun.status.output.digest`. Everything downstream depends on that field, because it is the only place the pushed digest is recorded.

### The Build and the BuildRun

`shipwright/build.yaml` names the Git source, the strategy, the `dockerfile` parameter, and an output image tag. Its header comment states the key constraint: the output reference is a tag because the registry assigns the digest on push. The digest is read back from the `BuildRun` status and the rest of the chain addresses the image by it. The `retention` block keeps five succeeded and three failed runs.

`shipwright/buildrun.yaml` looks redundant at first, since it repeats the source, strategy and parameters under `spec.build.spec`. The reason is in its header: in Shipwright v1beta1 a `BuildRun` cannot override a `Build`'s Git revision. A pipeline that built many commits by patching the shared `Build` would race with itself. An inline build spec per `BuildRun` pins one commit into that run, so concurrent runs are independent and nothing mutates shared state. The `Build` stays as the documented default and for manual use.

## The Tekton pipeline

`tekton/pipeline.yaml` defines `clavis-java-build`. Parameters are `git-revision`, `image-repository` (defaulting to the internal registry path), `central-endpoint`, and `build-name`. Two workspaces carry data between steps: `sbom` for the SBOM file and an optional `dockerconfig` for registry credentials. The five tasks run in a strict line using `runAfter`. Two kinds of wiring carry the design: `runAfter` sets order, and result references pass data.

```yaml
- name: scan-gate
  runAfter: [syft-sbom]
  params:
    - name: image-url
      value: $(tasks.await-buildrun.results.BUILT_REPO)
    - name: image-digest
      value: $(tasks.await-buildrun.results.BUILT_SHA)
```

`scan-gate` reads its inputs from `await-buildrun`, not from `syft-sbom`. Tekton would infer an ordering dependency only on `await-buildrun`, so the explicit `runAfter` is what places the SBOM step before the gate. Remove it and the gate could run in parallel with the SBOM task. Every task after `await-buildrun` receives the same repository and digest pair, so no task can be handed a mutable tag.

### create-buildrun

`clavis-create-buildrun` takes the build name, Git URL, revision, output image, and service account, and creates a `BuildRun` with `oc create`. The care is in how parameters reach the script. They arrive as environment variables, not as `$(params.x)` text pasted into the script body, and each is validated against a regular expression before use:

```bash
[[ "$GIT_REVISION" =~ ^[A-Za-z0-9._/-]{1,255}$ ]] || { echo "invalid revision" >&2; exit 1; }
[[ "$OUTPUT_IMAGE" =~ ^[a-z0-9./:_-]{1,255}$ ]] || { echo "invalid output image" >&2; exit 1; }
```

The task builds YAML from a heredoc, so a revision string containing a newline or a quote could inject YAML or shell. The allow-list closes that route. The script then creates the run from a heredoc and captures the generated name:

```bash
name="$(cat <<YAML | oc create -f - -o jsonpath='{.metadata.name}'
apiVersion: shipwright.io/v1beta1
kind: BuildRun
metadata:
  generateName: ${BUILD_NAME}-
spec:
  build:
    spec:
      source:
        type: Git
        git:
          url: "${GIT_URL}"
          revision: "${GIT_REVISION}"
...
YAML
)"
```

`generateName` gives each run a unique name, so repeated pipeline runs never collide. The values are double-quoted in the YAML, which is safe only because the regexes above exclude quotes and newlines. The task writes the generated name to the `BUILDRUN_NAME` result, which is how the next task finds the run.

### await-buildrun

`clavis-await-buildrun` is the longest task, and the most defensive. It polls the `Succeeded` condition every ten seconds and handles each value explicitly:

| `status` | Action |
|---|---|
| `True` | break and read outputs |
| `False` | print the reason and message, exit 1 |
| `Unknown` | print progress, keep polling |
| empty | wait up to a grace period (90 s), then fail as status-shape skew |
| anything else | fail as unrecognized |

The loop itself is a `case` on the condition status:

```bash
case "$status" in
  True)    break ;;
  False)   echo "BuildRun ${BUILDRUN} FAILED: reason=${reason}" >&2; exit 1 ;;
  Unknown) echo "BuildRun ${BUILDRUN}: running (reason=${reason})" ;;
  "")      if (( SECONDS - start > GRACE )); then exit 1; fi ;;
  *)       echo "unrecognised Succeeded status '${status}'; failing" >&2; exit 1 ;;
esac
```

The excerpt abbreviates the messages; the real script prints more context before each `exit 1`. The empty and unrecognized branches are the interesting ones. If Shipwright changes its status schema, a naive loop would either spin forever or treat "no condition" as success. This task refuses to guess. A separate overall timeout (1500 s default) bounds the wait.

After `True`, it reads `.status.output.digest` and `.status.buildSpec.output.image`. The comment explains why the second path: because the `BuildRun` carries an inline spec, the resolved output image lives under `status.buildSpec`, and reading `spec.output.image` returned an empty repository. The digest must match `^sha256:[0-9a-f]{64}$` or the task fails. The repository is derived by stripping any `@digest` and any trailing `:tag` after the last slash.

The results are named `BUILT_REPO` and `BUILT_SHA`, not `IMAGE_URL` or `IMAGE_DIGEST`, and not `BUILT_IMAGE_URL`. Tekton Chains finds signable images by matching result-name suffixes (`strings.HasSuffix` against `IMAGE_URL` and `IMAGE_DIGEST`, per the task's own comment), so any name ending in `IMAGE_URL` would be signed before the gate. That is why `BUILT_IMAGE_URL` would still fail the purpose: it ends in the matched suffix. The task's comment records this reasoning next to the result declarations, which is where the next maintainer will look before renaming them. [Signing design]({{ '/docs/10-signing-design/' | relative_url }}) covers this in full.

### syft-sbom

`clavis-syft-sbom` runs two steps over a shared `sbom` workspace. `syft` scans `registry:<repo>@<digest>` and writes `sbom.spdx.json` as SPDX JSON. `attach` uses `oras push` with `--artifact-type application/spdx+json` to store the file in the image's repository under the tag `sha256-<hex>.sbom`, derived from the digest (the OpenShift registry rejects the tag index `oras attach` would fall back to). Both images are pinned by digest, and the `DOCKER_CONFIG` variable points at the projected credentials workspace. Scanning by digest means the SBOM describes exactly the image that was built, not whatever the tag points at later.

### scan-gate

`clavis-scan-gate` runs `roxctl image check` against `<repo>@<digest>` with an API token from a Secret (`stackrox-roxctl-token`, key `token`), loaded through `valueFrom.secretKeyRef` so it never appears in the manifest. roxctl verifies Central's certificate against ConfigMap `stackrox-central-ca`, and `--namespace` names the namespace whose pull secrets StackRox uses to read the image. The script builds an argument array and runs it under `set -e`:

```bash
args=(image check --endpoint "$CENTRAL" --image "$IMAGE" --namespace "$NAMESPACE" --output table --send-notifications=false)
roxctl "${args[@]}"
```

`IMAGE` is `<repo>@<digest>`, so the scan covers exactly the pushed bytes. A non-zero exit fails the task and the pipeline.

There is no flag to name policies. `roxctl image check` evaluates everything Central has and fails only if a policy with build-stage enforcement is violated. If Central has no such policy, the command exits 0 and the gate passes. [The scan gate]({{ '/docs/09-the-scan-gate/' | relative_url }}) returns to this dependency.

### emit-image

`clavis-emit-image` takes `image-url` and `image-digest`, re-validates the digest pattern, and writes them to results named `IMAGE_URL` and `IMAGE_DIGEST`. Its body is three lines:

```bash
[[ "$DIGEST" =~ ^sha256:[0-9a-f]{64}$ ]] || { echo "bad digest: $DIGEST" >&2; exit 1; }
printf '%s' "$URL" > "$(results.IMAGE_URL.path)"
printf '%s' "$DIGEST" > "$(results.IMAGE_DIGEST.path)"
```

The task is nearly empty by design. Chains signs the images named in `IMAGE_URL` and `IMAGE_DIGEST` results, and it does not know about the gate. The only way to make "signed" imply "scanned" is to make the first appearance of those result names depend on the gate, which `runAfter: [scan-gate]` does. If `await-buildrun` emitted `IMAGE_*` directly, an image that failed the gate would already carry a signature and an attestation. The pipeline-level `IMAGE_URL` and `IMAGE_DIGEST` results point at this task's results, so a pipeline that fails earlier never produces them.

One fragile point remains. `emit-image` does not check that the gate passed; it trusts the pipeline graph. Anyone who edits `runAfter` so that `emit-image` no longer follows `scan-gate` removes the guarantee without any task failing.

### RBAC

`tekton/rbac.yaml` binds the `pipeline` service account to a `Role` that can `create`, `get`, `list`, and `watch` `buildruns`, and `get` and `list` `builds`. It grants nothing else and nothing cluster-wide.

## Build, run, observe

```bash
oc apply -k shipwright/
oc apply -k tekton/
```

Then create a `PipelineRun` that sets `git-revision` to a commit SHA and `central-endpoint` to `central.stackrox.svc:443`, and binds a `volumeClaimTemplate` for `sbom` and the `clavis-registry-auth` Secret for `dockerconfig`. The README has the exact workspace block. Watch with `tkn pipelinerun logs -f`. A healthy run ends with `built <repo>@sha256:...` from await, a `sha256-<hex>.sbom` tag beside the image, a clean gate table, and `emitted <repo>@<digest>`.

## What you learned

- Shipwright splits strategy, build, and run; the inline-spec `BuildRun` pins one commit without mutating shared state.
- The pipeline carries a digest from the `BuildRun` status through SBOM, scan, and emit.
- `await-buildrun` fails closed on any status it does not understand, and names its results so Chains cannot sign early.
- The scan gate is only as strong as the enforcement configured in Central.

The next chapter turns to the Python lane, where the build must work with no network at all.

## For deeper coverage

- Shipwright documentation: the `Build`, `BuildRun`, and `BuildStrategy` references at shipwright.io.
- Red Hat OpenShift Pipelines documentation on Tekton `Task` results and workspaces.
- Tekton Chains documentation on type hinting and `IMAGE_URL` / `IMAGE_DIGEST` results.
- The Syft, ORAS, and StackRox `roxctl image check` documentation.

---

*Verification status: <span class="status status--verified">Java lane verified on OpenShift Local 4.22.14</span>. `clavis-java-build` ran green end to end: the BuildRun, the Syft SBOM pushed to the tag `sha256-<hex>.sbom`, the scan gate (`roxctl image check` against `central.stackrox.svc:443`, TLS verified against the ConfigMap `stackrox-central-ca`), `emit-image`, and the Tekton Chains signature and provenance. A run whose image had a fixable Important CVE failed at the scan gate, skipped `emit-image` and produced no signature. The Python lane has not run on a cluster yet.*
