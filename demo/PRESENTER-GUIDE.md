# Presenter Guide
## Clavis: A Closed-Loop Vulnerability Remediation Supply Chain for Regulated, FIPS, and Air-Gapped Environments

**Abstract:** A CVE lands in a base image, and in a regulated shop the fix has to cross a connected build lane, an air gap, a scan gate, signing, admission, and a canary rollout before anyone can say it is done. This talk walks the loop with key-based signing and a scanner that confirms the fixed digest is the one running, then closes with a live run of the whole loop on OpenShift Local.

**Talk length:** 55 minutes core (about 28 minutes of concepts, 19 minutes of live demo, 8 minutes of field, short Lightwell, products and close, plus 5 minutes of Q&A buffer). Fits a 45 minute slot by cutting the demo to the highlighted steps (see "45-minute cut"), and a 75 minute slot with the full Lightwell section.
**Slide count:** 51 slides in `presentation/clavis-r01.0.pptx`; slide numbers below match that deck.
**Demo count:** 1 walkthrough demo, 6 steps, run at the end of the talk.
**Repo:** github.com/patterncatalyst/clavis

> **Timings:** the demo minutes below are measured script time from an end-to-end `run-all.sh` run on OpenShift Local 4.22.14 (about 12 minutes in total), plus time to talk over each step.

---

## Before You Present

### Day-before checklist

- [ ] OpenShift Local is up and sized for the demo (`crc config view`, then `crc status`); confirm CPU, memory, and disk are the sizes the tutorial's bootstrap chapter calls for, and that the `crc-admin` context works
- [ ] Operators installed at their pinned versions: `oc get csv -n openshift-operators` shows four CSVs as Succeeded: OpenShift GitOps (with Rollouts), OpenShift Pipelines (with Chains and Shipwright), the Red Hat build of OpenTelemetry, and RHACS
- [ ] Offline StackRox vulnerability database loaded; confirm the scanner reports a database timestamp and does not try to reach the network
- [ ] The Chains signing key exists (`oc get secret signing-secrets -n openshift-pipelines` holds `cosign.pub` and `x509.pem`) and so does the scan gate's token (`oc get secret stackrox-roxctl-token -n clavis`); check names only, never print values
- [ ] Run `./run-all.sh --explain` from `demo/` end to end; read each step's CRC-provable or needs-FIPS-cluster label and confirm it matches the table in this guide
- [ ] Run `./demo-01-bootstrap.sh` the day before and again an hour before: it re-applies every layer, refreshes the registry credentials, and runs the four verify scripts (tool images 24, air gap 17, RHACS 23, observability 22 checks); every line must be PASS
- [ ] Do one full dry run of steps 01 to 06 on a throwaway `clavis-gitops` branch (steps 05 and 06 commit promotions there), and check the disk (`crc status`): each build adds image layers
- [ ] Confirm `registry.access.redhat.com` and GitHub are reachable from the workstation and the cluster: step 03 builds the bundle from the public index and registry, and the Java pipeline clones from GitHub
- [ ] Confirm the Argo CD UI, the ACS console, and Grafana all load through their Routes
- [ ] Close all non-essential browser tabs and apps; disable Slack and email notifications
- [ ] Set screen resolution to 1920x1080 minimum; bump terminal font to 18pt
- [ ] Decide which cut you are running (55 minute or 45 minute) and mark the skipped waits

### What to have open before you start

```
Terminal 1: demo/ directory (for ./run-all.sh and the per-step scripts)
Terminal 2: spare, logged in to the CRC cluster (for live oc / tkn / roxctl commands)
Browser tab 1: slides (presenter view)
Browser tab 2: Argo CD UI of the clavis instance in clavis-delivery (application tree for the delivery step)
Browser tab 3: ACS / StackRox console (violations, policy, and the re-scan result)
Browser tab 4: Grafana (traces and metrics for the observe step)
Browser tab 5: github.com/patterncatalyst/clavis (for the QR code reference)
```

### CRC-provable vs needs-a-FIPS-cluster

Every step of the walkthrough runs on a single CRC node except two confirmations. Say this early, so the audience hears it as a design fact and not as a hedge at the end.

| Confirmation | Provable on CRC? | Why |
|---|---|---|
| Build, sign, scan, gate, admit, deliver, canary, observe, re-scan | Yes | These are pipeline and policy behaviors; none depend on the node's crypto mode |
| Static check that the image is UBI-only | Yes | It inspects the Containerfile and image content (`clavis-java/scripts/verify-image.sh`); the walkthrough does not run it |
| FIPS module active, and Java TLS 1.3 handshake succeeds under it | No | CRC cannot be installed with `fips: true`; FIPS mode is set at install time and cannot be switched on afterward |
| No bundled cryptography in the image (runtime confirmation) | No | The runtime check is only meaningful on a FIPS cluster where the platform module is the one in use |

