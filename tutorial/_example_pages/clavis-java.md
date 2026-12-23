---
title: "clavis-java"
description: "The connected, low-side build lane: a Quarkus service on UBI 10 OpenJDK 25, built with Shipwright and Tekton."
---

The Java lane builds where network access is available. A CVE is remediated
here first, and the artifacts from this build are the ones that cross the air
gap to the Python lane.

Repository:

https://github.com/patterncatalyst/clavis-java

## What is inside

| Path | Contents |
|---|---|
| `src/`, `pom.xml` | A Quarkus 3.40 service with `GET /crypto-selftest` (SHA-256, SecureRandom, active providers) and `GET /tls-selftest` (an outbound TLS 1.3 handshake that reports protocol, cipher suite, and named group). OpenTelemetry and Micrometer export over OTLP. |
| `Containerfile` | A multi-stage UBI 10 and OpenJDK 25 build. Every base image is pinned by digest, no crypto library is bundled, and the ML-KEM hybrid groups are excluded from `jdk.tls.namedGroups`. |
| `shipwright/` | A Buildah ClusterBuildStrategy, a Build, and a BuildRun template. |
| `tekton/` | The pipeline and its tasks: build, SBOM, and scan gate. `tekton/README.md` explains the task layout. |
| `deploy/` | A Kustomize base with the image referenced by digest, for Argo CD. |
| `jbang/` | A single-file JBang path for running `/crypto-selftest` without a build. |
| `observability/` | A local Grafana LGTM stack under podman compose. |

Run it locally with `mvn verify`, then `podman build -f Containerfile -t clavis-java:dev .`.
FIPS-mode behavior needs a FIPS host, so the local checks do not cover it.

## Chapters that use it

- [The Quarkus service and its UBI image]({{ '/docs/build-the-quarkus-image/' | relative_url }}): the app and the Containerfile.
- [Shipwright and Tekton for the Java build]({{ '/docs/run-the-java-pipeline/' | relative_url }}): the `shipwright/` and `tekton/` manifests.
- [SBOM with Syft]({{ '/docs/generate-the-sbom/' | relative_url }}): the SBOM task.
- [The scan gate]({{ '/docs/scan-gate/' | relative_url }}): the gate task and what it depends on.
- [Signing design]({{ '/docs/sign-with-chains/' | relative_url }}): why image emission is a separate task that runs after the gate.

Back to [all examples]({{ '/examples/' | relative_url }}).
