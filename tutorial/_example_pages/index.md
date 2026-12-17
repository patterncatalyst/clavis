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
| [clavis-java]({{ '/examples/clavis-java/' | relative_url }}) | The connected build lane: a Quarkus service on a UBI image, built with Shipwright and Tekton, with an SBOM and a scan gate | [4]({{ '/docs/04-quarkus-service-and-ubi-image/' | relative_url }}), [5]({{ '/docs/05-shipwright-and-tekton-java/' | relative_url }}), [8]({{ '/docs/08-sbom-with-syft/' | relative_url }}), [9]({{ '/docs/09-the-scan-gate/' | relative_url }}), [10]({{ '/docs/10-signing-design/' | relative_url }}) |
| [clavis-python]({{ '/examples/clavis-python/' | relative_url }}) | The air-gapped build lane: a FastAPI service built from mirrored inputs with no network | [6]({{ '/docs/06-fastapi-service-and-airgap-crypto/' | relative_url }}), [7]({{ '/docs/07-building-with-no-network/' | relative_url }}) |
| [clavis-gitops]({{ '/examples/clavis-gitops/' | relative_url }}) | The shared delivery layer: cluster bootstrap, signing, scanning, Argo CD, Rollouts, observability | [12]({{ '/docs/12-crc-bootstrap-and-operators/' | relative_url }}) to [17]({{ '/docs/17-the-walkthrough/' | relative_url }}) (placeholders) |

The repositories are separate. The Java and Python lanes are built
and released independently, and the delivery repo consumes both by image
digest.
