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
| `build-inputs/` | Hash-pinned build tools and an air-gap cargo configuration. |
| `transfer/` | A verified-transfer gate stub for the hand-off across the gap. The full tooling comes later. |
| `shipwright/`, `tekton/` | Build and pipeline manifests for the air-gapped lane. |
| `deploy/base/` | A Kustomize base with the image referenced by digest. |
| `docs/` | `AIR-GAP.md`, `FIPS.md`, `OBSERVABILITY.md`, and `SURVEY.md` (the pinned versions). |

`scripts/verify-local.sh` builds online, runs the container, and probes the
endpoints. It is a local check and does not prove the air-gapped build.

## Chapters that use it

- [FastAPI service and air-gap crypto]({{ '/docs/06-fastapi-service-and-airgap-crypto/' | relative_url }}): the app and the Containerfile.
- [Building with no network]({{ '/docs/07-building-with-no-network/' | relative_url }}): `build-inputs/` and `transfer/`.

Back to [all examples]({{ '/examples/' | relative_url }}).
