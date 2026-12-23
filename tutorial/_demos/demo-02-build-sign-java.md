---
title: "Demo 02: Build and sign, Java lane"
demo_number: "02"
status: "CRC-provable"
runtime: "Quarkus / UBI10 openjdk-25 / Shipwright / Tekton Chains"
time: "~15 min"
demo_script: "demo-02-build-sign-java.sh"
run_command: "./demo-02-build-sign-java.sh"
cluster_required: true
prev_url: "/demos/demo-01-bootstrap/"
prev_title: "Demo 01: Bring up the cluster"
next_url: "/demos/demo-03-airgap-python/"
next_title: "Demo 03: Air-gap transfer and Python build"
---

The connected lane builds clavis-java from UBI, gates it, and signs the image only after it passes. This step shows the signature and the SBOM attestation on that digest.

<div class="callout">
  <p class="callout__title">Not yet run, needs a live cluster</p>
  <p>This step runs on OpenShift Local. The script and narration are written and reviewed, but the commands below have not been run end to end yet; the captured output lands once they have.</p>
</div>

## What the script does

1. `oc apply -k shipwright/`, then `tekton/` through `clavis-gitops/tools/with-tool-images.sh`, in clavis-java. Loads the Build and the Pipeline, with the SBOM task pinned to the tool digests this cluster built.
2. `tkn pipeline start clavis-java-build --showlog`. Runs the pipeline.
3. `create-buildrun` and `await-buildrun`. Shipwright runs buildah and the wait task emits `BUILT_REPO` and `BUILT_SHA`.
4. `syft-sbom` then `scan-gate`. Syft writes the SBOM, then `roxctl image check` decides.
5. `emit-image`. Emits `IMAGE_URL` and `IMAGE_DIGEST` only after the gate passed.
6. `cosign verify --key cosign.pub --insecure-ignore-tlog <image>@<digest>`. Checks the Chains signature.
7. `cosign verify-attestation --key cosign.pub --insecure-ignore-tlog --type slsaprovenance <image>@<digest>`. Checks the attestation record. Chains is configured with `transparency.enabled=false`, so `--insecure-ignore-tlog` keeps cosign from reaching for Rekor, and there is no Fulcio lookup.

## What to watch

- Tasks run in order and `emit-image` starts only after `scan-gate` succeeds.
- The TaskRun or PipelineRun gains a `chains.tekton.dev/signed=true` annotation.
- `cosign verify` succeeds against the digest, not a tag.

## CRC-provable vs needs a FIPS cluster

All of this step is CRC-provable.

## Reference

- [Shipwright and Tekton for the Java build]({{ '/docs/run-the-java-pipeline/' | relative_url }})
- [SBOM with Syft]({{ '/docs/generate-the-sbom/' | relative_url }})
- [Signing design]({{ '/docs/sign-with-chains/' | relative_url }})
- [Demo script](https://github.com/{{ site.github_username }}/{{ site.github_repo }}/tree/main/demo)
