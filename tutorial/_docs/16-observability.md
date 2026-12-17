---
title: "Observability on the cluster"
order: 16
part: Delivery on the cluster
description: "Send traces and metrics from both services to an in-cluster collector and view them in Grafana."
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
  <p>This chapter covers delivery that runs on OpenShift Local (CRC 5), which is not yet stood up. The build and signing chapters it depends on are complete; this one ships once the cluster run is captured.</p>
</div>

