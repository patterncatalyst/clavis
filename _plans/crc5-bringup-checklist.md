# CRC 5 bring-up checklist (deferred review findings)

**Resolved 2026-12-31.** The demo scripts were rebuilt from the verified module
commands and run end to end with `run-all.sh` on CRC 4.22.14 (709 s). Each item
below is handled: operators via `install-operators.sh`; `oc` resolved in
`lib.sh`; no `crc config set` on a running VM; cosign/oras via the registry
route; transfer via `make-bundle.sh`/`ingest-bundle.sh`/`publish.sh` with a
tamper-then-reject step; offline bundle checksum in `stackrox/bootstrap.sh`;
Chains config from `infrastructure/tektonconfig.yaml`; egress proved by
`verify-airgap.sh`; delivery via `clavis-delivery` Argo CD (no `argocd --core`,
no `--watch`, revert instead of undo); roxctl via the `rox` wrapper (CA +
token in env only); Sensor restart after `crc start`; SHA guards
(`valid_sha`); no `curl -sk`. Kept below for the record.

Cluster-dependent findings from the dual review (secops + devops) of the
walkthrough demo. These need a live CRC 5 cluster to verify, so they are fixed
during bring-up, not blind-edited now. The cluster-independent findings were
fixed before merge.

## Must fix while standing up CRC 5 (would fail on first contact)

- **Operator install / Manual approval** (devops 2, secops T3): `oc apply -k` +
  `oc wait ...=AtLatestKnown` will hang if Subscriptions are Manual, and only
  watches `openshift-operators`. GitOps/ACS install into their own namespaces.
  Add an approve-only-the-named-InstallPlan loop and assert pinned CSVs reach
  `Succeeded`, or point to clavis-gitops and name the path.
- **oc-env across subprocesses** (devops 12): `run-all.sh` runs each step as a
  subprocess, so `eval "$(crc oc-env)"` in step 1 does not put `oc` on PATH for
  later steps; `require_crc` then fails. Resolve once in `lib.sh` or add
  `$HOME/.crc/bin` to PATH.
- **crc config needs stop** (devops 12): `crc config set cpus/memory/disk-size`
  on a running VM needs `crc stop` first; the PRESENTER-GUIDE assumes CRC is
  already running. Reconcile.
- **tkn workspaces** (devops 4): DONE 2026-12-22. demo-03 binds `sbom`
  (`clavis-python/tekton/sbom-pvc.yaml`) and `registry-auth`;
  `clavis-registry-auth` comes from clavis-gitops `infrastructure/registry-auth.sh`.
- **In-cluster registry hostname** (devops 8): `cosign verify` / `oras discover`
  run on the workstation against `image-registry.openshift-image-registry.svc:5000`,
  which does not resolve off-cluster. Use the registry route with `oc registry
  login`, or run via `oc debug`/a pod.
- **oc rsync target** (devops 5): `oc rsync bundle/ deploy/pypi-mirror:/data`
  needs a pod name, not `deploy/<name>`, and rsync/tar in the container. Resolve
  the pod with `oc get pod -l ... -o name`, or use `oc cp`.
- **argocd --core** (devops 9): needs the kube context namespace set to the Argo
  CD namespace. `oc argo rollouts get --watch` never exits (kills `run-all`).
  `abort` then `undo` is one operation too many. Delivery base is a Deployment,
  not a Rollout, so `deploy/clavis-java` vs a Rollout must be reconciled.
- **roxctl against CRC** (devops 10): `roxctl image check` needs
  `--insecure-skip-tls-verify` for CRC's self-signed Central and a token via
  `ROX_API_TOKEN`. Confirm whether `roxctl policy export` exists and prefer a
  scripted policies-API check over a console step.
- **Transfer gate stub + bundle** (devops 3, secops T3): `verify-bundle.sh`
  requires `<bundle-dir> <public-key.pem>` (two args) and is a stub using
  `sha256sum` (not on stock macOS). No step creates `bundle/`. Add a bundle-build
  step (download wheels, checksum, openssl sign) and a tamper-then-reject demo.
- **Offline vuln DB integrity** (secops T4): the scanner DB zip crosses the gap
  with no checksum/signature; `scanner upload-db` has no endpoint/auth. Record a
  SHA-256 on the low side and verify before upload; auth via `ROX_API_TOKEN`,
  never `-p` in argv.
- **Chains configuration** (devops 1): no step configures Tekton Chains
  (`transparency.enabled=false`, OCI storage, signer). Add the config step or
  name where clavis-gitops does it.
- **Egress for air-gap claim** (secops T3): nothing blocks egress, so
  "public index unreachable" is unproven. Apply a deny-egress NetworkPolicy and
  show it blocking `curl pypi.org`, or reword to "installs only from the mirror".
- **idempotent namespaces** (devops 12): `oc new-project` fails AlreadyExists on
  re-run; use `oc get project X || oc new-project X`.

## After `crc start` on an existing cluster (seen 2026-12-28)
- Sensor caches a registry TLS failure from boot ("tls check skipped due to
  previous TLS check errors") and every internal-registry scan fails. Fix:
  `oc rollout restart deploy/sensor -n stackrox`, wait for it, re-run
  `stackrox/verify-stackrox.sh`. Add to demo-01 (or verify-stackrox.sh) as a
  pre-flight.
- Re-run `infrastructure/registry-auth.sh` (7-day tokens).

## Verify on first run
- `tkn ... --showlog` exit-code propagation: DONE 2026-12-22. tkn 0.31.1 has no
  `--exit-with-pipelinerun-error`; demos label each run and read its status
  (`expect_run_succeeded`, `expect_gate_failure` in demo/lib.sh).
- Pinned-SHA enforcement for `CLAVIS_*_SHA` (regex guard), and pinning the
  sibling-repo checkouts before verify/apply (both lanes clone default branch).
- Finalize demo timings (pages vs PRESENTER-GUIDE 19-min budget) once measured.
- Record MTTR from the real fix-commit-to-clean-scan interval.

## Secret handling to teach on first run (secops N1-N4)
- Show `read -rs ROX_API_TOKEN` / `bw-get-secret` pattern, `unset` afterward,
  `HISTCONTROL=ignorespace`.
- Replace `curl -sk` (demo-06) with `curl --cacert ... --tlsv1.3` or
  `openssl s_client -tls1_3 -brief`.
