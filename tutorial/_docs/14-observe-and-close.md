---
title: "Observe and close the loop"
description: "Send traces and metrics from both services to an in-cluster collector and view them in Grafana."
order: 14
part: "Delivery on the cluster"
label: "Module"
kind: module
permalink: /docs/observe-and-close/
status: in-progress
---

## Planned scope

- Both services emit OpenTelemetry data over OTLP.
- Running an in-cluster OpenTelemetry collector that forwards to a single all-in-one Grafana LGTM image.
- Granting that image the security context it needs on a restricted cluster.
- Grafana datasources and a dashboard that show application spans and metrics.
- Exposing Grafana through an edge-TLS Route.
- Bringing observability up in a phase, then tearing down heavier components first, to fit one node.

<div class="callout">
  <p class="callout__title">Not yet written - needs a live cluster</p>
  <p>This chapter covers delivery on OpenShift Local. The cluster is up, but this part of the delivery layer has not been run yet; the chapter ships once that run is captured.</p>
</div>
