---
title: "SBOM with Syft"
description: "Generate an SPDX JSON software bill of materials for an image addressed by digest, and store it beside that image in the registry under a tag derived from the digest."
duration: 30 minutes
order: 7
part: "Supply-chain integrity"
label: "Chapter"
kind: concept
permalink: /docs/generate-the-sbom/
---

## Learning objectives

By the end of this chapter you can:

- Explain why the SBOM task scans `repo@digest` from the registry instead of a local build directory.
- Read the `clavis-syft-sbom` Task and say what each of its two steps does and why they are separate.
- Explain how a tag derived from the image digest binds the SBOM to one exact image, and why the OpenShift registry needs that instead of an OCI referrer.
- Identify which parts of the SBOM step are provable locally and which need a cluster registry.

## Diagram

{% include excalidraw.html file="java-pipeline-flow" alt="Pipeline flow from create-buildrun and await-buildrun through syft-sbom and scan-gate to emit-image, after which Tekton Chains signs the image" caption="Figure 8.1: The Java pipeline. The syft-sbom task runs straight after the build is awaited." %}

## Why this matters

The build chapters produced an image. A scanner can tell you what is vulnerable in it today, but only an inventory tells you what is in it at all, and it lets you answer the next CVE question without rebuilding anything. This chapter adds that inventory as a pipeline task and stores it where the image lives, so the two cannot drift apart.

The task is `tekton/tasks/syft-sbom.yaml` in the [clavis-java repository](https://github.com/patterncatalyst/clavis-java). The later chapters on the [scan gate]({{ '/docs/scan-gate/' | relative_url }}) and [signing design]({{ '/docs/sign-with-chains/' | relative_url }}) depend on the digest-addressed handoff that this task also uses.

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

The remaining parameter, `plain-http`, is the string `"false"` unless you are pointing at a non-TLS development registry. Tekton parameters are strings, which is why the boolean is quoted.

The tool images are not parameters, so a PipelineRun cannot swap them. They are UBI images built on your cluster from `clavis-gitops/tools/`. Git names them without a digest, because each cluster's build produces its own; `clavis-gitops/tools/with-tool-images.sh` writes in the digests your cluster recorded when `tekton/` is applied, and an admission policy refuses any `clavis-tools` image that is not one of them.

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
  image: image-registry.openshift-image-registry.svc:5000/clavis-tools/syft
  env:
    - name: DOCKER_CONFIG
      value: $(workspaces.dockerconfig.path)
  command: ["/usr/local/bin/syft"]
  args:
    - "registry:$(params.image-url)@$(params.image-digest)"
    - "--output"
    - "spdx-json=$(workspaces.sbom.path)/sbom.spdx.json"
```

The `registry:` prefix tells Syft to pull the image's manifest and layers from the registry and catalog them there. It does not need a container runtime socket or a local copy, which matters because a pipeline pod has neither. `DOCKER_CONFIG` points at the directory holding `config.json`, which is how Syft authenticates to a private registry.

The output format is `spdx-json`. SPDX is an ISO-standard inventory format and JSON is the form most downstream tooling reads. The `format=path` syntax writes the document straight into the shared workspace, so the next step can pick it up by name.

Syft reads package databases and language manifests inside the image layers. For this image that means the UBI RPM database plus the Maven artifacts in the Quarkus fast-jar layout. It reports what it can identify. An SBOM generated this way is an observation of the image rather than a build-time declaration, so a dependency copied in as an unlabeled blob can be missed.

### Step two: push beside the image

```yaml
- name: attach
  image: image-registry.openshift-image-registry.svc:5000/clavis-tools/oras
  env:
    - name: DOCKER_CONFIG
      value: $(workspaces.dockerconfig.path)
    - name: REPO
      value: $(params.image-url)
    - name: DIGEST
      value: $(params.image-digest)
    - name: PLAIN_HTTP
      value: $(params.plain-http)
  workingDir: $(workspaces.sbom.path)
  script: |
    #!/bin/sh
    set -eu
    case "$DIGEST" in                                              #A
      sha256:*) hex=${DIGEST#sha256:} ;;
      *) echo "unexpected digest: $DIGEST" >&2; exit 1 ;;
    esac
    ...                                                            #B
    oras push --plain-http="$PLAIN_HTTP" --artifact-type application/spdx+json \
      --annotation "dev.clavis.sbom.subject=$REPO@$DIGEST" \
      "$REPO:sha256-$hex.sbom" sbom.spdx.json:application/spdx+json   #C
