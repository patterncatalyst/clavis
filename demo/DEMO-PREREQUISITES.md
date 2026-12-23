# Demo Prerequisites

The clavis walkthrough runs on one OpenShift Local node. It has not
been run end to end yet; this page lists what the run needs.

## Host

| Resource | Minimum | Notes |
|---|---|---|
| CPU | 12 vCPU | Builds, the scanner, GitOps and observability share one node |
| RAM | 32 GB for CRC | StackRox Central and Scanner are the largest consumers |
| Disk | 200 GB | Registry, package mirror, object store and image layers |

You need a Red Hat pull secret from the OpenShift Local download page. Pass it
to `crc start` when prompted. Keep the file out of the repo.

Tools on the PATH: `crc`, `oc`, `tkn`, `cosign`, `oras`, `roxctl`, `argocd`,
the `oc argo rollouts` plugin, `uv`, `podman`, `git`. The scripts target bash
on Linux and macOS.

## Pinned operators

Each operator installs from a Subscription with Manual approval and a
`startingCSV`. Only the named InstallPlan is approved.

| Operator | Pin |
|---|---|
| OpenShift Pipelines (Tekton, Chains) | from the survey pins in the tutorial |
| Shipwright Builds | v0.20.0 conventions |
| Red Hat Advanced Cluster Security (StackRox) | 5.0.2 (roxctl must match Central) |
| OpenShift GitOps (Argo CD) | from the survey pins |
| Argo Rollouts | from the survey pins |

The tutorial chapter on pins lists exact CSV names. Do not substitute newer
versions without updating the survey.

## Secrets to provision

Create these from your own shell. Never paste a value into a chat or commit
one.

| Secret | Holds | Used by |
|---|---|---|
| `signing-secrets` | ECDSA key from `infrastructure/signing-key.sh` (`x509.pem`, `cosign.pub`), in the Chains namespace (`openshift-pipelines`), not `clavis` | Tekton Chains (key-based signing, no Rekor, no Fulcio) |
| `stackrox-roxctl-token` (key `token`) | Central API token with image-check permission | the `scan-gate` task |
| registry credentials (`config.json`) | push and pull access to the internal registry | build and SBOM tasks |

Key custody: deny `get` and `list` on secrets in the Chains namespace to build ServiceAccounts, rotate and revoke the key per policy, and never export `COSIGN_PASSWORD` into shell history.

## Offline vulnerability data

Download the scanner vulnerability bundle on a connected host, then import it
into Central so the high side scores images without network access.

## What CRC cannot prove

CRC does not run with `fips: true`. The signing, scan gate, admission,
delivery, air-gap build and remediation loop are provable on CRC. Two
confirmations are not: that the FIPS module is active on the node, and that
Java completes TLS 1.3 under FIPS. They are deferred to a real FIPS cluster.
The static check that the image bundles no crypto of its own does not need a
FIPS cluster and runs on CRC.
