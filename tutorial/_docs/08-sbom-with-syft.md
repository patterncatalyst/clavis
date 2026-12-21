---
title: "SBOM with Syft"
order: 8
part: Supply-chain integrity
description: "Generate an SPDX JSON software bill of materials for an image addressed by digest, and attach it to that image in the registry as an OCI referrer."
duration: 30 minutes
---

## Learning objectives

By the end of this chapter you can:

- Explain why the SBOM task scans `repo@digest` from the registry instead of a local build directory.
- Read the `clavis-syft-sbom` Task and say what each of its two steps does and why they are separate.
- Describe an OCI referrer and why `oras attach` keeps the SBOM bound to one exact image.
- Identify which parts of the SBOM step are provable locally and which need a cluster registry.

## Diagram

{% include excalidraw.html file="java-pipeline-flow" alt="Pipeline flow from create-buildrun and await-buildrun through syft-sbom and scan-gate to emit-image, after which Tekton Chains signs the image" caption="Figure 8.1: The Java pipeline. The syft-sbom task runs straight after the build is awaited." %}

## Why this matters

The build chapters produced an image. A scanner can tell you what is vulnerable in it today, but only an inventory tells you what is in it at all, and it lets you answer the next CVE question without rebuilding anything. This chapter adds that inventory as a pipeline task and stores it where the image lives, so the two cannot drift apart.

