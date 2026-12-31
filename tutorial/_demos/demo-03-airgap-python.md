---
title: "Demo 03: Air-gap transfer and Python build"
demo_number: "03"
status: "CRC-provable"
runtime: "FastAPI / UBI10 python-314 / uv / simulated air gap"
time: "~3 min"
demo_script: "demo-03-airgap-python.sh"
run_command: "./demo-03-airgap-python.sh"
cluster_required: true
prev_url: "/demos/demo-02-build-sign-java/"
prev_title: "Demo 02: Build and sign, Java lane"
next_url: "/demos/demo-04-scan-gate/"
next_title: "Demo 04: Scan and admission gate"
---

The high side builds without a network, so everything it needs crosses the gap in one signed bundle: the source at one commit, the wheels and sdists, the RPMs, the vendored crates and the base images, each by hash. The high side verifies the signature and every checksum before it unpacks anything, then builds with no network and an empty image store.

On OpenShift Local the gap is simulated: the high side is the `clavis-highside` namespace with egress denied, which demo 01's `verify-airgap.sh` checks, not a separate network.

## What the script does

| Step | Commands | Result |
|---|---|---|
| 1 | `transfer-key.sh` (only if no key exists), `make-bundle.sh` | A signed bundle of every input, about 800 MB |
| 2 | copy the bundle, append one byte to one wheel, `ingest-bundle.sh` | Rejected at the checksum check; nothing unpacked |
| 3 | `ingest-bundle.sh` and `publish.sh` on the real bundle | Verified, then base images, the source context and the wheels pushed into the cluster |
| 4 | apply the air-gap build strategy and the pipeline, `oc create -f tekton/pipelinerun.yaml` | A gated, reported `clavis-python` digest |
| 5 | `verify-signing.sh` | The Chains signature and provenance |

The bundle is built in a temporary directory under `/tmp` and removed on exit. The transfer key stays in `$CLAVIS_HOME/transfer-key`.

## Captured output

Abridged; commits, digests and paths differ:

```text
Step 1: Build the bundle on the low side
== source (4dfa92fb6ad2b841d7f7871268d17de2e8c1dbf8)
== wheels and sdists
53 files
== rpms and crates (inside registry.access.redhat.com/ubi10/ubi@sha256:ed981255cbea5a1bab30f599846805f28e16c15eb56a8c3d780978cf2fa0c552)
50 rpms
== base images
ubi10-ubi
ubi10-python-314-minimal
== SHA256SUMS and signature
bundle /tmp/tmp.R1WO7weVGh/bundle: 218 files, 805M

Step 2: Tamper with a copy
Verifying signature over SHA256SUMS ...
Checking listed paths ...
Checking the bundle holds exactly the listed files ...
Verifying 218 checksums ...
wheels/fastapi-0.168.1-py3-none-any.whl: FAILED
sha256sum: WARNING: 1 computed checksum did NOT match
REJECTED: checksum mismatch
nothing unpacked

Step 3: Ingest and publish on the high side
Bundle verified.
  commit 4dfa92fb6ad2b841d7f7871268d17de2e8c1dbf8, created 2026-12-31T19:33:15Z
  50 rpms, 53 wheels and sdists, 33 crates
== base images
image-registry.openshift-image-registry.svc:5000/clavis-transfer/ubi10-ubi@sha256:ed981255...  (from registry.access.redhat.com/ubi10/ubi@sha256:ed981255...)
image-registry.openshift-image-registry.svc:5000/clavis-transfer/ubi10-python-314-minimal@sha256:8503e244...  (from registry.access.redhat.com/ubi10/python-314-minimal@sha256:8503e244...)
== source bundle
image-registry.openshift-image-registry.svc:5000/clavis-transfer/clavis-python-source@sha256:6894667e...  (commit 4dfa92fb6ad2b841d7f7871268d17de2e8c1dbf8, tagged ingested)
== PyPI mirror
53 files in the mirror

Step 4: Build on the high side
PipelineRun started: clavis-python-w8wfc
[scan-gate : roxctl-image-check] (TOTAL: 1, LOW: 1, MEDIUM: 0, HIGH: 0, CRITICAL: 0)
[emit-image : emit] emitted image-registry.openshift-image-registry.svc:5000/clavis-highside/clavis-python@sha256:8f81e477e046b2b8782a389b240f2cbac495e6c7b18a5c5adf274eaa919473fb
 NAME                                  TASK NAME         STARTED          DURATION   STATUS
 clavis-python-w8wfc-emit-image        emit-image        9 seconds ago    5s         Succeeded
 clavis-python-w8wfc-scan-gate         scan-gate         19 seconds ago   10s        Succeeded
 clavis-python-w8wfc-syft-sbom         syft-sbom         28 seconds ago   9s         Succeeded
 clavis-python-w8wfc-await-buildrun    await-buildrun    2 minutes ago    1m37s      Succeeded
 clavis-python-w8wfc-create-buildrun   create-buildrun   2 minutes ago    7s         Succeeded

Step 5: Verify the signature and provenance
  signing: 14 checks PASS
```

## What to watch

- The tampered copy fails on the checksum, not the signature: the signature covers the checksum list, which is unchanged, and the list catches the changed wheel.
- The mirrored base images keep the digests of the public ones, because the bundle copies every manifest byte for byte.
- The high-side run has the same task order and the same gate as the Java lane.

## CRC-provable vs needs a FIPS cluster

All of this step is CRC-provable, with the gap simulated on one node. The transfer key is ECDSA P-256 over SHA-256, both FIPS 140-3 approved; that it runs in a FIPS provider needs a FIPS host.

## Reference

- [Build the FastAPI image]({{ '/docs/fastapi-and-openssl/' | relative_url }})
- [Building with no network]({{ '/docs/transfer-gate-and-offline-build/' | relative_url }})
- [Demo script](https://github.com/{{ site.github_username }}/{{ site.github_repo }}/tree/main/demo)
