---
title: "AI-assisted remediation"
order: 21
part: In the field and productized paths
description: "Add an AI proposer to the remediation loop without giving it authority: git holds the rules and the evidence, the policy engine decides, and GitOps records every outcome."
duration: 30 minutes
---

## Learning objectives

By the end of this chapter you can:

- State the division of authority: AI proposes, the policy engine disposes, GitOps records
- Explain why the same policy-as-code runs at build, at merge, and at admission
- Place the AI at the three edges of the pipeline and keep it out of every gate
- Design the human-in-the-loop step as a pull request approval
- Describe how the observe-then-update loop closes and who owns proof of a fix

## Diagram

{% include excalidraw.html file="ai-remediation-overlay" alt="AI remediation overlay: the AI proposes changes at the edges, the policy engine runs gates at build, merge, and admission, and GitOps records each outcome, with one human review step" caption="Figure 21.1: AI proposes, the policy engine disposes, GitOps records" %}

## Why this matters

A remediation program faces a steady stream of findings, and most of the work
before the fix is reading: which findings matter, what the fix is, what else it
touches. A model can do that reading quickly. It cannot be trusted to decide,
because its output varies and its reasoning is not auditable. This chapter is a
design, not an implementation. It shows how to take the model's speed without
taking its variance into the parts of the loop that must be deterministic. The
scan gate, signing, and delivery chapters already built are the parts it rides
on.

## The principle

Git is both the retrieval corpus and the rule authority. The AI proposes. The
policy engine disposes. GitOps records. The model is a proposer and a triager.
It is never an actor and never an enforcer. Everything it suggests enters the
same deterministic, audited loop that a human change enters, so it inherits the
same gates and the same audit trail. The non-deterministic part sits behind a
boundary that deterministic code controls.

## Ground the model in git

Before the model proposes anything, it reads declared artifacts from the
repository.

- **Rules.** Policy-as-code: Enterprise Contract or OPA Rego policy, an exported
  RHACS policy, scan-gate thresholds. Retrieve these exactly, by reading the
  files. Do not semantic-search a rule, because a near match to a rule is not the
  rule.
- **State.** Current manifests and pinned digests, the SBOM of the affected
  image, and the latest scan results.
- **Memory.** Prior VEX waivers, open exceptions, and the decision history for
  the component.

Use exact retrieval for anything that governs a decision: rules, digests, SBOMs.
Reserve fuzzy retrieval for large unstructured text such as advisory prose and
past tickets, where a near match is useful and an error is cheap to catch.

Advisory text, ticket bodies, and upstream changelogs are untrusted input.
Anyone who can write to them can embed instructions aimed at the model. The
design holds because the model cannot act: a manipulated proposal still has to
pass the same gates. Keep it that way. Give the model read access to the
retrieval corpus and write access only to a branch, never to credentials,
signing keys, or the cluster.

## Consistency, not determinism

A language model will not give identical output every time, so the goal is
consistent outcomes, and the design buys that with five controls:

- **Typed output.** The model returns a schema-constrained record, not prose.
- **Pinned model and prompt.** Version both like a digest, so a change is
  deliberate and reviewable.
- **Low sampling variance** where the model exposes it, plus a self-consistency
  vote for high-stakes decisions.
- **Cited fields.** Each field names its source: the CVE identifier, the
  advisory, the policy clause. A field with no backing is rejected.
- **Deterministic re-check.** The real policy engine re-evaluates the retrieved
  rules against the proposal. If the engine and the model disagree, the engine
  wins.

With the same inputs, the same pinned model and prompt, and the same retrieved
rules, the gated outcome is the same.

## Rules run three times

The policy the model retrieved to ground itself is the policy that judges its
proposal. It runs in three places on the same files:

1. **Build.** The scan gate stops a vulnerable image before it is announced for
   signing.
2. **Merge.** Enterprise Contract, OPA, or `conftest` evaluates the pull request
   and its provenance against the policy.
3. **Admission.** RHACS checks signers and findings when the cluster admits the
   workload.

The model never enforces. Running the rules three times closes the gap between
what the model believed and what the cluster accepts.

## The human step

Human review lives in the GitOps surface and needs no extra system. The pieces:

- **Pull request approval.** Branch protection requires at least one approval.
- **Policy-routed review.** Low model confidence, a crypto-bearing dependency,
  high severity, or a new VEX statement routes to a human. Everything else
  auto-merges after green checks.
- **Exception approval with expiry.** A waiver is a commit with an enforced
  expiry date, so it cannot quietly become permanent.
