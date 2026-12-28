---
render_with_liquid: false
---

# Gap-closure plan: the original 8-step GitOps overlay

Drafted 2026-12-28. Source: the comparison of clavis against the original
overlay (Step 0 Foundations through Step 8 Observe and close; rules run three
times; AI only at the edges; one HITL step; observe/update wraps the loop).

Runs **after** the current r01 plan (slice C review/merge, slice D, demo run,
slice E, tracked fixes, polish). Slice D already covers steps 6, 7 and 8, so
this plan covers what slice D does not: steps 0, 1, 2, 4, 5 and the AI edges.
The "conftest/EC merge gate" item added to slice E on 2026-12-28 moves here
(G2).

## Status after slice C

| Step | State | Closed by |
| --- | --- | --- |
| 0 Foundations | Built, no policy-as-code files, key is an in-cluster Secret | G1, G7 |
| 1 Observe | Sensor + offline DB live; nothing acts on findings | G4 |
| 2 Propose | Renovate configured, never ran; AI proposer design only | G3, G6 |
| 3 Build gate | Built and run, both lanes (Java modules 6-9, Python module 12, merged 2026-12-28) | done |
| 4 Change policy gate | Not built | G1, G2 |
| 5 HITL | Cluster-side RBAC + break-glass only | G5, G6 |
| 6 Promote | Not built | slice D |
| 7 Deliver | Admission live; Argo/Rollouts not built | slice D |
| 8 Observe and close | Module 14 stub | slice D |

## Principles kept from the original

- Rules run three times with the **same policy source**: at the PR (G2), at
  build (scan gate, existing) and at admission (RHACS, existing). G1 makes the
  shared source real.
- AI sits at the edges only (triage in step 1, proposal in step 2, brief in
  step 5). It never merges, never signs, never bypasses a gate. Every AI
  output is a PR or a comment that the deterministic gates then judge.
- Open source, pinned, no vendor cloud services, CRC-provable first.

## G1. Policy-as-code source (step 0)

New `policy/` tree in clavis-gitops, one source for the PR and build gates.

- `policy/rego/` Rego rules, tested with `opa test` (and `conftest verify`):
  - images referenced by digest only, from the approved base list;
  - Containerfile bases are digest-pinned and on the approved list
    (same list the base-image gate and VAPs use, generated, not copied);
  - uv.lock fully hashed; no `--no-binary` drift for cryptography/cffi;
  - Tekton Tasks/Pipelines reference tool images through the digest record;
  - no `fips`-hostile changes (MD5-for-security patterns already scanned:
    reuse the existing grep rules as Rego data where practical);
  - kustomize output: no privileged pods outside the build namespaces, no
    new ClusterRoleBindings, NetworkPolicy present per namespace.
- Enterprise Contract: adopt **Conforma** (`ec` CLI, the open-source
  Enterprise Contract) with a pinned `policy.yaml` that pulls the upstream
  release policy bundle plus `policy/rego/`. Used to validate the signed
  image + attestations (SLSA provenance from Chains, SBOM present) in G2's
  post-build job and in slice D's promote step.
- Decision to record: export the two RHACS policies to JSON in git
  (`roxctl` policy export) so policy drift shows up in review.

Acceptance: `opa test policy/` and `conftest verify` pass in CI with a
negative test per rule (rule deleted => test fails); `ec validate image`
passes on the module-12 digest and fails on an unsigned digest.

## G2. Change policy gate on every PR (step 4)

- New CI job `policy-ok` in clavis-gitops, clavis-java, clavis-python:
  `conftest test` over the rendered kustomize output and the changed
  Containerfiles/locks, policy pulled from clavis-gitops at a pinned ref
  (conftest `--update` with an OCI or git source).
- Add `policy-ok` to each repo's `main` ruleset as a required summary check.
- Demo: a PR that swaps a base to a tag reference fails `policy-ok` with the
  Rego message; fixed PR passes.
- Module: extend module 4 ("Check the pins") or add a short module between 10
  and 11; decide at authoring time from the live run.

Acceptance: a deliberately bad PR in each repo is blocked by `policy-ok`.

## G3. Renovate running (step 2, deterministic proposer)

Decision first (owner): self-hosted Renovate as a scheduled GitHub Action
(`renovatebot/github-action`, pinned) on the low side. The air-gapped side
never runs Renovate; its updates arrive as merged low-side PRs carried in the
next signed bundle (state this in module 12/16).

- Fix the config gaps already tracked: `:tag@digest` hints in the Python
  Containerfile, regex managers for `tools/*/Containerfile` ARGs and Python
  base digests, `uv` lock maintenance, pinned-digest updates for Tekton task
  images.
