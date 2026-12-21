---
title: "Reconciliation plan"
render_with_liquid: false
---

# Reconciliation plan

Per-claim verification log. Claims added during the deeper chapter passes that
rest on reading the code or on documented tool behavior, not on a live run.
Confirm each on the CRC 5 bring-up (see `crc5-bringup-checklist.md`), then move
it to verified with the observation that settled it.

## Unverified claims to confirm on a real run

| Chapter | Claim | How to confirm |
|---|---|---|
| 01 | The scan gate fails closed on a scanner error and on an enforced policy failure (no pass is emitted). | Run the pipeline against a fixable-CVE image with an enforced build-stage policy; confirm non-zero exit and no `IMAGE_DIGEST`. |
| 02 | The Python lane's air-gap build strategy and builder image are mirrored internally. | Inspect the running build on the cluster; confirm the builder image resolves from the internal mirror with no external pull. |
| 02 | The transfer gate verifies the signature first, then every checksum, and rejects the whole bundle on any mismatch. | Exercise `verify-bundle.sh` against a tampered bundle (it is currently a stub); confirm rejection. |
| 05 / 10 | Tekton Chains signs on pipeline-level `IMAGE_URL`/`IMAGE_DIGEST` results, and only post-gate names appear. | Run Chains on the cluster; confirm the signed subject is the gated digest and `BUILT_*` names are not signed. |
| 09 | `roxctl image check` exits 0 on an empty Central (no enforced policy passes everything). | Point the gate at a fresh Central with no enforced policy; confirm exit 0, then add an enforced policy and confirm the block. |
| 10 | Tekton Chains reads the signing key Secret from `openshift-pipelines`; the ConfigMap shape (`artifacts.oci.storage: oci`, `artifacts.oci.signer: x509`, `transparency.enabled: false`) is correct for key-based cosign. | Confirm the Chains namespace and the exact signer config on the cluster; the `x509` signer value is the least certain item, check it first. |
| 10 | Admission verifies with the public half of the signing key. | Confirm the admission policy references the public key; it is not in clavis-gitops yet. |
| 11 | Under the FIPS `jdk.tls.namedGroups` pin there is no in-app post-quantum TLS group offered. | On a FIPS cluster, capture the ClientHello/ServerHello and confirm no ML-KEM group. |
| 06 | `/proc/self/maps` shows `libcrypto` already mapped at the point the self-test reads it; `uses_system_openssl` is false for an OpenSSL outside `/usr/lib` or `/lib`. | Run the self-test endpoint and read its output. |
| 08 | Where the Python lane's CycloneDX SBOM is stored depends on the PipelineRun's workspace binding (no oras attach in that task). | Inspect the PipelineRun workspace on the cluster. |
| 18 | Feed-staleness fail-closed guidance (clean = clean as of the last imported feed; fail past a max age). | Design reasoning; confirm the chosen max-age policy once the offline DB flow runs. |
| 20 | Konflux/Conforma mapping and RHTAP as the supported distribution. | Web-verified 2026-12-20: Enterprise Contract renamed Conforma (Jan 2025); RHTAP is the productized downstream of Konflux (RHTAP 1.x shipped). Re-confirm product currency before a talk. |
| 21 | AI-assist least-privilege and prompt-injection guidance. | Design reasoning; no runtime claim. |

## Cross-repo follow-ups (not blocking the tutorial)

- `origin-cli` image pin skew: clavis-java Tekton tasks pin `origin-cli:5.0`, the
  clavis-python task pins an `origin-cli` image commented 4.22. Confirm whether
  intentional and align if not. (Lives in the build repos, not the tutorial.)

## Diagram opportunities (noted, not yet generated)

A future figure pass could add, where the concept is dense and not already
covered by the chapter's top figure:

- ch04: ServerHello byte-layout showing the offsets the TLS probe skips to reach `key_share`.
- ch05: a trust-timeline showing which result names exist at each stage (`BUILT_*` after await, `IMAGE_*` only after the gate) and where Chains may act.
- ch06: the five-step install order (cffi built first, build tools removed at the end).
- ch08: a referrer diagram (image manifest with the SBOM manifest pointing at it via `subject`).
- ch09: Central enforcement states (empty, inform, enforce) against the gate's exit code.
- ch10: key custody (private key in `openshift-pipelines`, public half to admission).
- ch20: hand-built to Konflux correspondence, with the transfer gate drawn as not replaced.