How to narrate it when step 06 reaches these:

> "These two checks need a cluster installed in FIPS mode, and CRC cannot be. So I am not going to claim them. The script prints them as deferred, with the exact command you would run on a FIPS cluster. Everything else you just watched is real, on a real cluster."

Do not show a green check for either one. The script labels them needs-FIPS-cluster; keep that label on screen. The tutorial's FIPS chapter lays out the provable-versus-deferred split, so point readers there.

### Known audience reactions to prepare for

- "Why key-based cosign and not keyless?" → Keyless signing needs Fulcio for the certificate and Rekor for the transparency log, and both need network reach. An air-gapped environment has neither. A key you hold, with the public half used by admission policy, needs no network at all. The trade-off is that you own key custody and rotation.
- "How is this air-gapped if it is one CRC node?" → The transfer is simulated on one node, and the demo says so. The part that is real is the gate: the transfer step verifies hashes and signatures before anything enters the low-network lane, and the Python build then runs with no network access from hashed inputs only. One node changes where the boundary sits, not what the boundary checks.
- "Does CRC prove FIPS?" → No. CRC cannot be installed with `fips: true`, so the FIPS-module and no-bundled-crypto confirmations are deferred to a FIPS cluster and labeled that way in the script. CRC proves the pipeline, the signing, the gate, and the delivery.
- "Why emit the image only after the gate?" → Tekton Chains signs what the pipeline emits. If the image is emitted before the scan gate, an ungated digest gets signed and the signature looks like approval. Emitting only after the gate means every digest this pipeline signs has already passed. Chains signs an image named by any run on the cluster, though, so verification also checks the signed provenance, which names the pipeline and shows the gate succeeded.
- "Why re-scan the running digest instead of trusting the build scan?" → The build scan is a point in time. The loop is closed when the scanner looks at the digest that is actually running and confirms the finding is gone, using the same database the gate used.
- "Does this replace our existing pipeline?" → It is a reference for the pattern. Hummingbird images and the productized Red Hat path are covered in the Field section; point to them instead of promising a drop-in.
- "Do we need Lightwell for this to work?" → No. When upstream ships a fix on a line you can take, Renovate and the plain loop are enough. Lightwell covers the case where the only upstream fix is on a line you cannot move to, and the remediated build goes through the same gates.
- "What if the cluster is too small to hold it all?" → The demo runs phase by phase so a single node never holds every component at once. Say which phase you are in.

---

## Talk Structure: 55-Minute Core

The concept sections follow the tutorial's arc. The live demo is the closing act and runs the six steps in order. The Lightwell section runs short in the core talk; the full section is the 75-minute version below.

```
Slides 1-5:    Opening, agenda, the remediation loop    (5 min)   Part: Orientation
Slides 6-7:    Foundations: versions and pins          (3 min)   Part: Foundations
Slides 8-10:   The connected Java lane                 (5 min)   Part: Java lane
Slides 11-12:  The air-gapped Python lane              (5 min)   Part: Python lane
Slides 13-16:  Supply-chain integrity and signing      (6 min)   Part: Integrity
Slides 17-18:  Delivery on the cluster                 (3 min)   Part: Delivery
Slides 19-20:  Demo setup: the six steps and labels    (1 min)
────────────────────────────────────────────────────────────────
Concept subtotal: 28 min

LIVE WALKTHROUGH DEMO (closing act)                    (19 min)
  Step 01  Bring up the platform         slide 21      (2 min; script ~2 min)
  Step 02  Build and sign, Java lane     slide 22      (3 min; script ~2 min)
  Step 03  Air-gap transfer and Python   slide 23      (4 min; script ~3 min)
  Step 04  Scan and admission gate       slide 24      (2 min; script under 10 s)
  Step 05  Deliver and canary rollout    slide 25      (3 min; script ~30 s)
  Step 06  Observe and close the loop    slide 26      (5 min; script ~5-7 min)
────────────────────────────────────────────────────────────────
Slides 27-30:  Where it applies, RHTAP and Konflux, AI (2 min)   Part: In the field
Slides 31-34, 48: Lightwell, short form                (3 min)   Part: Lightwell
Slide 49:      Red Hat products behind each stage      (1 min)
Slides 50-51:  Key takeaways + QR + Q&A                (2 min)
Buffer + Q&A: 5 min
Total: 60 min slot, 55 min of content
```

