---
title: "r00 tutorial build contract"
order: 0
---

# clavis tutorial — r00 build contract

> Superseded 2026-12-22 by `workshop-plan.md` (hands-on modules, new order
> and `/docs/<slug>/` URLs). The file names and URLs below are the r00 layout.

Internal iteration plan and the shared contract every content executor follows.
`output: false` — not published. Do not put reader-facing prose here.

## Goal (this iteration)

Scaffold the clavis tutorial site: the Jekyll skeleton (done), real chapters for
built material, stub chapters for deferred Band-2 delivery and the live demo, the
four documentation-only sections, the examples collection, and one uniform
diagram set. The presentation deck and the demo-control scripts are NOT in this
iteration.

## Hard conventions (every executor)

- **Chapter front-matter:** `title`, `order` (int), `part` (MUST equal a Part's
  `part_name` below, exactly), `description` (quote the whole value if it has a
  colon), optional `duration`. Layout is applied automatically; do not set it.
- **Required chapter sections** (depth standard — READ
  the `lgtm-tutorial` skill's chapter template):
  Learning objectives → Diagram → Why this matters → concept / "How it works" →
  What you learned → For deeper coverage, then the italic *Verification status*
  footer. Write-now chapters meet the depth standard (walk the real code/manifest,
  explain the why). Stub chapters are the exception (see below).
- **Examples live in SEPARATE repos**, not `tutorial/examples/`. Where the
  template says "the code is in `examples/NN-name/`", instead link the relevant
  build repo: `https://github.com/patterncatalyst/clavis-java`,
  `.../clavis-python`, `.../clavis-gitops`. Reference specific files by path.
- **Internal links** use Liquid `relative_url` (e.g.
  `{% raw %}{{ '/docs/10-signing-design/' | relative_url }}{% endraw %}`).
- **Voice** (lgtm-professional-voice): no em-dash, no rule-of-three, no
  "seamless/leverage/robust/delve/in today's world", no meta-narration, no
  self-reference. Get to the point, show the code/manifest, state the trade-off.
- **Confidentiality (PUBLIC repo):** no customer names, no program/project
  codenames, and do NOT leak internal build
  jargon into reader prose — never write plan step or risk labels. Describe
  the thing, not the plan's label for it.
- **Honesty:** mark each claim CRC-provable vs needs-FIPS-cluster where relevant.
  Use a callout for deferred/needs-cluster material.

## Parts (`_parts/NN-slug.md` — front-matter: `order`, `part_name`, `title`, `blurb`)

| file | order | part_name (exact) | title |
|---|---|---|---|
| `_parts/00-orientation.md` | 0 | `Orientation` | Orientation |
| `_parts/01-foundations.md` | 1 | `Foundations` | Foundations |
| `_parts/02-java-lane.md` | 2 | `The connected Java lane` | The connected Java lane |
| `_parts/03-python-lane.md` | 3 | `The air-gapped Python lane` | The air-gapped Python lane |
| `_parts/04-integrity.md` | 4 | `Supply-chain integrity` | Supply-chain integrity |
| `_parts/05-delivery.md` | 5 | `Delivery on the cluster` | Delivery on the cluster |
| `_parts/06-walkthrough.md` | 6 | `The walkthrough demo` | The walkthrough demo |
| `_parts/07-field.md` | 7 | `In the field and productized paths` | In the field and productized paths |

## Chapters (`_docs/NN-slug.md`)

| file | order | part | state | figure to embed | draws from |
|---|---|---|---|---|---|
| `00-outline.md` | 0 | Orientation | write | (none — it is the TOC) | this contract, clavis/README.md |
| `01-the-remediation-loop.md` | 1 | Orientation | write | `remediation-loop`, `four-repos` | clavis/README.md, plan Approach |
| `02-what-runs-where.md` | 2 | Orientation | write | `crc-vs-fips-split` | clavis/README.md "What runs where" |
| `03-survey-and-pins.md` | 3 | Foundations | write | `four-repos` | clavis-java/docs/SURVEY.md, clavis-python/docs/SURVEY.md |
| `04-quarkus-service-and-ubi-image.md` | 4 | The connected Java lane | write | `multistage-build` | clavis-java/README.md, src/, Containerfile |
| `05-shipwright-and-tekton-java.md` | 5 | The connected Java lane | write | `java-pipeline-flow` | clavis-java/shipwright/*, tekton/pipeline.yaml, tekton/tasks/*, tekton/README.md |
| `06-fastapi-service-and-airgap-crypto.md` | 6 | The air-gapped Python lane | write | `multistage-build` | clavis-python/README.md, src/clavis_python/, Containerfile |
| `07-building-with-no-network.md` | 7 | The air-gapped Python lane | write | `airgap-transfer-gate` | clavis-python/docs/AIR-GAP.md, build-inputs/*, transfer/* |
| `08-sbom-with-syft.md` | 8 | Supply-chain integrity | write | `java-pipeline-flow` | clavis-java/tekton/tasks/syft-sbom.yaml, tekton/README.md |
| `09-the-scan-gate.md` | 9 | Supply-chain integrity | write | `java-pipeline-flow` | clavis-java/tekton/tasks/scan-gate.yaml, tekton/README.md ("gate depends on Central enforcement") |
| `10-signing-design.md` | 10 | Supply-chain integrity | write | `emit-after-gate-chains` | clavis-java/tekton/README.md "Why a separate emit task", tasks/emit-image.yaml |
| `11-fips-provable-and-deferred.md` | 11 | Supply-chain integrity | write | `crc-vs-fips-split` | clavis-python/docs/FIPS.md (if present), clavis-java jdk.tls.namedGroups note |
| `12-crc-bootstrap-and-operators.md` | 12 | Delivery on the cluster | stub | (none) | — |
| `13-chains-signing-live.md` | 13 | Delivery on the cluster | stub | (none) | — |
| `14-stackrox-policy-and-admission.md` | 14 | Delivery on the cluster | stub | (none) | — |
| `15-argocd-and-rollouts.md` | 15 | Delivery on the cluster | stub | (none) | — |
| `16-observability.md` | 16 | Delivery on the cluster | stub | (none) | — |
| `17-the-walkthrough.md` | 17 | The walkthrough demo | stub | (none) | clavis/demo/README.md |
| `18-where-clavis-applies.md` | 18 | In the field and productized paths | write (doc-only) | `remediation-loop` | generic archetype (NO customer names) |
| `19-hummingbird.md` | 19 | In the field and productized paths | write (doc-only) | `multistage-build` | hummingbird angle: multi-stage, layers, choosing over UBI, gotchas, FIPS caveat |
| `20-the-productized-path-rhtap.md` | 20 | In the field and productized paths | write (doc-only) | `productized-swap` | RHTAP/Konflux/Enterprise Contract/Trusted Artifact Signer; verify names |
| `21-ai-assisted-remediation.md` | 21 | In the field and productized paths | write (doc-only) | `ai-remediation-overlay` | propose/dispose/record; rules 3x; AI at edges |

### Stub chapters (12–17)

Each stub is: front-matter (as above) + a Learning-objectives-style "What this
chapter will cover" bullet list + a callout banner marking it deferred and
needs-a-cluster, and (for 17) a pointer to the future `../demo/` scripts. Use:

```markdown
<div class="callout">
  <p class="callout__title">Not yet written — needs a live cluster</p>
  <p>This chapter covers delivery that runs on OpenShift Local (CRC 5), which is
  not yet stood up. The build and signing chapters it depends on are complete;
  this one ships once the cluster run is captured.</p>
</div>
```

## Figures (`assets/diagrams/<name>.svg` + `<name>.excalidraw`)

Generated with the `lgtm-jekyll` skill's `generate_diagram.py`
(spec: bands/nodes/edges/notes; `emit()` writes both files). Set
`generate_diagram.OUT = "assets/diagrams"`. Required set:

| name | content |
|---|---|
| `remediation-loop` | the closed loop: CVE found in running image → remediate in Java (low) → carry across air gap → Python (high) build → sign → scan-gate → deliver (Argo) → observe → loop closes when re-scan is clean |
| `four-repos` | the four repos and the two trust boundaries (low-side clavis-java, air-gap, high-side clavis-python, shared clavis-gitops, umbrella clavis) |
| `crc-vs-fips-split` | two columns: CRC-provable (build/sign/scan/deliver/observe) vs needs-FIPS-cluster (FIPS module active, Java handshake, CMVP no-bundled-crypto) |
| `multistage-build` | multi-stage container build: build stage on UBI (compiles crypto from source) → minimal runtime stage; smaller attack surface |
| `java-pipeline-flow` | create-buildrun → await-buildrun (BUILT_REPO/BUILT_SHA) → syft-sbom → scan-gate (roxctl) → emit-image (IMAGE_URL/IMAGE_DIGEST) → Chains signs |
| `airgap-transfer-gate` | low-side curate (mirror, hashed lock) → verified transfer gate (checksum+sig) → high-side build (--no-index --require-hashes) |
| `emit-after-gate-chains` | why emit after the gate: Chains type-hints by HasSuffix IMAGE_URL/IMAGE_DIGEST; await emits BUILT_REPO/BUILT_SHA (not matched); only post-gate emit-image emits IMAGE_*; a failed gate is never signed |
| `productized-swap` | hand-rolled → productized: StackRox→RHACS, Shipwright→OpenShift Builds, key cosign→Trusted Artifact Signer (RHTAP/Konflux/Enterprise Contract) |
| `ai-remediation-overlay` | AI proposes / policy engine disposes / GitOps records; rules run at build, merge, admission; AI only at the edges; HITL one step |

Embed snippet (in each chapter's `## Diagram` section):

```markdown
{% raw %}{% include excalidraw.html file="remediation-loop" alt="…describe the figure…" caption="Figure 1.1: The remediation loop" %}{% endraw %}
```

## Validation (Step 6, run by the validator)

`cd tutorial && bundle exec jekyll build --baseurl ""` exits 0; every chapter
`part` matches a `part_name`; nav lists 8 Parts and 22 chapters; every stub has
the banner; every write-now chapter embeds an existing figure; voice scan clean;
no customer/program names or leaked S#/Band jargon in `_docs/`.
