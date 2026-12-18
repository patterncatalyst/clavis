---
title: "Demo 04: Scan and admission gate"
demo_number: "04"
status: "CRC-provable"
runtime: "StackRox 5.0.2 / roxctl / admission controller"
time: "~15 min"
demo_script: "demo-04-scan-gate.sh"
run_command: "./demo-04-scan-gate.sh"
cluster_required: true
prev_url: "/demos/demo-03-airgap-python/"
prev_title: "Demo 03: Air-gap transfer and Python build"
next_url: "/demos/demo-05-deliver-canary/"
next_title: "Demo 05: Deliver and canary rollout"
---

Two controls stop a bad image. The build gate rejects a fixable CVE before signing, and the admission controller rejects an unsigned image at deploy time.

<div class="callout">
  <p class="callout__title">Not yet run, needs a live cluster</p>
  <p>This step runs on OpenShift Local (CRC 5), which is not yet stood up. The script and narration are written and reviewed; the captured output lands once the cluster is up. The commands below have not been run end to end yet.</p>
</div>

## What the script does

1. `roxctl image check --image <image>@<digest>` on a clean image. Exits 0.
2. The same command on an image with a fixable critical CVE. Exits non-zero and the pipeline stops before `emit-image`.
3. List the enforced policies in Central (Platform Configuration, Policy Management). Confirms a build-stage fixable-CVE policy is set to fail the build.
4. `oc run unsigned --image=<registry>/unsigned:test`. Tries to deploy an image Chains never signed.
5. `oc get events` in the namespace. Shows the admission denial from the Trusted image signers policy.
6. `oc run signed --image=<image>@<digest>`. The signed, gated image is admitted.

## What to watch

- The negative test fails closed: a gate that passes the CVE image means no enforced policy exists.
- The denial message names the Trusted image signers policy.
- The signed digest runs and the unsigned one does not.

## CRC-provable vs needs a FIPS cluster

All of this step is CRC-provable.

## Reference

- [Chapter 9: The scan gate]({{ '/docs/09-the-scan-gate/' | relative_url }})
- [Chapter 14: StackRox policy and admission]({{ '/docs/14-stackrox-policy-and-admission/' | relative_url }})
- [Demo script](https://github.com/{{ site.github_username }}/{{ site.github_repo }}/tree/main/demo)
