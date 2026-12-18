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

The connected lane builds clavis-java from UBI, gates it, and signs only the image that passed. This step shows the signature and the SBOM attestation on that digest.

<div class="callout">
  <p class="callout__title">Not yet run, needs a live cluster</p>
  <p>This step runs on OpenShift Local (CRC 5), which is not yet stood up. The script and narration are written and reviewed; the captured output lands once the cluster is up. The commands below have not been run end to end yet.</p>
</div>

## What the script does

1. `oc apply -k tekton/` in clavis-java. Loads the Build and the Pipeline.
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

- [Chapter 5: Shipwright and Tekton, Java]({{ '/docs/05-shipwright-and-tekton-java/' | relative_url }})
- [Chapter 8: SBOM with Syft]({{ '/docs/08-sbom-with-syft/' | relative_url }})
- [Chapter 13: Chains signing live]({{ '/docs/13-chains-signing-live/' | relative_url }})
- [Demo script](https://github.com/{{ site.github_username }}/{{ site.github_repo }}/tree/main/demo)