In the short form, skip slides 35-47 and say the full design is in the Lightwell appendix of the tutorial site.

### 75-minute version

Run the full Lightwell section, slides 31-48 (about 15 minutes), after the field section. Everything else stays as in the core talk.

The waits that need talking over are the builds: one in step 02 (about a minute and a half), the bundle and the high-side build in step 03 (about a minute each), and two builds in step 06 (about two minutes each). Each step's notes below give the talking point for its wait.

### 45-minute cut

Cut the concept sections to about 22 minutes (merge Foundations into the opening, shorten the Java and Python lane sections to one slide each), and run steps 02, 04, 05, and 06 live. Run steps 01 and 03 as `./run-all.sh --explain` output on screen, since cluster bring-up and the transfer are the least visual. Skip the Lightwell section (slides 31-48) and keep slides 49-51.

---

## Section-by-Section Notes

### Opening + the remediation loop (Part: Orientation)

Lead with the situation, not the tooling. A CVE is published against a base image, and the shop has to ship a fixed image through lanes that are slow and tightly controlled by design.

Show the loop once: find the CVE, rebuild, sign, gate, deliver, re-scan the running digest. Tell the audience the demo at the end walks exactly this loop, so they can hold it in mind. Name the four repos and what runs where.

### Foundations (Part: Foundations)

One slide. The survey of versions and pins is the reason the demo is repeatable. Say that every operator and base image in the demo is pinned, so the dry run and the live run use the same bits.

### The connected Java lane (Part: Java lane)

Quarkus service on a UBI image, built by Shipwright and Tekton on the low side. Plant the question the demo answers in step 02: what does a signed, SBOM-carrying image look like when it leaves the pipeline.

### The air-gapped Python lane (Part: Python lane)

FastAPI service built with no network access from vetted inputs. Plant the point that the gap is crossed by carrying verified inputs, not by opening a port. Step 03 shows the transfer gate and the offline build.

### Supply-chain integrity and signing (Part: Integrity)

Cover the SBOM, the scan gate, the key-based signing design, and the FIPS provable-versus-deferred split. This is the section to land the "emit only after the gate" idea, because step 04 depends on it. Say the FIPS split here, in the abstract, so step 06 is not a surprise.

### Delivery on the cluster (Part: Delivery)

Argo CD syncing by digest, admission policy checking the signer and the CVE status, a Rollouts canary, and observability. Step 05 and step 06 show these.

---

## The Live Walkthrough Demo (Closing Act)

Run from `demo/` in Terminal 1. Each step prints what it is about to do and its CRC-provable or needs-FIPS-cluster label. Read the label aloud; it is part of the point of the demo. `./run-all.sh` can drive all six steps, or run one at a time with the per-step scripts so a single node is never asked to hold everything at once.

### Slide 20: Demo setup

Show the six-step table and the two deferred confirmations before leaving the slides. Tell the audience: "Six steps, one cluster. Everything is real except the physical air gap, and two FIPS checks I will name when we get there."

### Step 01: Bring up the platform (2 min)

**Follows:** Orientation and Foundations. **Label:** CRC-provable.

CRC is already running from the day-before checklist, so this step re-applies every layer and checks it. Show the operators at their pinned CSVs and the four verify tallies. Say: "Everything is pinned, and every control has a script that proves it is on. Seventeen of those checks are the air gap: the high side reaches its mirror and nothing else."

If the cluster is cold, do not wait on it live. Show the Demo 01 page and move on.

### Step 02: Build and sign, Java lane (4 min)

**Follows:** the connected Java lane. **Label:** CRC-provable.

The script starts the pipeline on a pinned commit and streams its log. While the BuildRun runs (about a minute), point at the task order the log will show: SBOM, scan gate, then emit. When it finishes, the script prints the results, verifies the Chains signature and the provenance through the registry route, and counts the SBOM's packages.

Talking point during the wait: this is why the image is emitted after the gate, so a signed digest has always been gated.

### Step 03: Air-gap transfer and Python build (4 min)

**Follows:** the air-gapped Python lane. **Label:** CRC-provable (transfer simulated).

Say the simulation first: "The transfer is simulated on one node. The gate is real." The script builds the bundle (about a minute), appends one byte to one wheel in a copy and shows the high side reject it before unpacking anything, then ingests and publishes the real one. The build runs with no network and an empty image store (about two minutes); the step ends with 14 signing checks.

