---
title: "Demo 04: Scan and admission gate"
demo_number: "04"
status: "CRC-provable"
runtime: "RHACS 5.0.2 / roxctl / admission controller"
time: "under 10 s"
demo_script: "demo-04-scan-gate.sh"
run_command: "./demo-04-scan-gate.sh"
cluster_required: true
prev_url: "/demos/demo-03-airgap-python/"
prev_title: "Demo 03: Air-gap transfer and Python build"
next_url: "/demos/demo-05-deliver-canary/"
next_title: "Demo 05: Deliver and canary rollout"
---

Two gates stand between a build and a running pod. The scan gate fails an image with a fixable Important or Critical CVE before any digest is reported. Admission in `clavis-apps` refuses any image the Chains key did not sign. This step shows each gate refuse what it should and admit what it should.

## What the script does

| Step | Commands | Result |
|---|---|---|
| 1 | `oc get securitypolicy -n stackrox` | Both clavis policies accepted by Central and enforced; the script stops if the build gate is not armed |
| 2 | `oc import-image` of a 2022 UBI image, `roxctl image check` | The check fails on the clavis policy; the image stream is deleted on exit |
| 3 | `oc create deployment --dry-run=server` with an unsigned UBI image | RHACS admission denies it |
| 4 | the same dry run with the newest signed digest | Admitted |

The admission checks are server-side dry runs: admission decides exactly as for a real create, and nothing is left behind.

## Captured output

```text
Step 1: Confirm the gate is armed
NAME                            STAGES     ENFORCE                       ACCEPTED
clavis-fixable-cve-build-gate   [BUILD]    [FAIL_BUILD_ENFORCEMENT]      True
clavis-trusted-signer           [DEPLOY]   [SCALE_TO_ZERO_ENFORCEMENT]   True

Step 2: Check an image with fixable CVEs
imagestream.image.openshift.io/gate-probe imported
ERROR:	failed policies found: 2 policies violated that are failing the check
ERROR:	Policy "Fixable Severity at least Important"
ERROR:	Policy "clavis: fixable Important or Critical CVE"
ERROR:	checking image failed: failed policies found: 2 policies violated that are failing the check

Step 3: Deploy an image the Chains key did not sign
error: failed to create deployment: admission webhook "policyeval.stackrox.io" denied the request:
Policy: clavis: image not signed by the Chains key
    - Container 'ubi-minimal' image signature is not verified by the specified signature integration(s).

Step 4: Deploy the signed digest
deployment.apps/signed-probe created (server dry run)
```

## What to watch

- An empty Central passes every image, which is why step 1 checks the policies before step 2 trusts the result.
- The check names the clavis policy; a failure for any other reason stops the script instead of counting as a gate.
- The denial names the policy and says the signature did not verify.

## CRC-provable vs needs a FIPS cluster

All of this step is CRC-provable. Both gates are policy behavior and do not depend on the node's crypto mode.

## Reference

- [The scan gate]({{ '/docs/scan-gate/' | relative_url }})
- [Enforce signed-only admission]({{ '/docs/signed-only-admission/' | relative_url }})
- [Demo script](https://github.com/{{ site.github_username }}/{{ site.github_repo }}/tree/main/demo)
