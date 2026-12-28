---
title: "clavis-python"
description: "The air-gapped, high-side build lane: a FastAPI service on UBI 10 Python 3.14, built from mirrored inputs with no network."
---

The Python lane builds with no outbound network access. That constraint is the
point: every input must be mirrored, hash-pinned, and carried across the gap
before the build starts.

Repository:

https://github.com/patterncatalyst/clavis-python

## What is inside

| Path | Contents |
|---|---|
| `src/clavis_python/` | A FastAPI app with `/health`, `/crypto-selftest`, and `/tls-selftest`. |
| `Containerfile` | A UBI-only multi-stage build. The `cryptography` package is built from source against the system OpenSSL. |
| `build-inputs/` | Hash-pinned build tools, the build-stage RPM list, and an air-gap cargo configuration. |
| `transfer/` | The transfer gate: build a signed bundle on the low side, verify and unpack it on the high side, publish it to the cluster. |
| `shipwright/`, `tekton/` | Build and pipeline manifests for the air-gapped lane. |
| `deploy/base/` | A Kustomize base with the image referenced by digest. |
| `docs/` | `AIR-GAP.md`, `FIPS.md`, `OBSERVABILITY.md`, and `SURVEY.md` (the pinned versions). |

`scripts/verify-local.sh` builds online, runs the container, and probes the
endpoints. It is a local check and does not prove the air-gapped build.

## Chapters that use it

- [Build the FastAPI image]({{ '/docs/fastapi-and-openssl/' | relative_url }}): the app and the Containerfile.
- [Building with no network]({{ '/docs/transfer-gate-and-offline-build/' | relative_url }}): `build-inputs/` and `transfer/`.

Back to [all examples]({{ '/examples/' | relative_url }}).
