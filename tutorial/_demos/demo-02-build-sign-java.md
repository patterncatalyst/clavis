---
title: "Demo 02: Build and sign, Java lane"
demo_number: "02"
status: "CRC-provable"
runtime: "Quarkus / UBI10 openjdk-25 / Shipwright / Tekton Chains"
time: "~2 min"
demo_script: "demo-02-build-sign-java.sh"
run_command: "./demo-02-build-sign-java.sh"
cluster_required: true
prev_url: "/demos/demo-01-bootstrap/"
prev_title: "Demo 01: Bring up the platform"
next_url: "/demos/demo-03-airgap-python/"
next_title: "Demo 03: Air-gap transfer and Python build"
---

The Java lane builds on a pinned commit and hands one digest from task to task. Only the last task, after the scan gate, reports it, so Chains signs and attests only a gated digest, and the SBOM is stored under that digest's name.

## What the script does

| Step | Commands | Result |
|---|---|---|
| 1 | `oc apply -k shipwright/`, `with-tool-images.sh tekton/ \| oc apply -f -` | The Build, the pipeline and its tasks, with tool images by recorded digest |
| 2 | `tkn pipeline start clavis-java-build` on `origin/main` (or `CLAVIS_JAVA_SHA`) | A run on one 40-character commit SHA |
| 3 | `tkn pipelinerun describe` | `IMAGE_DIGEST` and the five tasks in order |
| 4 | `cosign verify`, `cosign verify-attestation` through the registry's public route | The signature and the provenance for that digest |
| 5 | `oras pull` of the tag `sha256-<hex>.sbom` | The SPDX SBOM stored for the digest |

## Captured output

Abridged; names and digests differ on every run:

```text
Step 2: Run the pipeline on a pinned commit
commit 2d91fa55118b0fa202268928a696fd0736fc9f4a
PipelineRun started: clavis-java-build-run-9ddvt
[create-buildrun : create] created BuildRun clavis-java-lwvph
[await-buildrun : await] built image-registry.openshift-image-registry.svc:5000/clavis/clavis-java@sha256:7848eb64bbf49641946f66596e380b7f83feea2793b25e6fcbfd40318f12f6a6
...
  OK: the Java pipeline run succeeded (PipelineRun clavis-java-build-run-9ddvt)

Step 3: Follow the digest
 NAME           VALUE
 IMAGE_URL      image-registry.openshift-image-registry.svc:5000/clavis/clavis-java
 IMAGE_DIGEST   sha256:7848eb64bbf49641946f66596e380b7f83feea2793b25e6fcbfd40318f12f6a6

 NAME                                          TASK NAME         STARTED          DURATION   STATUS
 clavis-java-build-run-9ddvt-emit-image        emit-image        5 seconds ago    5s         Succeeded
 clavis-java-build-run-9ddvt-scan-gate         scan-gate         14 seconds ago   8s         Succeeded
 clavis-java-build-run-9ddvt-syft-sbom         syft-sbom         26 seconds ago   11s        Succeeded
 clavis-java-build-run-9ddvt-await-buildrun    await-buildrun    1 minute ago     1m6s       Succeeded
 clavis-java-build-run-9ddvt-create-buildrun   create-buildrun   1 minute ago     6s         Succeeded

Step 4: Verify the signature and the provenance
{
  "identity": {
    "docker-reference": "image-registry.openshift-image-registry.svc:5000/clavis/clavis-java"
  },
  "image": {
    "docker-manifest-digest": "sha256:7848eb64bbf49641946f66596e380b7f83feea2793b25e6fcbfd40318f12f6a6"
  },
  "type": "cosign container image signature"
}
pipeline: clavis-java-build
revision: 2d91fa55118b0fa202268928a696fd0736fc9f4a
task: create-buildrun Succeeded
task: await-buildrun Succeeded
task: syft-sbom Succeeded
task: scan-gate Succeeded
task: emit-image Succeeded

Step 5: Read the SBOM stored for the digest
SPDX-2.3
300 packages
maven 180
oci 1
rpm 119
```

## What to watch

- `await-buildrun` reports the built digest as `BUILT_SHA`, which Chains ignores; only `emit-image`, after `scan-gate`, reports `IMAGE_DIGEST`.
- The digest in the signature and the commit in the provenance match the run.
- The SBOM tag is derived from the digest, so it can only describe that image.

## CRC-provable vs needs a FIPS cluster

All of this step is CRC-provable.

## Reference

- [Run the Java pipeline]({{ '/docs/run-the-java-pipeline/' | relative_url }})
- [SBOM with Syft]({{ '/docs/generate-the-sbom/' | relative_url }})
- [Sign with Tekton Chains]({{ '/docs/sign-with-chains/' | relative_url }})
- [Demo script](https://github.com/{{ site.github_username }}/{{ site.github_repo }}/tree/main/demo)
