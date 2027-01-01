---
render_with_liquid: false
---

# Slice E plan: policy gate, Renovate running, trims, deck

Drafted 2026-12-31. Owner decisions (2026-12-31): slice E also builds the
merge gate (gap-closure G1 + G2, pulled forward from after r01), and Renovate
runs as a self-hosted GitHub Action. Gap-closure G3 (Renovate running) comes
along with it. G4-G7 (observer, HITL routing, AI edges, key hardening) stay
after r01.

Every sub-slice: branch, live run on CRC where it touches the cluster, review
ask, PR, CI, squash-merge. Decks last.

## Pins (newest stable on 2026-12-31)

| Tool | Version | Where |
| --- | --- | --- |
| conftest | 0.71.1 | CI (checksum-verified download), workstation |
| OPA | 1.23.3 | CI `opa test`, workstation |
| Conforma CLI (`ec`) | v0.10.99 | tool image on the cluster, workstation |
| renovatebot/github-action | v48.0.4 (by commit SHA) | Renovate workflow |

## E1. Policy source: `policy/` in clavis-gitops (G1)

One source for the PR gate and the delivery gate.

- `policy/rego/` (conftest namespaces), each with a `_test.rego` that
  includes a failing case per rule:
  - `images`: every container image in rendered manifests is by digest, from
    an allowed registry (internal registry, registry.access.redhat.com,
    registry.redhat.io), never `:latest`.
  - `containerfile`: every `FROM` (and `ARG` base) is digest-pinned and on the
    approved base list.
  - `uvlock`: every package in `uv.lock` carries hashes (Python lane).
  - `tekton`: Task and Pipeline steps name tool images only through the
    recorded-digest placeholders that `with-tool-images.sh` fills.
  - `cluster`: no privileged containers outside the build namespaces; no
    ClusterRoleBinding outside an allowlist; every clavis namespace has a
    NetworkPolicy.
- `policy/data/approved-bases.yaml`: the approved base images. CI checks it
  against the list the admission VAPs and `verify-image.sh` use, so the three
  cannot drift.
- `policy/ec/`: a pinned Conforma `policy.yaml` with clavis rules only. The
  upstream release bundle targets Konflux pipelines and would fail on ours.
  The rules: the image signature verifies with the Chains key; a SLSA
  provenance exists for the digest; it was built by `clavis-java-build` in
  `clavis` or `clavis-python` in `clavis-highside`; `syft-sbom`, `scan-gate`
  and `emit-image` succeeded; `git-revision` is a 40-hex commit of the
  expected repo.
  This closes the open hole: today Chains signs an image named by any
  TaskRun, and RHACS admission checks the signature, not the provenance.
- CI job in clavis-gitops: `opa test policy/rego`, `conftest verify`, and
  `ec validate` on fixture attestations (offline).

Acceptance: deleting any rule fails its test. `ec validate image` passes on a
digest from the Java pipeline, fails on an image signed by a TaskRun outside
the two pipelines, and fails on an unsigned image (live, CRC).

### E1 as built (2026-12-31)

- The approved list is by **repository**, not digest (`policy/data/clavis.yaml`):
  digests change with every Renovate bump, the repository is the decision.
  Renovate's digest bumps need no policy change. No separate drift check.
- **Dropped:** "every clavis namespace has a NetworkPolicy". Only
  `clavis-highside` and `clavis-observability` have them today; adding them to
  the build and delivery namespaces is its own change (after r01).
- Tekton steps that take the image from a parameter are checked through the
  parameter's default; a Pipeline passing an `*-image` parameter is checked too.
- Conforma rules are clavis-only (`policy/ec/rules/provenance.rego`, package
  `clavis_provenance`): provenance present for this digest, built by a known
  lane into its repository, every task in the lane's namespace (Tekton Results
  annotation), gated tasks ran the lane's Tasks and succeeded, the gate and
  SBOM tasks got this digest, Java built its repository at a commit SHA.
- Found live: admission (`clavis-pipelinerun-identity`) already refuses
  `clavis-*` PipelineRuns outside the build namespaces. The gap is still
  real: a run in any namespace whose owner grants `clavis-apps` pull gets its
  image signed and admitted by RHACS. `verify-provenance-gate.sh` shows it,
  and shows `ec` rejecting it (6 PASS).