```

- **#A** The digest arrives as an environment variable, never spliced into the script, and is checked to be `sha256:` followed by 64 hex characters before it becomes part of a tag.
- **#B** The elided lines reject any other character or length.
- **#C** The SBOM is pushed to the image's own repository under the tag `sha256-<hex>.sbom`.

The tag is the link. `sha256-<hex>` is the image digest with the colon replaced, which is the convention cosign uses for its `.sig` and `.att` tags, so the signature, the attestation and the SBOM for one image sit side by side under predictable names. The image itself is not modified, so its digest does not change: storing an SBOM cannot invalidate anything already computed over the image. The `dev.clavis.sbom.subject` annotation records the full `repo@digest` inside the SBOM's manifest as well. It is a project key rather than `org.opencontainers.image.ref.name`, which names a tag inside an index, not the image an artifact describes.

The OCI 1.1 way to link the two is a referrer, a manifest whose `subject` field points at the image, which `oras attach` creates. The OpenShift image registry has no referrers API, so `oras attach` falls back to a tag index that lists the referrers, and the registry rejects that index: every manifest it stores is recorded in an image stream, and an image stream requires a platform on each index entry. A plain manifest under a digest-derived tag is stored like any other image. On a registry with referrer support, `oras attach` is the tidier choice.

`--artifact-type application/spdx+json` labels the artifact so tools can tell an SBOM from a signature or an attestation. The final argument, `sbom.spdx.json:application/spdx+json`, is the file and its media type. `workingDir` is set to the workspace so that relative file name resolves.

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
- There is no push step and no `oras`. The document lands in the `sbom` workspace as `sbom.cdx.json`, and nothing in the task pushes it to the registry.
- The Syft image is pinned by digest inline, and `SYFT_CHECK_FOR_APP_UPDATE` is set to `"false"` so the tool makes no outbound version check on a network that has no outbound access.

So in the Java lane the SBOM is stored in the registry beside the image, and in the Python lane it is a workspace file only. Neither task emits the SBOM as a Tekton result or signs it. Signing is a later pipeline stage, and the chapter on signing design covers what it covers.

## Fragile bits

- The image must already be pushed and readable. The task runs after `await-buildrun`, so it is.
- The tag convention is a naming agreement, not a registry relationship: nothing stops someone with push access from overwriting `sha256-<hex>.sbom`. The SBOM is trustworthy only while push access to the repository is.
- A failed push fails the pipeline, and so nothing downstream runs. An SBOM that was generated but never stored is treated as a failure.
- The SBOM is not signed by this task. Signing happens later in the pipeline and is covered in the signing chapter.

## Run it

The task is applied with the rest of `tekton/` (`../clavis-gitops/tools/with-tool-images.sh tekton/ | oc apply -f -`) and runs as part of the PipelineRun. After a successful run the repository has a `sha256-<hex>.sbom` tag beside the image; `oras pull <repo>:sha256-<hex>.sbom` fetches the document. Feed it to any SPDX-aware tool to answer "does this image contain package X?".

## What you learned

- The SBOM is generated from the registry by digest, so it describes exactly the bytes that are later gated and signed.
- The SBOM is stored under a tag derived from the image digest, which links it to the image without changing the image's digest and works on a registry without the referrers API.
- Two steps, two pinned tool images, one shared workspace.

The next chapter adds the gate that decides whether this image is allowed to continue.

## For deeper coverage

- The SPDX specification, published by the Linux Foundation, for the document model behind `spdx-json`.
- The OCI Image and Distribution specifications, for the `subject` field and the referrers API.
- Anchore's Syft documentation for supported sources and cataloguers.
- The ORAS project documentation for `push`, `attach`, and `pull`.
- The Sigstore cosign documentation, for the `sha256-<digest>.sig` tag convention.
