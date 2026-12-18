# Demo

Demo-control scripts that drive the clavis walkthrough across the build and
delivery repos: `clavis-java` (connected side), `clavis-python` (air-gapped
side) and `clavis-gitops` (delivery). They live here, apart from those repos,
so the demo narrative stays out of the build and delivery code.

## Status

Nothing here has been run end to end. The cluster steps need OpenShift Local
(CRC 5), which is not yet stood up. Without a cluster, each script stops at
`require_crc` with a clear message. Run any script or the driver with
`--explain` to read the full narration and the exact commands without
executing anything.

The gitops paths the scripts apply (`operators`, `infrastructure`,
`argocd/application.yaml`) follow the intended layout of `clavis-gitops` and
need checking against that repo when the cluster run happens.

## The six steps

| Step | Script | What it shows |
|---|---|---|
| 1 | `demo-01-bootstrap.sh` | Start CRC, install pinned operators, namespaces, registry, mirror and object store, the cosign key and `stackrox-roxctl-token` Secrets, the offline StackRox vulnerability database |
| 2 | `demo-02-build-sign-java.sh` | Run the `clavis-java-build` pipeline, watch create, await, SBOM, scan gate, emit and Chains signing, verify the signature and SBOM on the gated digest |
| 3 | `demo-03-airgap-python.sh` | Curate hashed inputs, pass the verified transfer gate, build `clavis-python` with `--no-index --require-hashes`, then gate, emit and sign. The transfer is simulated on one node |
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
proof labels).
