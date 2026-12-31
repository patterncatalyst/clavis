---
title: "Demo 06: Observe and close the loop"
demo_number: "06"
status: "CRC-provable"
fips_partial: true
runtime: "OpenTelemetry / Grafana Tempo / RHACS / Argo Rollouts"
time: "~5-7 min"
demo_script: "demo-06-observe-close.sh"
run_command: "./demo-06-observe-close.sh"
cluster_required: true
prev_url: "/demos/demo-05-deliver-canary/"
prev_title: "Demo 05: Deliver and canary rollout"
---

The last step runs the whole remediation loop once. A commit adds `commons-text` 1.9, which has CVE-2022-42889 (Critical, fixed in 1.10.0), and the scan gate stops it. The next commit moves to 1.15.0; that build goes through the canary while Tempo shows the requests each pod served, and after the promotion the digest the pods run is re-scanned. The finding closes when that scan is clean, and the script prints how long it took. It ends with the checks a CRC node cannot prove.

The two commits are on the `reference/cve-loop` branch of `clavis-java`, which is never merged. Like demo 05, the promotion is a commit in your `clavis-gitops` clone.

## What the script does

| Step | Commands | Result |
|---|---|---|
| 1 | requests to both lanes, a TraceQL metrics query through the Grafana OAuth proxy | Trace counts per service |
| 2 | `tkn pipeline start` on the vulnerable commit | The gate fails on CVE-2022-42889; no digest is reported |
| 3 | `tkn pipeline start` on the fix | A gated, signed digest; the clock starts with this build |
| 4 | promotion commit, wait for the pause, 20 requests, TraceQL count per pod | The canary pod serves its share of the requests |
| 5 | promote, wait for the old pod to go, `roxctl image scan` and `image check` on the running image ID | No fixable findings; the loop time |
| 6 | `oc debug node -- cat /proc/sys/crypto/fips_enabled` | `0`: FIPS mode is off on this node |

## Captured output

Abridged; names, digests and counts differ:

```text
Step 1: Traces from both lanes
Grafana: https://grafana-clavis-observability.apps-crc.testing
clavis-java 5
clavis-python 5

Step 2: Build a commit with a Critical CVE
commit 018bd89a49cf2ae4480c93a4b5d1b3200b206ec8
  OK: scan-gate failed on 'clavis: fixable Important or Critical CVE' and emit-image was skipped (PipelineRun clavis-java-build-run-qbvpw)
Fixable CVE-2022-42889 (CVSS 9.8) (severity Critical) found in component 'org.apache.commons:commons-text' (version 1.9), resolved by version 1.10.0
[scan-gate : image-check] ERROR:	Policy "Fixable Severity at least Important"
[scan-gate : image-check] ERROR:	Policy "clavis: fixable Important or Critical CVE"

Step 3: Build the fix
commit 9d4e59f6e3172eb1e3f162eca2802c506ea112db
  OK: the fixed build succeeded (PipelineRun clavis-java-build-run-qbwbf)
[scan-gate : image-check] (TOTAL: 1, LOW: 1, MEDIUM: 0, HIGH: 0, CRITICAL: 0)
[emit-image : emit] emitted image-registry.openshift-image-registry.svc:5000/clavis/clavis-java@sha256:d380cd7403843ce29f0ed8ac2e62a1c51e0bbd551ec9434e85f9d08249463d4b

Step 4: Promote through the canary, watch it in Tempo
rollout.argoproj.io/clavis-java condition met
clavis-java-584b888b77-9vq54 10
clavis-java-77845dc44b-gvl5r 10
canary hash 77845dc44b

Step 5: Promote, re-scan what is running, stop the clock
rollout 'clavis-java' promoted
Progressing - old replicas are pending termination
Healthy
pod/clavis-java-584b888b77-9vq54 condition met
image-registry.openshift-image-registry.svc:5000/clavis/clavis-java@sha256:d380cd7403843ce29f0ed8ac2e62a1c51e0bbd551ec9434e85f9d08249463d4b
components scanned: 47
fixable Important or Critical: 0
CVE-2022-42889 findings: 0
image check passed
fix build to clean    2m37s
failure to clean      2m38s

Step 6: What needs a FIPS cluster
0
  0 means the kernel's FIPS mode is off on this node. On a FIPS cluster the same command prints 1, and then:
  $ oc exec deploy/clavis-java -n clavis-apps -- curl -s localhost:8080/tls-selftest    # TLS 1.3 handshake with FIPS-approved groups
```

## What to watch

- The vulnerable run has no `IMAGE_DIGEST`, so Chains signed nothing and there was nothing to promote.
- At the pause, the pod named with the canary hash served its share of the 20 requests, each one a trace in Tempo.
- The re-scan reads the image ID from the running pods, after the old pod is gone, so it scans the image the pods run.
- The loop time leaves out the time spent at the presenter's prompts, so it is mostly the fix build. It varied from about 2 to 5 minutes across runs on one node; in a team, the time from failure to a reviewed fix comes on top.

## CRC-provable vs needs a FIPS cluster

| Check | On CRC |
|---|---|
| Traces, the gate failure, the fix through the canary, the re-scan and the loop time | Provable |
| The node's FIPS mode | Shows `0`: CRC cannot be installed with `fips: true` |
| Java TLS 1.3 with FIPS-approved groups under the FIPS provider | Deferred to a FIPS cluster; the command is printed, not run |

## Reference

- [Observe and close the loop]({{ '/docs/observe-and-close/' | relative_url }})
- [FIPS: provable and deferred]({{ '/docs/fips-provable-and-deferred/' | relative_url }})
- [Demo script](https://github.com/{{ site.github_username }}/{{ site.github_repo }}/tree/main/demo)
