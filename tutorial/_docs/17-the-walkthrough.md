---
title: "The walkthrough"
order: 17
part: The walkthrough demo
description: "An end-to-end demo that follows a CVE from detection to a clean re-scan across the clavis repositories."
---

## Planned scope

- The full remediation loop run live, one step at a time, with each step labelled by what it proves.
- Which steps a single OpenShift Local (CRC) cluster can prove and which need a FIPS-enabled cluster.
- The demo-control scripts that drive each step and print what they are about to do.
- How to run the demo phase by phase so a single node is never asked to hold everything at once.
- How to read the walkthrough as a script when no cluster is available.

<div class="callout">
  <p class="callout__title">Not yet written - needs a live cluster</p>
  <p>This chapter covers delivery that runs on OpenShift Local (CRC 5), which is not yet stood up. The build and signing chapters it depends on are complete; this one ships once the cluster run is captured. Nothing below has been run end to end yet.</p>
</div>

## The planned walkthrough

The demo walks the loop in this order. The label on each step says where it can be proven.

| Step | What happens | Where it is proven |
|---|---|---|
| Bring up the cluster | Start CRC, install the pinned operators, stand up the registry, mirror and object store | CRC-provable |
| Build and sign, Java lane | Shipwright builds the image from UBI, Syft produces an SBOM, the scan gate runs, Chains signs | CRC-provable |
| Carry across the air gap | Curate inputs on the connected side, pass the verified transfer gate | CRC-provable (simulated) |
| Build, Python lane | Build with no network, from hashed inputs only, then scan and sign | CRC-provable |
| Admit and deliver | Argo CD syncs by digest, the admission policy checks the signer and CVEs, a Rollouts canary promotes | CRC-provable |
| Observe | Traces and metrics reach Grafana from both services | CRC-provable |
| Close the loop | Re-scan the running digest and confirm the finding is gone | CRC-provable |
| FIPS module active | Confirm the runtime uses the FIPS-validated module and that the Java TLS handshake succeeds under it | Needs a FIPS cluster |
| No bundled crypto in the image | Confirm the image carries no cryptography of its own | Needs a FIPS cluster (the static check that the image is UBI-only is CRC-provable) |

The split and its reasons are explained in [the FIPS chapter]({{ '/docs/11-fips-provable-and-deferred/' | relative_url }}).

## Where the scripts will live

The demo-control scripts will live in the [`demo/` directory of the clavis repository](https://github.com/patterncatalyst/clavis/tree/main/demo), separate from the build and delivery repositories they drive. That directory currently holds only a README that reserves the location. The repository is at [github.com/patterncatalyst/clavis](https://github.com/patterncatalyst/clavis).
