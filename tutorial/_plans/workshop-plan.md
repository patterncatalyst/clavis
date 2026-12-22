---
title: "Workshop plan: task-driven hands-on track"
render_with_liquid: false
---

# Workshop plan — task-driven, step-by-step hands-on track

## Why

The clavis tutorial has conceptual chapters (the "why") and a 6-step `/demos/`
walkthrough. This plan adds a **task-driven Workshop**: tracks of small modules a
consumer steps through on their own CRC, modelled on the pedagogy of a
trusted-software-supply-chain lab but fully de-identified and public
(PatternCatalyst, OpenShift Local / CRC — not a vendor lab).

Decision (owner): **Workshop + keep concepts.** Add the Workshop as the hands-on
spine; keep the conceptual chapters as the reference the modules link to; fold
the current `/demos/` walkthrough into the Workshop.

Branding: standard `lgtm-tutorial` layout, **PatternCatalyst amber** accent, no
Red Hat lab chrome.

## New lgtm-tutorial variant: "workshop mode"

A reusable workshop content type (new collection `_modules`, layout `module`,
tracks index) so the format can be reused across projects. Each module has a
fixed spine:

- **Goal** — one sentence: what the consumer will have done by the end.
- **Prerequisites** — prior modules, tools, cluster state.
- **Steps** — numbered, each a real command (copy-paste) with expected output.
- **Verify** — an independent check that proves the step worked (not just "no error").
- **What you proved** — the supply-chain property this module establishes.
- **Next** — link to the next module; links back to the concept chapter for the "why".

Nav: Tracks -> Modules (two-level), progress-oriented. Keep the six standard
nav items plus a Workshop entry.

## Track 0 — Set up your workstation and cluster (REQUIRED, owner request)

A real "acquire the tooling" section: where to get each piece, where to install
it, and how to verify. House install convention: downloaded CLIs go in
`~/.local/bin` (on PATH).

- **OpenShift Local (CRC)** — download from the Red Hat console
  (console.redhat.com/openshift/create/local), the free Red Hat pull secret,
  `crc setup`, sizing (`crc config set cpus/memory/disk-size`), `crc start`,
  `crc oc-env`. Note the one-time `setcap` that `crc setup` applies.
- **oc / kubectl** — from the cluster's `oc` or the mirror; verify `oc version`.
- **tkn** (Tekton CLI) — pin to the Pipelines operator; verify `tkn version`.
- **argocd** — from the Argo CD release; verify `argocd version --client`.
- **cosign** — from the sigstore release; verify `cosign version`.
- **oras** — from the ORAS release; verify `oras version`.
- **roxctl** — MUST match StackRox Central (download from Central once up, or the
  RHACS mirror at the matched version); verify `roxctl version` equals Central.
- **uv** — the Python env/dependency manager; verify `uv --version`.
- **kustomize**, **syft**, **helm** — verify each `--version`.
- A `check-prereqs` step that prints OK/MISSING for every tool and the cluster.

This supersedes `demo/DEMO-PREREQUISITES.md` (which becomes a pointer to Track 0).

## Tracks 1-7 (mapped to clavis, de-identified)

1. **Mirror & verify the base images** — pin UBI 10.3 bases by digest; mirror
   into the in-cluster registry; verify digest integrity. (Concept: ch03 survey.)
2. **Curate & pin remediated dependencies** — low-side Maven through an internal
   proxy; high-side `uv.lock` fully hashed. Map an advisory's fixed version to a
   pin. (Concept: air-gap / remediation chapters.)
3. **Golden-path source** — record the exact base digest and remediated
   dependency versions in each build's `FROM` / lockfile.
4. **Hermetic build** — forbid external fetches, prefetch for offline build,
   deny-egress NetworkPolicy, build the image, inspect its SBOM (Syft).
5. **Sign & gate** — **key-based** cosign via Tekton Chains (no Fulcio/Rekor),
   the scan-gate (roxctl, fail-closed), admission by the public key. (Concepts:
   ch09 scan gate, ch10 signing design.)
6. **Deliver by digest** — Argo CD syncs digest-pinned manifests; Argo Rollouts
   canary promote and rollback. (Concept: ch15.)
7. **Evidence & close the loop** — record the SBOM, review the scan result,
   introduce a CVE, remediate, rebuild, re-scan clean; measure MTTR. (Concept:
   ch16, ch18.)

## Feeding the modules from the live run

Every module's Steps/Verify are filled with **real captured output** from the
live run on CRC (see `clavis-gitops/_plans/r01-delivery-plan.md`). Nothing is
asserted that was not run. Verification footers state the cluster the run was
captured on.

## Fidelity caveat

The first live run is captured on CRC **OpenShift 4.22.14 / K8s 1.35 / classic
OLM** (cached bundle), while the project pins target 5.0.0 / 1.36 / OLM v1.
Module footers say "verified on CRC 4.22.14"; the operator-install module notes
that 5.0.0 uses OLM v1 ClusterCatalogs and `:v5.0` channels instead of classic
Subscriptions.

## Build order

1. Scaffold the workshop variant in `lgtm-tutorial` (collection, layout, nav, CSS).
2. Author Track 0 (setup/tooling) — no cluster needed.
3. As each delivery-layer phase lands live, author its track with captured output.
4. Fold `/demos/` into the matching modules; keep the concept chapters linked.
