# Demo

Demo-control scripts that drive the clavis walkthrough across the build and
delivery repos: `clavis-java` (connected side), `clavis-python` (air-gapped
side) and `clavis-gitops` (delivery). They live here, apart from those repos,
so the demo narrative stays out of the build and delivery code.

## Status

The six steps were run end to end with `run-all.sh` on OpenShift Local
4.22.14, on a cluster already bootstrapped with the tutorial modules, in about
12 minutes of script time (two builds in step 6 make it vary by a few
minutes). `run-all.sh` prints each step's time as it finishes. The pages
under the site's Demos section show that run's output. Each step reuses commands the tutorial modules run and verify.

## The six steps

| Step | Script | What it shows | Script time |
|---|---|---|---|
| 1 | `demo-01-bootstrap.sh` | Starts CRC if needed, applies each platform layer (pinned operators, tool images, the high side, the signing key and registry credentials, RHACS offline, observability) and runs its verify script. Already-present layers are applied without change, so it is also the day-of preflight | ~2 min |
| 2 | `demo-02-build-sign-java.sh` | Runs `clavis-java-build` on a pinned commit, follows the digest, verifies the Chains signature and provenance, reads the SBOM | ~2 min |
| 3 | `demo-03-airgap-python.sh` | Builds a signed transfer bundle, shows a tampered copy rejected, ingests and publishes the real one, builds `clavis-python` with no network, verifies the signature | ~3 min |
| 4 | `demo-04-scan-gate.sh` | The build gate fails an image with fixable CVEs; admission refuses an unsigned image and admits the signed digest | under 10 s |
| 5 | `demo-05-deliver-canary.sh` | Promotes the new digest with a commit, checks and promotes the paused canary, then shows admission refuse an unsigned promotion and rolls back with `git revert` | ~30 s |
| 6 | `demo-06-observe-close.sh` | Traces in Tempo, a commit with CVE-2022-42889 stopped at the gate, the fix promoted through the canary with per-pod traces, the running digest re-scanned clean, the loop timed, and the FIPS checks named as deferred | ~5-7 min |

Each script labels its steps `[CRC-provable]` or `[needs a FIPS cluster]`.
CRC cannot run in cluster FIPS mode, so the FIPS module check and Java TLS 1.3
under FIPS are deferred to a real FIPS cluster; step 6 prints the node's
`fips_enabled` (0 on CRC) and the command that would prove the rest.

Steps 5 and 6 promote by committing to your `clavis-gitops` clone, as the
delivery module does. Run them on a branch you can throw away; both stop if
the clone is on `main` or `argocd/` has uncommitted changes.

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

`lib.sh` holds the shared helpers. Each step is a bash function; `act` prints
its commands and then runs it, so what the audience reads is what runs, and
`--explain` prints the same listing without a cluster. `PRESENTER-GUIDE.md` maps the talk and the demo steps to the
deck's slides.
