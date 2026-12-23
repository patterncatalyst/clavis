---
title: "Examples"
layout: plan
permalink: /examples/
description: "The three repositories that hold every runnable example in this tutorial, mapped to the chapters that use them."
---

The code for this tutorial lives in three public repositories, not in this
site's repo. Two build lanes produce images, and one delivery repo ships them.
Each chapter links to the files it walks through.

| Example | What it shows | Chapters |
|---|---|---|
| [clavis-java]({{ '/examples/clavis-java/' | relative_url }}) | The connected build lane: a Quarkus service on a UBI image, built with Shipwright and Tekton, with an SBOM and a scan gate | [The Quarkus service and its UBI image]({{ '/docs/build-the-quarkus-image/' | relative_url }}), [Shipwright and Tekton for the Java build]({{ '/docs/run-the-java-pipeline/' | relative_url }}), [SBOM with Syft]({{ '/docs/generate-the-sbom/' | relative_url }}), [The scan gate]({{ '/docs/scan-gate/' | relative_url }}), [Signing design]({{ '/docs/sign-with-chains/' | relative_url }}) |
| [clavis-python]({{ '/examples/clavis-python/' | relative_url }}) | The air-gapped build lane: a FastAPI service built from mirrored inputs with no network | [The FastAPI service and air-gap-safe crypto]({{ '/docs/fastapi-and-openssl/' | relative_url }}), [Building with no network]({{ '/docs/transfer-gate-and-offline-build/' | relative_url }}) |
| [clavis-gitops]({{ '/examples/clavis-gitops/' | relative_url }}) | The shared delivery layer: cluster bootstrap, signing, scanning, Argo CD, Rollouts, observability | [Bootstrap the platform]({{ '/docs/bootstrap-the-platform/' | relative_url }}) to [Walkthrough demo]({{ '/demos/' | relative_url }}) (placeholders) |

The repositories are separate. The Java and Python lanes are built
and released independently, and the delivery repo consumes both by image
digest.
