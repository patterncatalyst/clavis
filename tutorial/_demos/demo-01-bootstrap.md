---
title: "Demo 01: Bring up the platform"
demo_number: "01"
status: "CRC-provable"
runtime: "OpenShift Local / pinned operators / RHACS offline / OpenTelemetry"
time: "~2 min on a bootstrapped cluster"
demo_script: "demo-01-bootstrap.sh"
run_command: "./demo-01-bootstrap.sh"
cluster_required: true
next_url: "/demos/demo-02-build-sign-java/"
next_title: "Demo 02: Build and sign, Java lane"
---

Every later step needs the same base: pinned operators, tool images the cluster built itself, the high side with its egress rules, the Chains signing key, RHACS scanning offline, and the telemetry path. This step applies each layer and runs its verify script. A layer that is already in place is applied again without change, so the same script brings up a new cluster and checks a running one before a talk.

## What the script does

| Step | Commands | Result |
|---|---|---|
| 1 | `crc start` if the VM is stopped | The node is up and `oc` is logged in |
| 2 | `admission-rhacs.yaml`, then `bootstrap/install-operators.sh` | Each operator at its pinned CSV, approved by name |
| 3 | build strategy, `tools/`, `clavis-release-admins`, `build-tools.sh` (only if no digests are recorded), `infrastructure/`, then `verify-tool-images.sh` and `verify-airgap.sh` | Tool images run only by recorded digest; the high side reaches its mirror and nothing outside |
| 4 | `signing-key.sh` (only if no key exists), `registry-auth.sh` | The Chains key and fresh registry credentials, as Secrets |
| 5 | `oc apply -k stackrox/`, `bootstrap.sh` (only if no bundle is loaded), `verify-stackrox.sh` | Central offline, both policies enforced |
| 6 | `oc apply -k observability/`, `grafana-proxy-session.sh`, `verify-observability.sh` | Collector, Grafana behind the OAuth proxy, telemetry from both lanes |

Each verify script prints its PASS count and any line that did not pass.

## Captured output

From a run on a bootstrapped cluster (abridged):

```text
Step 1: OpenShift Local
CRC VM:          Running
OpenShift:       Running (v4.22.14)
Disk Usage:      88.17GB of 106.8GB (Inside the CRC VM)
  OK: Cluster reachable as kubeadmin

Step 2: Pinned operators
==> all pinned operators installed
NAME                                           PHASE
openshift-gitops-operator.v1.23.1              Succeeded
openshift-pipelines-operator-rh.v1.25.0        Succeeded
opentelemetry-operator.v0.158.0-202612181007   Succeeded
rhacs-operator.v5.0.2                          Succeeded

Step 3: Tool images and the high side
  41 objects applied
deployment "pypi-mirror" successfully rolled out
  tool images: 24 checks PASS
  air gap: 17 checks PASS

Step 4: Signing key and registry credentials
cosign.pub x509.pem
secret/clavis-registry-auth in clavis (clavis-registry, expires 2027-01-07T19:29:58Z)
secret/clavis-registry-auth in clavis-highside (clavis-builder, expires 2027-01-07T19:29:58Z)

Step 5: RHACS, offline
bundle sha256 ac43cf497da072d299abd4f4663157371eef10d0b0c5d0c0b24451dd8ac9be6b
  RHACS: 23 checks PASS

Step 6: Observability
  21 objects applied
deployment.apps/lgtm condition met
deployment.apps/grafana-proxy condition met
  observability: 22 checks PASS
```

## What to watch

- Every operator is `Succeeded` at the version the Subscriptions pin.
- The signing Secret lists key names only; no value is printed anywhere.
- All four verify scripts report every check as PASS. A `FAIL` line names the check and what it got.
- After `crc start` on an existing cluster, the script restarts Sensor, which otherwise keeps a registry TLS failure from boot and fails every scan of the internal registry.

## CRC-provable vs needs a FIPS cluster

All of this step is CRC-provable.

## Reference

- [Bootstrap the platform]({{ '/docs/bootstrap-the-platform/' | relative_url }})
- [Observe and close the loop]({{ '/docs/observe-and-close/' | relative_url }}), step 1
- [Demo script](https://github.com/{{ site.github_username }}/{{ site.github_repo }}/tree/main/demo)