- Tests: 42 Rego tests + 14 provenance tests; deleting any deny rule fails a
  test (checked by removing each rule in turn).

### E1 review fixes (2026-12-31)

The dual review found two fail-open bugs, both reproduced before fixing:
the Containerfile rules never fired under `conftest test` (it passes the flat
instruction list, not the nested shape `conftest parse` prints), and manifest
rules skipped `kind: List` items and objects without `metadata.name`. The
owner chose to fix every TRACK item in the same pass.

| Area | Now |
| --- | --- |
| Objects | Rules run per object; `*List` items unwrapped, nested Lists denied; IDs fall back to `generateName*` or `(unnamed)` |
| Images | Containers, steps, sidecars, stepTemplate, image volumes, CatalogSource, StepAction, Shipwright builder, ImageStream `DockerImage` tags, `approved-base-images`, `build-args`; ArgoCD/RolloutManager image overrides denied |
| Tekton params | `$(params.x)` checked at every default and passed value in the document (two levels); unresolvable denied; step image params must end `-image` so cross-file overrides are checked; `output-image` exempt as a push target |
| Containerfile | `FROM`, `COPY --from`, `RUN --mount from=`; global ARGs only, last wins; aliases only from earlier stages |
| Pod security | + capabilities.add (allowlist: SETFCAP on the buildah strategies), hostPath, hostPort, seccomp Unconfined |
| RBAC | Every ClusterRoleBinding and every RoleBinding to cluster-admin/admin/edit/pipelines-scc/scc:* matches binding, role and subjects; SCC-granting Roles allowlisted; wildcard Roles denied |
| uv.lock | Only registry sources from `https://pypi.org/simple` (plus the project itself) |
| Provenance | `create-buildrun` gated for Java; namespace check documented as defense in depth; 3 admission probes added to the live script (9 PASS) |
| Tooling | check.sh skips `*_test.rego`; `policy/tests/run.sh` fixtures per parser; install-tools for Linux/macOS x86_64/arm64; CI read-only token, checkout pinned by SHA (v7.0.1), CODEOWNERS for `policy/` and `.github/` |

Counts after round 1: 100 Rego tests, 15 provenance tests; deleting any one
of 36 deny rules fails a test.

### E1 rounds 2 to 5 and merge (2027-01-01)

Four more dual reviews. Round 2 moved to allowlists (kinds, roles, bindings,
build-args, exact pins for AppProject, TektonConfig, namespaces and
subscriptions); round 3 fixed everything found; round 4 fixed our own bugs and
moved the rest to the "Known limits" table in `policy/README.md`; a final
secops check of the fix delta found no BLOCK. Owner rule: further security
items go to Known limits in the README, not the tutorial, and are not fixed.

Added since round 1: `check-repo.sh` (every manifest, Containerfile and
`uv.lock` in a repo, tracked or untracked, less `.policy-ignore`, which may
not cover protected paths), Argo CD Application source pins, Shipwright
source/output/dockerfile pins, `uv.lock` hash and file-host checks, a 98%
coverage threshold in CI, and CODEOWNERS over every manifest directory.

Final counts: 197 Rego tests, 17 provenance tests, coverage 99.8% / 100%,
mutation 83/83 deny rules killed. CI caught one SIGPIPE (`| head -1` under
pipefail in install-tools), fixed before merge.

Merged as clavis-gitops #15 (767b8f6). Ruleset `main` then changed: required
checks `ci-ok` and `policy-ok`, code-owner review required, admin role may
bypass in pull-request mode so the owner can merge their own PRs.

## E2. PR gate `policy-ok` in three repos (G2)

- A `policy-ok` job in clavis-gitops, clavis-java and clavis-python. It runs
  conftest at the pinned version with the policy pulled from clavis-gitops at
  a pinned commit (Renovate bumps that ref).
  - clavis-gitops: rendered kustomize output of every directory (tool-image
    placeholders filled from the offline fixture), plus `tools/*/Containerfile`.
  - lanes: `Containerfile`, `uv.lock` (Python), and `tekton/` and `deploy/`.
- `ci-ok` needs `policy-ok`, so the existing required check covers it; no
  ruleset edit.
- Proof: a throwaway PR in each repo that swaps a base to a tag is blocked
  with the Rego message. The PR is then closed.

## E3. Delivery gate with Conforma (cluster)

