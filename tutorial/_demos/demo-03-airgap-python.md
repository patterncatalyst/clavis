---
title: "Demo 03: Air-gap transfer and Python build"
demo_number: "03"
status: "CRC-provable"
runtime: "FastAPI / UBI10 python-314 / uv / simulated air gap"
time: "~20 min"
demo_script: "demo-03-airgap-python.sh"
run_command: "./demo-03-airgap-python.sh"
cluster_required: true
prev_url: "/demos/demo-02-build-sign-java/"
prev_title: "Demo 02: Build and sign, Java lane"
next_url: "/demos/demo-04-scan-gate/"
next_title: "Demo 04: Scan and admission gate"
---

The high-side lane builds clavis-python with no network and only hashed inputs, then reaches the same gate and signature as the Java lane. On one CRC node the transfer is simulated.

<div class="callout">
  <p class="callout__title">Not yet run, needs a live cluster</p>
  <p>This step runs on OpenShift Local (CRC 5), which is not yet stood up. The script and narration are written and reviewed; the captured output lands once the cluster is up. The commands below have not been run end to end yet.</p>
</div>

## What the script does

1. `uv lock` on the connected side, then `uv export --format requirements-txt`. Produces a fully hashed lockfile and the wheel set. `uv export` writes hashes by default.
2. The transfer gate script verifies checksums of the bundle and refuses anything that does not match. A directory copy stands in for the physical media.
3. `oc apply -k tekton/` in clavis-python with the build pointed at the internal mirror.
4. `tkn pipeline start clavis-python --showlog`. The build installs with `--no-index --require-hashes`.
5. `scan-gate` against the offline vulnerability database, then `emit-image`, then Chains signs.
6. `cosign verify --key cosign.pub --insecure-ignore-tlog <image>@<digest>`. Checks the signature. `--insecure-ignore-tlog` keeps cosign from reaching for Rekor in the air gap.

## What to watch

- The build log shows `--no-index` and the install fails if a wheel is missing from the mirror or its hash differs.
- The transfer gate rejects a bundle with one altered file.
- The Python pipeline ends with the same `IMAGE_URL` and `IMAGE_DIGEST` results as the Java lane.

## CRC-provable vs needs a FIPS cluster

CRC-provable. The transfer is simulated on one node, so the physical media step is not exercised.

## Reference

- [Chapter 6: FastAPI service and air-gap crypto]({{ '/docs/06-fastapi-service-and-airgap-crypto/' | relative_url }})
- [Chapter 7: Building with no network]({{ '/docs/07-building-with-no-network/' | relative_url }})
- [Demo script](https://github.com/{{ site.github_username }}/{{ site.github_repo }}/tree/main/demo)