- Gate text in the RHACS policy names Renovate; true once this lands.
- Renovate `automerge` stays off until G5 routing exists.

Acceptance: Renovate opens at least one real digest/pin PR per lane on its
own schedule, and that PR passes through `policy-ok`, the pipeline gate and
signing without manual edits.

## G4. Close the observe loop (step 1)

A small `clavis-observer` CronJob in clavis-gitops (UBI-based, pinned):

- queries Central for deployments in clavis-apps whose running digest has a
  fixable CVE at or above the gate severity (roxctl / Central API, read-only
  token from a Secret, same token rotation as today);
- writes a findings record (digest, CVE, fixed-in version, first-seen time);
- opens or updates one GitHub issue per digest+CVE with the `remediation`
  label and triggers Renovate (`repository_dispatch`) for the owning repo.
- first-seen time is the MTTR start for module 14 (slice D measures end).

Air gap: on the high side the record is exported into the next low-side
transfer (reverse direction, signed the same way) rather than calling GitHub.
CRC proves the connected path; the reverse transfer is documented and tested
offline like `test_transfer.sh`.

Acceptance: injecting a known-vulnerable digest into clavis-apps produces an
issue and a Renovate run within one CronJob period; no write access to the
cluster from the observer SA.

## G5. HITL routing and expiring exceptions (step 5)

- **Routing:** conftest classifies each PR (labels via a CI step):
  `auto` = digest/lock-only bump of an already-approved artifact, gates green;
  `review` = anything touching policy/, RBAC, Tasks, the digest record,
  admission, Chains config. CODEOWNERS on those paths; ruleset requires one
  code-owner approval for `review` paths only. Renovate automerge enabled for
  `auto` after the observer loop has run cleanly.
- **Exceptions with expiry:** `policy/exceptions.yaml` (CVE, scope, reason,
  approver, `expires:`). Rego fails `policy-ok` on an expired entry; the scan
  gate reads the same file; RHACS side uses Central's vulnerability exception
  requests with an expiry (verify the 5.0 API supports scoped expiry before
  relying on it; otherwise policy exclusions generated from the file).
- Break-glass annotation stays the cluster-side override; its use opens an
  issue (observer) so it is reviewed after the fact.

Acceptance: an expired exception blocks a PR; a `review`-path PR cannot merge
without the code owner; an `auto` Renovate PR merges itself after gates.

## G6. AI at the edges (steps 1, 2, 5)

Optional track, design from chapter 19 turned into code. Model-agnostic
interface; default local open model (Ollama on the workstation or CRC
platform tier) so no vendor cloud is required.

- **Triage (1):** summarise an observer issue: affected packages, fixed-in
  versions, reachability hints from the SBOM. Posted as an issue comment.
- **Proposer (2):** for findings Renovate cannot fix (transitive pin, code
  change), open a draft PR grounded in git (lock + Containerfile + SBOM as
  context). Draft only; G2/G5 judge it like any PR.
- **Brief (5):** PR comment with SBOM delta and scan delta computed
  deterministically, plus a short AI summary for the reviewer.
- Lightwell as a third proposal source stays in Appendix A design; no
  implementation in the public repos.

Acceptance: each AI output is a comment or draft PR only; removing the AI job
leaves every gate and merge path working.

## G7. Signing identity hardening (step 0, optional)

Key-based signing stays (requirement). Options to evaluate: keep the
in-cluster Secret with rotation runbook, or move the key to an open-source KMS
(OpenBao Transit via cosign's `hashivault://` provider; verify compatibility
before choosing). FIPS note: key algorithm and module must be FIPS-approved
on a real FIPS cluster (deferred list, module 15).

## Order and slicing

| Slice | Contents | Depends on |
| --- | --- | --- |
| F1 | G1 + G2 (policy source, PR gate, module) | r01 done |
| F2 | G3 (Renovate running) | F1 (policy-ok judges its PRs) |
| F3 | G4 (observer loop) | slice D (Argo delivery, MTTR) |
| F4 | G5 (routing, exceptions) | F1-F3 |
| F5 | G6 (AI edges), optional | F3, F4 |
| F6 | G7, optional | none |

Each slice: branch, live CRC run, module from real output, READMEs, deck
status, review ask, PR, squash-merge. Update chapter 19's overlay table and
"Design only" callout as each step becomes built.

## Open decisions for the owner

1. Renovate host: GitHub Action on schedule (recommended) or cluster CronJob.
2. Conforma (EC) in scope, or conftest alone for the PR gate.
3. Code-owner approval requirement on `review` paths (changes the solo
   zero-approval ruleset).
4. G6 AI track in or out, and the default model runtime.
5. G7 KMS evaluation in or out.