- **Promotion gate.** A Rollouts manual promote or a dev-to-prod gate stays
  available as a second pause.

The AI briefs the reviewer with the diff, the rule verdicts and their evidence,
a recommendation, and a draft VEX statement. It never approves its own proposal,
and a human approval is itself a commit, so it lands in the same audit trail.

If review outgrows pull request approval, into long-parked, multi-step, timed,
cross-entity waits, that is the point to reach for a dedicated step engine.
Until then, the pull request is enough.

## Observe, then update

RHACS with Scanner V4 is the continuous sensor. It re-matches running and
declared digests against the vulnerability feed. The model is the triager: it
correlates reachability and fixability, weighs exploitability signals such as
EPSS and the KEV catalog, estimates blast radius from the GitOps and deployed
state, and deduplicates against prior VEX. It emits a typed, prioritized
"requires remediation" record and proposes the fix for the right plane: a Maven
or PyPI version bump for the dependency plane, a base-image rebase for the OS
plane.

That proposal becomes a pull request, passes the gates, gets its human step if
policy routes it there, and then runs the existing rebuild, rescan, resign, and
redeploy path. The loop closes when the re-scan shows the running digest clean.
The model never declares a CVE fixed. The re-scan does. Track time to
remediate, from first observation to a clean re-scan, and split it by OS plane
and dependency plane so the slow half is visible.

## The GitOps step overlay

Nothing in the overlay adds a gate. Each piece attaches to a step that already
exists.

| Step | What happens | AI | Rules | Human | Observe |
|---|---|---|---|---|---|
| 0 Foundations | The gitops repository holds manifests, policy-as-code, and the signing identity | none | Source of truth | none | none |
| 1 Observe | RHACS re-matches digests against the feed, or a source change fires | Triage into a prioritized record | none | none | Sensor |
| 2 Propose | Renovate or the AI opens a typed, cited pull request | Proposer | none | none | none |
| 3 Build gate | Build from UBI, SBOM, scan gate, emit after the gate, sign | none | Gate one: scan | none | none |
| 4 Change policy gate | Policy re-evaluates the proposal and its provenance | Target of a deterministic re-check | Gate two: merge | none | none |
| 5 Human review | Policy routes auto-merge or a person; approval is a commit | Brief only, never self-approve | Routing rule | The human step | none |
| 6 Promote | The signed, scanned digest is written to the gitops repository | none | none | none | none |
| 7 Deliver | Argo reconciles, a Rollouts canary runs, RHACS admits | none | Gate three: admission | Optional manual promote | none |
| 8 Observe again | Re-scan the new running digest and record time to remediate | none | none | none | Closes the loop |

Read the table by columns. Rules appear at steps 3, 4, and 7, the three
executions of one policy. The AI column is populated only at steps 1, 2, and 5,
the edges. The human column has one required entry. Observation wraps the
one-way inner pipeline at steps 1 and 8.

## The boundary

The scanner owns detection. The policy engine owns enforcement. The re-scan owns
proof of a fix. The model owns triage, prioritization, and a proposed update.
Keep rules out of the model and the model out of enforcement. If a design review
finds a rule encoded only in a prompt, or a gate that waits on a model's
judgment, move that logic back into the policy files.

<div class="callout">
  <p class="callout__title">Design only</p>
  <p>The deterministic gates this layer rides on are built in earlier chapters.
  The AI triage and proposal layer is a design that has not been implemented or
  run in this tutorial.</p>
</div>

## What you learned

- Authority splits cleanly: the model proposes, the policy engine disposes, and GitOps records.
- One policy-as-code set runs at build, merge, and admission, and the model reads those same files.
- The model appears only at the edges: triage, proposal, and reviewer briefing.
- Human review is a pull request approval, routed by policy, with expiry on every exception.
- The loop closes on a clean re-scan of the running digest, never on a model's statement.

## For deeper coverage

- The Open Policy Agent and `conftest` documentation for expressing and testing policy as code.
- The VEX specifications (CycloneDX VEX and OpenVEX) for recording exploitability statements with expiry.
- The EPSS and CISA KEV documentation for exploitability signals.
- Red Hat Advanced Cluster Security documentation on policy export and Scanner V4.
- Anthropic's documentation on structured outputs, for schema-constrained model responses.

---

*Verification status: <span class="status status--unverified">unverified</span>.
This chapter is design and documentation only and is not backed by a cluster
run. The triage and proposal layer is not implemented. The claims to confirm
when it is built are that the engine overrides the model on disagreement and
that no gate depends on model output.*