The task is `tekton/tasks/syft-sbom.yaml` in the [clavis-java repository](https://github.com/patterncatalyst/clavis-java). The later chapters on the [scan gate]({{ '/docs/09-the-scan-gate/' | relative_url }}) and [signing design]({{ '/docs/10-signing-design/' | relative_url }}) depend on the digest-addressed handoff that this task also uses.

## What the task consumes

The pipeline calls `clavis-syft-sbom` right after `await-buildrun`, passing two of that task's results:

```yaml
- name: syft-sbom
  runAfter: [await-buildrun]
  taskRef:
    name: clavis-syft-sbom
  params:
    - name: image-url
      value: $(tasks.await-buildrun.results.BUILT_REPO)
    - name: image-digest
      value: $(tasks.await-buildrun.results.BUILT_SHA)
```

Two parameters name the image: a repository with no tag and no digest, and a `sha256:` digest. They stay separate because the next step needs to join them as `repo@digest`. A tag is mutable. If the SBOM were generated for `repo:abc123` and someone retagged that name between steps, the inventory would describe a different image than the one that gets gated and signed. Digest addressing removes that gap: the SBOM, the scan, and the signature all point at the same bytes.

The three remaining parameters are defaults you rarely change. `syft-image` and `oras-image` are pinned by tag and by digest, so a moved tag upstream cannot change what runs in your pipeline. `plain-http` is the string `"false"` unless you are pointing at a non-TLS development registry. Tekton parameters are strings, which is why the boolean is quoted.

## How the Task works

### Two workspaces

```yaml
workspaces:
  - name: sbom
    description: Receives sbom.spdx.json.
  - name: dockerconfig
    description: Secret with registry credentials, projected so it contains config.json
    readOnly: true
    optional: true
```

The `sbom` workspace is scratch space shared by the two steps. Steps in a Task run as containers in one pod, but they do not share a filesystem unless you give them a workspace, so the file Syft writes is only visible to `oras` because both mount `sbom`.

The `dockerconfig` workspace carries registry credentials. It is `readOnly` because nothing here writes to it, and `optional` because a public registry needs none. The run-time wiring projects a `.dockerconfigjson` Secret so that it appears as `config.json`, which is the file name the registry client libraries look for.

### Step one: generate

```yaml
- name: syft
  image: $(params.syft-image)
  env:
    - name: DOCKER_CONFIG
      value: $(workspaces.dockerconfig.path)
  command: ["/syft"]
  args:
    - "registry:$(params.image-url)@$(params.image-digest)"
    - "--output"
    - "spdx-json=$(workspaces.sbom.path)/sbom.spdx.json"
```

The `registry:` prefix tells Syft to pull the image's manifest and layers from the registry and catalog them there. It does not need a container runtime socket or a local copy, which matters because a pipeline pod has neither. `DOCKER_CONFIG` points at the directory holding `config.json`, which is how Syft authenticates to a private registry.

The output format is `spdx-json`. SPDX is an ISO-standard inventory format and JSON is the form most downstream tooling reads. The `format=path` syntax writes the document straight into the shared workspace, so the next step can pick it up by name.

Syft reads package databases and language manifests inside the image layers. For this image that means the UBI RPM database plus the Maven artifacts in the Quarkus fast-jar layout. It reports what it can identify. An SBOM generated this way is an observation of the image rather than a build-time declaration, so a dependency copied in as an unlabeled blob can be missed.

### Step two: attach

```yaml
- name: attach
  image: $(params.oras-image)
  env:
    - name: DOCKER_CONFIG
      value: $(workspaces.dockerconfig.path)
  workingDir: $(workspaces.sbom.path)
  command: ["/bin/oras"]
  args:
    - attach
    - "--artifact-type"
    - application/spdx+json
    - "--plain-http=$(params.plain-http)"
    - "$(params.image-url)@$(params.image-digest)"
    - "sbom.spdx.json:application/spdx+json"
```

`oras attach` pushes the SBOM as a new artifact whose manifest has a `subject` field pointing at the image digest. That relationship is an OCI referrer. The SBOM is a separate object with its own digest, stored in the same repository, and discoverable by asking the registry "what refers to this image?" The image itself is not modified, so its digest does not change. That is the property that matters: attaching an SBOM cannot invalidate anything already computed over the image.

`--artifact-type application/spdx+json` labels the referrer so tools can filter for SBOMs among signatures and attestations that also refer to the same image. The final argument, `sbom.spdx.json:application/spdx+json`, is the file and its media type. `workingDir` is set to the workspace so that relative file name resolves.

Why two steps instead of one container that does both? Syft and oras are separate upstream tools with their own images, each pinned by digest. Keeping them as steps means a version bump to one does not touch the other, and a failure points at one tool.

## The Python lane's variant

[clavis-python](https://github.com/patterncatalyst/clavis-python) has its own `tekton/task-syft-sbom.yaml`, named `syft-sbom`, with the same position in the pipeline and the same `registry:repo@digest` source. It differs in three ways:

```yaml
args:
  - scan
  - registry:$(params.image-url)@$(params.image-digest)
  - -o
  - cyclonedx-json=$(workspaces.sbom.path)/sbom.cdx.json
```

- The format is CycloneDX JSON, not SPDX. The task description gives the reason: the Python `dist-info` metadata Syft reads is what the scanner matches against later.
- There is no `attach` step and no `oras`. The document lands in the `sbom` workspace as `sbom.cdx.json`, and nothing in the task pushes it to the registry.
- The Syft image is pinned by digest inline, and `SYFT_CHECK_FOR_APP_UPDATE` is set to `"false"` so the tool makes no outbound version check on a network that has no outbound access.

So in the Java lane the SBOM is stored as a registry referrer, and in the Python lane it is a workspace file only. Neither task emits the SBOM as a Tekton result or signs it. Signing is a later pipeline stage, and the chapter on signing design covers what it covers.

## Fragile bits

- The image must already be pushed and readable. The task runs after `await-buildrun`, so it is.
- Referrer discovery depends on registry support. A registry without the OCI 1.1 referrers API falls back to a tag-schema convention in oras, which works but is less tidy to query.
- A failed attach fails the pipeline, and so nothing downstream runs. An SBOM that was generated but never stored is treated as a failure.
- The SBOM is not signed by this task. Signing happens later in the pipeline and is covered in the signing chapter.

## Run it

The task is applied with the rest of `tekton/` (`oc apply -k tekton/`) and runs as part of the PipelineRun. After a successful run you can list what refers to the image with `oras discover <repo>@<digest>` and pull the document with `oras pull`. Feed it to any SPDX-aware tool to answer "does this image contain package X?".

## What you learned

- The SBOM is generated from the registry by digest, so it describes exactly the bytes that are later gated and signed.
- `oras attach` stores the SBOM as an OCI referrer, which links it to the image without changing the image's digest.
- Two steps, two pinned tool images, one shared workspace.

The next chapter adds the gate that decides whether this image is allowed to continue.

## For deeper coverage

- The SPDX specification, published by the Linux Foundation, for the document model behind `spdx-json`.
- The OCI Image and Distribution specifications, for the `subject` field and the referrers API.
- Anchore's Syft documentation for supported sources and cataloguers.
- The ORAS project documentation for `attach`, `discover`, and `pull`.

---

*Verification status: <span class="status status--unverified">unverified</span>. The Task YAML is authored and parses, but it has not run on a cluster. The highest-risk items to confirm on a real run are Syft authenticating to the OpenShift internal registry and `oras attach` against that registry's referrers support.*