Goal: Argo CD cannot sync a digest unless `ec validate` passes, so
provenance is checked on the delivery path, not just signatures at
admission.

- `tools/ec/Containerfile`: the `ec` release binary, checksum-verified, on
  ubi-minimal. Built by `build-tools.sh` and recorded by digest like syft.
- Tool-image provenance (tracked fix): Chains signs the `tools-builder`
  BuildRuns, so the `ec` image itself passes signed-only admission.
- Spike first, then decide:
  1. **PreSync hook** in each lane's `deploy/`: a Job runs `ec validate
     image`, and kustomize `replacements` copy the Deployment's image (set by
     the Application's `kustomize.images`) into the Job's argument. Check in
     the spike that `replacements` sees the overridden image, and that the
     Job may run in `clavis-apps` under the existing VAPs.
  2. **Fallback if (1) fails:** a validation step that runs before the
     promotion commit, in demos 05/06 and module 13, plus a CI check in
     clavis-gitops that the promoted digest has a matching verification
     record. This is weaker, because nothing on the cluster stops a commit
     that skipped it. The page would say so.
- Proof (live): a digest signed by a TaskRun outside the two pipelines is
  admitted by RHACS (signature valid) but stopped by the gate. The real
  pipeline digest syncs.

## E4. Renovate running (G3)

- A `.github/workflows/renovate.yml` in each repo: pinned
  `renovatebot/github-action`, weekday schedule plus `workflow_dispatch`,
  `RENOVATE_REPOSITORIES` set to the repo itself, onboarding off (the config
  exists).
- Token: a fine-grained PAT limited to the four repos (contents, pull
  requests, issues read/write). The owner creates it and stores it with
  `gh secret set RENOVATE_TOKEN -R patterncatalyst/<repo>`. It never goes
  through the agent.
- Config gaps:
  - `:tag@digest` hints in the clavis-python Containerfile.
  - Regex managers for the `tools/*/Containerfile` version ARGs. A
    `postUpgradeTasks` script refreshes the paired SHA-256 from the release
    checksum file, allowed by `allowedPostUpgradeCommands` (self-hosted only).
  - The conftest policy ref and the tool pins in the workflows.
  - `uv` lock maintenance.
- Automerge stays off (G5 routing is after r01).
- The air gap: Renovate runs only on the connected side. The high side gets
  its updates as merged PRs in the next signed bundle (module 12 and 16 say
  so).
- Proof: at least one real Renovate PR per lane that passes `policy-ok`, the
  pipeline gate and signing without hand edits.

## E5. Modules and docs

- **New module "Policy at the PR"**, after module 4 or between 10 and 11
  (decide from the live run): conftest locally, the blocked PR, the Rego
  message, the fix.
- **Module 13:** the Conforma gate on the sync, and the provenance test from
  E3.
- **Module 12/16:** Renovate on the low side only; updates cross in the
  bundle.
- **Tracked fixes:** the module 16 constraint table's chapter numbers; the
  RHACS gate remediation text (it now names a running Renovate); the bare
  "## Diagram" headings on pages 12 and 15-19 renamed to name the figure.
- **Demos:** demo-04 adds the gate on the rogue-pipeline image; demo-05
  shows the Conforma verdict on promotion. Rerun end to end, then refresh
  the pages and timings.

## E6. Concept trims, pages 15-19

The pages run 1,350 to 1,850 words today. Trim to what a reader needs next
to the modules: cut repetition of module content, keep the trade-offs and
the CRC-versus-FIPS boundary. No hard word target.

## E7. Deck (last)

Rebuild `presentation/clavis-r01.0.pptx` so the demo section and the status
match what ran: walkthrough run, measured timings, the policy gate, Renovate
running. Remove the "not run" notes and the stale "curated mirror" wording.

## Order and dependencies

E1 → E2 → E4 (needs the token early) → E3 (spike, then build; needs
tool-image signing) → E5 → E6 → E7.

## Open questions for the owner

1. Where the new module goes: after module 4 or between modules 10 and 11.
   Default: decide from the live run.
2. The E3 fallback is accepted only with the owner's OK, since it is advisory
   rather than enforced.
3. The Renovate token: one fine-grained PAT for the four repos, or a GitHub
   App. Default: the PAT; an App is the stronger choice if this grows.