### Step 04: Scan and admission gate (3 min)

**Follows:** supply-chain integrity. **Label:** CRC-provable.

The fastest step: the script confirms both policies are enforced, fails an old UBI image at the gate, has admission refuse an unsigned image, and admits the signed digest, all in under ten seconds. Slow down on the refusal; it is the strongest moment. Use the ACS console tab for the violation if there is time.

### Step 05: Deliver and canary rollout (3 min)

**Follows:** delivery on the cluster. **Label:** CRC-provable.

The script promotes step 02's digest with one commit and stops at the canary pause, one pod on each digest. It checks the canary's readiness and promotes. Then it commits an unsigned image as the digest: Argo CD tries to sync it, RHACS refuses the patch, and the running pods never change. `git revert` puts it right. Say: "A promotion is a commit, and so is the rollback."

### Step 06: Observe and close the loop (5 min)

**Follows:** delivery (observability) and the FIPS split from Integrity. **Label:** CRC-provable for the observe and re-scan parts; needs-FIPS-cluster for two confirmations.

The script counts each lane's traces in Tempo, then builds a commit that adds commons-text 1.9 and the gate names CVE-2022-42889. During the build (about two minutes) open the Grafana tab. The fix builds (two more minutes), the canary pauses, and Tempo shows the canary pod serving its share of 20 requests. After the promotion the script re-scans the digest the pods run: no fixable findings, the image check passes, and it prints the loop time (2m13s to 4m47s from the fix build across recorded runs; time at the prompts is left out). If the builds run long, talk over the second one rather than waiting in silence. Finish with the node's `fips_enabled`, which prints 0, and read the deferred confirmations using the narration in the CRC-versus-FIPS section above.

---

## Closing

### Slides 27-30: Where it applies, the productized path, AI-assisted remediation

Two minutes. Where the pattern fits in regulated shops, how Hummingbird images fit, and the productized Red Hat path. Keep it to what the tutorial's field chapters say.

### Slides 31-48: Lightwell remediated dependencies

Assume nobody in the room has used Lightwell. Start from the problem: a CVE whose fix exists only on a release line the team cannot move to. Lightwell supplies a security-only backport on the line they run, with an `.rhlw` version suffix, SLSA provenance and an advisory. Everything after the pin is the clavis pipeline they have already seen.

- Short form (core talk): slide 32 for what Lightwell is, slides 33-34 for the one decision it changes, slide 48 for when to use which.
- Full form (75 minutes): add the repositories and credentials (35-36), finding the candidate (37), the pin in each lane (38-41), provenance (42), retest and redeploy (43-44), keeping the pin current (45), the two signatures (46) and the implementation checklist (47).
- Tell the audience that this section is a design. It follows the Red Hat Lightwell Network documentation and has not been run against the Lightwell repositories in clavis.

### Slide 49: Red Hat products behind each stage

One minute. Three products run in clavis today: OpenShift Pipelines, Red Hat Advanced Cluster Security and OpenShift GitOps, on Universal Base Images and the Red Hat build of OpenJDK. Shipwright and Argo Rollouts run as upstream projects. The rest of the table is where each stage goes for vendor support: the Red Hat build of Quarkus, Builds for Red Hat OpenShift, Trusted Artifact Signer, Trusted Profile Analyzer, the Konflux-based pipeline offering that grew out of RHTAP (confirm its current product name before you present), and Lightwell for remediated dependencies.

### Slides 50-51: Key takeaways + QR + Q&A

Takeaways to restate in plain terms: the loop is closed only when the running digest is re-scanned; key-based signing is what makes the air gap workable; emit-after-gate keeps every signature meaningful; and the line between what CRC proves and what a FIPS cluster proves is stated outright. Leave the clavis repo tab up for the QR.

---

## If Something Goes Wrong

- **A build or rollout is slow:** narrate the design point for that step and keep the per-step timing visible. Have the dry-run output saved so you can show the finished state.
- **The cluster misbehaves mid-demo:** switch to `./run-all.sh --explain`, which prints each step and its label without needing the cluster, and walk it as a script. The Demos pages on the tutorial site are written to be read this way.
- **A step needs a FIPS cluster:** that is expected, not a failure. Say so and move on.
- **Step 05 says the Application "already names that image":** step 05 promotes the newest signed digest, and after step 06 that digest is already promoted. Run step 02 first (`./run-all.sh --from 2`) so there is a new one.
- **Step 05 stops after promoting the wrong digest:** the script prints the revert command. Run it before trying again; otherwise the Application keeps retrying the unsigned image.
