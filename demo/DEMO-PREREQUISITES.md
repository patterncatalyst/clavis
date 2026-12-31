# Demo Prerequisites

The clavis walkthrough runs on one OpenShift Local node. `check-prereqs.sh`
checks the tools below and the cluster.

## Host

| Resource | Minimum | Notes |
|---|---|---|
| CPU | 12 vCPU | Builds, the scanner, GitOps and observability share one node |
| RAM | 32 GB for CRC | StackRox Central and Scanner are the largest consumers |
| Disk | 100 GB at least; more is better | Registry, package mirror and image layers. The recorded run used a 100 GB disk at 88 GB; each build adds image layers |

You need a Red Hat pull secret from the OpenShift Local download page. Pass it
to `crc start` when prompted. Keep the file out of the repo.

Tools on the PATH: `crc`, `oc`, `tkn`, `cosign`, `oras`, `roxctl`, the
`oc argo rollouts` plugin (`kubectl-argo-rollouts`), `skopeo`, `buildah`,
`podman`, `uv`, `jq`, `git`, `openssl`, `curl`, `python3`. The scripts target
bash on Linux; they use GNU `sed -i` and `date -d`.

## Pinned operators

`clavis-gitops/bootstrap/install-operators.sh` installs each operator from a
Subscription with Manual approval and a `startingCSV`, and approves only the
named InstallPlan.

| Operator | Pin |
|---|---|
| OpenShift GitOps (Argo CD, Argo Rollouts) | `openshift-gitops-operator.v1.23.1` |
| OpenShift Pipelines (Tekton, Chains, Shipwright) | `openshift-pipelines-operator-rh.v1.25.0` |
| Red Hat build of OpenTelemetry | `opentelemetry-operator.v0.158.0-202612181007` |
| Red Hat Advanced Cluster Security | `rhacs-operator.v5.0.2` (roxctl must match Central) |

## Secrets

Step 1 creates every Secret on the cluster through a pipe, so no value is
written to disk or shown. It prints names only.

| Secret | Holds | Created by |
|---|---|---|
| `signing-secrets` in `openshift-pipelines` | the Chains ECDSA P-256 key (`x509.pem`, `cosign.pub`) | `infrastructure/signing-key.sh` |
| `stackrox-roxctl-token` in each build namespace | a Central API token with the Continuous Integration role | `stackrox/bootstrap.sh` |
| `clavis-registry-auth` in each build namespace | short-lived registry tokens for the build and SBOM tasks | `infrastructure/registry-auth.sh`, refreshed by every step 1 run |
| `grafana-proxy-session` in `clavis-observability` | the OAuth proxy's cookie secret | `observability/grafana-proxy-session.sh` |

Step 3 creates the transfer signing key on your workstation, in
`$CLAVIS_HOME/transfer-key` (or `CLAVIS_TRANSFER_KEY_DIR`), if it is not there:
the private key file is mode 0600, as on a real low side, where it would live
in an HSM or KMS instead.

## Offline vulnerability data

Download the scanner vulnerability bundle on a connected host and write its
SHA-256 beside it, then set `CLAVIS_VULN_BUNDLE` to the zip. Step 1 loads it
through `stackrox/bootstrap.sh` whenever the variable is set, so setting it
again loads a newer bundle. With the variable unset, step 1 keeps the bundle
already loaded and shows its checksum; on a cluster with none it stops and
asks for the variable.

## What CRC cannot prove

CRC does not run with `fips: true`. The signing, scan gate, admission,
delivery, air-gap build and remediation loop are provable on CRC. Two
confirmations are not: that the FIPS module is active on the node, and that
Java completes TLS 1.3 under FIPS. They are deferred to a real FIPS cluster.
Step 6 prints the node's `fips_enabled` (0 on CRC) and the command that would
prove the TLS check on a FIPS cluster.
