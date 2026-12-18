---
title: "Demo 06: Observe and close the loop"
demo_number: "06"
status: "CRC-provable"
fips_partial: true
runtime: "Grafana / OpenTelemetry / Renovate / StackRox"
time: "~30 min"
demo_script: "demo-06-observe-close.sh"
run_command: "./demo-06-observe-close.sh"
cluster_required: true
prev_url: "/demos/demo-05-deliver-canary/"
prev_title: "Demo 05: Deliver and canary rollout"
---

The last step shows both services reporting to Grafana, then follows one CVE from detection to a clean re-scan. It ends with two FIPS checks that a CRC node cannot prove.

<div class="callout">
  <p class="callout__title">Not yet run, needs a live cluster</p>
  <p>This step runs on OpenShift Local (CRC 5), which is not yet stood up. The script and narration are written and reviewed; the captured output lands once the cluster is up. The commands below have not been run end to end yet.</p>
</div>

## What the script does

1. `oc port-forward svc/grafana 3000:3000` and a request loop against both services. Traces and metrics from clavis-java and clavis-python appear in Grafana.
2. `roxctl image scan --image <image>@<digest>`. Reports the introduced CVE on the running digest.
3. A Renovate-style version bump commit in the service repository, which triggers the pipeline.
4. `tkn pipeline start` for the lane, then Argo CD syncs the new digest.
5. `roxctl image scan` on the new digest. The finding is gone.
6. `oc get` the commit and sync timestamps to compute the time from detection to a clean re-scan.
7. Static check that the image is UBI-only: `skopeo inspect` and `syft <image>` list no crypto library outside the base image.
8. **Needs a FIPS cluster.** `cat /proc/sys/crypto/fips_enabled` in the pod shows `1`, and the Java service completes a TLS 1.3 handshake with `jdk.tls.namedGroups` excluding X25519MLKEM768.
9. **Needs a FIPS cluster.** Confirm the image bundles no cryptography of its own and that the runtime resolves to the FIPS-validated module.

## What to watch

- Both services show traces and metrics in the same Grafana.
- The re-scan after the bump reports no finding, and the new digest is the one Argo CD runs.
- The elapsed time from detection to the clean digest is the MTTR for this loop.
- Steps 8 and 9 print as deferred on CRC rather than passing.

## CRC-provable vs needs a FIPS cluster

Steps 1 to 7 are CRC-provable. Steps 8 and 9 need a FIPS-enabled cluster: the module check and the TLS 1.3 handshake under FIPS. CRC cannot be installed with `fips: true`, so those two confirmations wait for a real FIPS cluster. The split is explained in [the FIPS chapter]({{ '/docs/11-fips-provable-and-deferred/' | relative_url }}).

## Reference

- [Chapter 11: FIPS, provable and deferred]({{ '/docs/11-fips-provable-and-deferred/' | relative_url }})
- [Chapter 16: Observability]({{ '/docs/16-observability/' | relative_url }})
- [Chapter 17: The walkthrough]({{ '/docs/17-the-walkthrough/' | relative_url }})
- [Demo script](https://github.com/{{ site.github_username }}/{{ site.github_repo }}/tree/main/demo)
