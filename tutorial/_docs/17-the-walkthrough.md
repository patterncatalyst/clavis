---
title: "The walkthrough"
order: 17
part: The walkthrough demo
description: "An end-to-end demo that follows a CVE from detection to a clean re-scan across the clavis repositories."
---

This chapter is the map of the end-to-end run: which step proves what, and where each one can be proven. The step-by-step pages, with the commands to run and the output to expect, are in the [walkthrough collection]({{ '/demos/' | relative_url }}).

<div class="callout">
  <p class="callout__title">Not yet run - needs a live cluster</p>
  <p>The walkthrough runs on OpenShift Local (CRC 5), which is not yet stood up. The build and signing chapters it depends on are complete; the demo pages describe each step but nothing in them has been run end to end yet. They are updated once the cluster run is captured.</p>
</div>

## The loop, step by step

The demo follows one CVE from detection to a clean re-scan. Each step has its own page, and the label says where the step can be proven.

| Step | What happens | Where it is proven |
|---|---|---|
| [1. Bring up the cluster]({{ '/demos/demo-01-bootstrap/' | relative_url }}) | Start CRC, install the pinned operators, stand up the registry, mirror and object store | CRC-provable |
| [2. Build and sign, Java lane]({{ '/demos/demo-02-build-sign-java/' | relative_url }}) | Shipwright builds the image from UBI, Syft produces an SBOM, the scan gate runs, Chains signs | CRC-provable |
| [3. Air-gap transfer and Python build]({{ '/demos/demo-03-airgap-python/' | relative_url }}) | Curate inputs on the connected side, pass the verified transfer gate, then build with no network from hashed inputs only | CRC-provable (transfer simulated) |
| [4. Scan and admission gate]({{ '/demos/demo-04-scan-gate/' | relative_url }}) | Scan the image and have the admission policy check the signer and CVEs | CRC-provable |
| [5. Deliver and canary rollout]({{ '/demos/demo-05-deliver-canary/' | relative_url }}) | Argo CD syncs by digest and a Rollouts canary promotes | CRC-provable |
| [6. Observe and close the loop]({{ '/demos/demo-06-observe-close/' | relative_url }}) | Traces and metrics reach Grafana from both services, then the running digest is re-scanned and the finding is gone | CRC-provable; the FIPS-module and no-bundled-crypto confirmations need a FIPS cluster |

Two checks in the last step cannot be proven on CRC. Confirming that the runtime uses the FIPS-validated module, and that the Java TLS handshake succeeds under it, needs a FIPS cluster. Confirming that the image carries no cryptography of its own also needs one, although the static check that the image is UBI-only runs on CRC. The split and its reasons are explained in [the FIPS chapter]({{ '/docs/11-fips-provable-and-deferred/' | relative_url }}).

## The demo scripts

The demo-control scripts live in the [`demo/` directory of the clavis repository](https://github.com/patterncatalyst/clavis/tree/main/demo), separate from the build and delivery repositories they drive. Each script prints what it is about to do before it does it, and the steps run phase by phase so a single node is never asked to hold everything at once. When no cluster is available, `./run-all.sh --explain` reads the walkthrough as a script without running anything. The repository is at [github.com/patterncatalyst/clavis](https://github.com/patterncatalyst/clavis).
