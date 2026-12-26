# Demo

Demo-control scripts that drive the clavis walkthrough across the build and
delivery repos: `clavis-java` (connected side), `clavis-python` (air-gapped
side) and `clavis-gitops` (delivery). They live here, apart from those repos,
so the demo narrative stays out of the build and delivery code.

## Status

The scripts have not been run end to end. The tutorial modules cover the same
ground step by step, and modules 3 to 11 were run on OpenShift Local 4.22.14;
`../_plans/crc5-bringup-checklist.md` lists what the scripts still need before
their first full run. The cluster steps need OpenShift Local. Without a
reachable cluster, each script stops at `require_crc` with a clear message.
Run any script or the driver with `--explain` to read the full narration and
the exact commands without executing anything.

Steps 3 and 5 depend on work still in progress: the transfer gate in
clavis-python is a stub (`transfer/verify-bundle.sh` checks a signed checksum
manifest; the bundle tooling around it is not built yet), and the Argo CD
Application that step 5 applies (`clavis-gitops/argocd/application.yaml`) does
not exist yet.

## The six steps

| Step | Script | What it shows |
|---|---|---|
| 1 | `demo-01-bootstrap.sh` | Start CRC, install pinned operators, namespaces, registry and package mirror, the tool images, the Chains signing key and `stackrox-roxctl-token` Secrets, the offline StackRox vulnerability database |
| 2 | `demo-02-build-sign-java.sh` | Run the `clavis-java-build` pipeline, watch create, await, SBOM, scan gate, emit and Chains signing, verify the signature and SBOM on the gated digest |
| 3 | `demo-03-airgap-python.sh` | Curate hashed inputs, pass the transfer gate, build `clavis-python` with `--no-index --require-hashes`, then gate, emit and sign. The transfer is simulated on one node |
| 4 | `demo-04-scan-gate.sh` | A fixable-CVE image fails the roxctl build gate; an unsigned image is refused at admission by the Trusted image signers policy |
| 5 | `demo-05-deliver-canary.sh` | Argo CD syncs digest-pinned manifests from `clavis-gitops`; Argo Rollouts promotes and rolls back a canary |
| 6 | `demo-06-observe-close.sh` | Telemetry in Grafana, a CVE introduced, remediated and re-scanned clean with the time to fix, the static no-bundled-crypto check, and the two FIPS-cluster confirmations |

Each script labels its steps `[CRC-provable]` or `[needs a FIPS cluster]`.
CRC cannot run in cluster FIPS mode, so the FIPS module check and Java TLS 1.3
under FIPS are deferred to a real FIPS cluster.

## Running

```bash
./run-all.sh --explain      # read the whole walkthrough, no cluster needed
./run-all.sh                # run all six steps with Enter-to-continue
./run-all.sh --from 3       # resume at step 3
./run-all.sh --only 4       # one step
./run-all.sh --list         # list the steps
```

Each `demo-0N-*.sh` also runs alone and accepts `--explain`. Set
`CLAVIS_HOME` to the directory holding your clones of the three repos
(default `~/Dev`). See `DEMO-PREREQUISITES.md` for sizing, operators and
Secrets. Secret values come from your own shell; the scripts never read them
from the repo.

`lib.sh` holds the shared helpers (banner, step, pause, `require_crc`, the
proof labels). `PRESENTER-GUIDE.md` maps the talk and the demo steps to the
deck's slides.
