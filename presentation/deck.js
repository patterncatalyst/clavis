// deck.template.js - minimal Red Hat-branded deck skeleton.
// Copy to deck.js, then grow it slide-by-slide.
//
// Build:  export NODE_PATH=$(npm root -g) && node deck.js
// Paths:  deck-helpers.js reads DECK_ASSETS (./assets) and DECK_PNG (./png).

"use strict";

const H = require("./deck-helpers.js");
const {
  COLOR, FONT, W, ASSETS,
  newDeck, addFooter, addContentTitle, addBullets, addTwoColBullets,
  addStatusTable, addCaption, addCodeSlide, addDiagramSlide, addSectionDivider, addNotes,
} = H;

// Output filename - bump the major on a new section, .x on a fix.
const OUT = require("path").join(__dirname, "clavis-r01.0.pptx");
const REV = "r01.0";

const pres = newDeck();
pres.title = "clavis: a closed-loop vulnerability remediation supply chain";
let pageNum = 0;

function S() {                       // new content slide with footer (page no. + logo)
  const s = pres.addSlide(); pageNum += 1; addFooter(s, pageNum); return s;
}
function divider(code, title, subtitle, notes) {   // section divider slide
  const s = pres.addSlide(); pageNum += 1; addSectionDivider(s, code, title, subtitle); addNotes(s, notes);
}

// ---- Cover -------------------------------------------------------------------
{
  const s = pres.addSlide();
  pageNum += 1;
  s.background = { color: COLOR.white };
  try { s.addImage({ path: `${ASSETS}/cover-panel.png`, x: 0, y: 0, w: W, h: 7.5 }); } catch (e) {}
  s.addText("CLAVIS", { x: 6.00, y: 1.98, w: 6.90, h: 0.34,
    fontFace: FONT.title, fontSize: 14, bold: true, color: COLOR.red, charSpacing: 6, align: "left", valign: "middle" });
  s.addText([{ text: "A closed-loop vulnerability", options: { breakLine: true } }, { text: "remediation supply chain" }], {
    x: 5.95, y: 2.42, w: 6.95, h: 2.00, fontFace: FONT.title, fontSize: 36, bold: true, color: COLOR.ink, align: "left", valign: "top" });
  s.addText("For regulated, FIPS, and air-gapped environments.", { x: 6.00, y: 4.65, w: 6.70, h: 0.90,
    fontFace: FONT.body, fontSize: 18, italic: true, color: COLOR.caption, align: "left", valign: "top" });
  s.addText(REV, { x: 11.85, y: 5.85, w: 0.95, h: 0.30, fontFace: FONT.mono, fontSize: 11, color: COLOR.caption, align: "right", valign: "middle" });
  try { s.addImage({ path: `${ASSETS}/logo-candidate-2.png`, x: 11.10, y: 6.80, w: 1.55, h: 0.37 }); } catch (e) {}
  addNotes(s, "Welcome. A CVE lands in a base image, and in a regulated shop the fix has to cross a connected build lane, an air gap, a scan gate, signing, admission, and a canary rollout before anyone can say it is done. This talk walks that loop with key-based signing and a scanner that confirms the fixed digest is the one running. We close with a scripted walkthrough of the whole loop on OpenShift Local. One caution up front: the walkthrough is written and reviewed but has not yet been run end to end, so I will describe what each step is built to show and not quote any measured result. The project lives at github.com/patterncatalyst/clavis.");
}

// ---- Agenda ------------------------------------------------------------------
{
  const s = S();
  addContentTitle(s, "CLAVIS · AGENDA", "What we will cover");
  addTwoColBullets(s, [
    "Orientation",
    "Foundations",
    "The connected Java lane",
    "The air-gapped Python lane",
  ], [
    "Supply-chain integrity",
    "Delivery on the cluster",
    "The walkthrough demo",
    "In the field and productized paths",
    "Lightwell remediated dependencies",
  ], { fontSize: 20 });
  addNotes(s, "Nine parts, in the order a fixed image travels. Orientation sets up the loop and the four repositories. Foundations covers the pinned versions that make every later step repeatable. The two lane sections cover the connected Java build and the air-gapped Python build. Integrity covers the SBOM, the scan gate, signing, and the line between what a CRC node can prove and what needs a FIPS cluster. Delivery covers admission, GitOps, and the canary. Then we run the walkthrough, finish with where the pattern applies in the field, and close with Lightwell remediated dependencies for fixes that exist only on a line you cannot take. Roughly thirty minutes of concepts, twenty on the walkthrough, and a short close.");
}

divider("01", "Orientation", "The remediation loop, the four repos, and what runs where.",
  "Lead with the situation, not the tooling. A CVE is published against a base image, and the shop has to ship a fixed image through lanes that are slow and tightly controlled by design. This section shows the loop once, so you can hold it in mind while the later sections fill in each stage. It also names the four repositories and says what runs where. The walkthrough at the end follows exactly this loop.");

{
  const s = S();
  addDiagramSlide(s, "ORIENTATION · THE LOOP", "The remediation loop", "remediation-loop",
    "From a found CVE to a re-scanned, confirmed fix.");
  addNotes(s, "Read the loop left to right. A finding appears against something we ship. The fix is a rebuild, which is signed, gated, and delivered. The loop only closes when the scanner looks at the digest that is actually running and confirms the finding is gone. The build-time scan is a point in time, so we do not treat it as the answer. We re-scan the running digest with the same vulnerability database the gate used. Keep this picture in mind, because every later section is one arc of it.");
}

{
  const s = S();
  addDiagramSlide(s, "ORIENTATION · REPOSITORIES", "What runs where", "four-repos",
    "clavis-java (connected), clavis-python (air-gapped), clavis-gitops (delivery), clavis (umbrella: tutorial, demo, deck).");
  addNotes(s, "Four repositories split the work by where it runs. clavis-java is the connected lane, a Quarkus service built on the low side. clavis-python is the air-gapped lane, a FastAPI service built with no network. clavis-gitops holds the delivery manifests that both lanes share, pinned by digest. The clavis umbrella repository carries the tutorial, the demo scripts, and this deck. Each build repository records its own pins in a survey file, which is the subject of the next section.");
}

divider("02", "Foundations", "The survey of versions and pins every later chapter builds on.",
  "One short section. The survey of versions and pins is the reason the walkthrough is repeatable. The discipline has three rules: track the latest upstream release, pin exactly and never by range, and reference images by digest. A tag is a pointer the registry owner can move, while a digest names exact bytes. Because every image and tool is pinned, a dry run and a live run use the same bits.");

{
  const s = S();
  addContentTitle(s, "FOUNDATIONS · SURVEY AND PINS", "The pinned stack");
  addStatusTable(s, [
    { code: "UBI base images", name: "ubi10/ubi:10.3", purpose: "Build base for both lanes; every image is also pinned by sha256 digest." },
    { code: "Python", name: "python-314-minimal:10.3", purpose: "Python 3.14 runtime for the air-gapped FastAPI lane." },
    { code: "Java", name: "openjdk-25:1.24", purpose: "Red Hat build of OpenJDK 25 builder, with the openjdk-25-runtime image to run." },
    { code: "StackRox", name: "5.0.2 (upstream)", purpose: "Scanner V4 and policy; roxctl pinned once Central is up." },
    { code: "Pipelines and Shipwright", name: "Tekton, Chains, shp 0.20.0", purpose: "Operator channels pinned in the survey on a live cluster; tkn 0.31.1, opc 1.11.0." },
    { code: "GitOps and Rollouts", name: "Argo CD, Argo Rollouts", purpose: "argocd CLI 3.6.7; operator channels pinned in the survey." },
    { code: "Syft", name: "SBOM generator", purpose: "Pinned in the survey." },
    { code: "Platform", name: "CRC 2.65.0, OpenShift 5.0.0 (run on 4.22 so far)", purpose: "Single-node cluster for the walkthrough." },
  ], { colW: [3.2, 3.4, 5.49] });
  addNotes(s, "These are the actual pins from the survey files in each build repository, recorded on 2026-12-16. The base images are UBI 10.3, with Python 3.14 on the minimal runtime and Red Hat build of OpenJDK 25 on the builder and runtime pair. The scanner is upstream StackRox 5.0.2, with Scanner V4 as the only scanner. Shipwright and its CLI are at 0.20.0. A few entries are deliberately open: the roxctl version must match Central, and the operator channels are only visible from a running cluster, so they are marked as pinned in the survey once confirmed. We do not guess a number we have not verified. Each lane builds in a fuller UBI image and runs in a smaller one.");
}

divider("03", "The connected Java lane", "A Quarkus service on a UBI image, built by Shipwright and Tekton on the low side.",
  "This is the lane with network access. A Quarkus service is built on a UBI image by Shipwright and Tekton. The question this section plants is the one the second demo step answers: what does a signed, SBOM-carrying image look like when it leaves the pipeline. We cover the image first, then the pipeline that builds it.");

{
  const s = S();
  addDiagramSlide(s, "JAVA LANE · IMAGE", "Built from UBI", "multistage-build",
    "A multistage build: compile on the fuller UBI builder, run on the smaller runtime image.");
  addNotes(s, "The Containerfile has two stages. The first builds the application on the OpenJDK 25 builder image, which carries the compiler and build tools. The second copies only the built output onto the openjdk-25-runtime image, which carries neither. The deployed surface is smaller, and there is less for a scanner to flag. Both base images are referenced by digest, so a rebuild starts from exactly the bytes the survey recorded.");
}

{
  const s = S();
  addDiagramSlide(s, "JAVA LANE · PIPELINE", "Shipwright and Tekton", "java-pipeline-flow",
    "create-buildrun, await, syft, scan-gate, emit, then Chains signs.");
  addNotes(s, "Shipwright runs the build with buildah, and Tekton orchestrates the steps around it. The pipeline creates the BuildRun and waits for it, which yields the built repository and digest. Syft then writes the SBOM, and the scan gate runs roxctl image check. Only after the gate passes does the emit step publish the image URL and digest as results. Tekton Chains watches for those results and signs. The order matters, and the integrity section explains why emit comes after the gate.");
}

divider("04", "The air-gapped Python lane", "A FastAPI service built with no network access from vetted inputs carried across the gap.",
  "The air-gapped lane builds a FastAPI service with no network access. The point to plant here is that the gap is crossed by carrying verified inputs, not by opening a port. Step three of the walkthrough shows the transfer gate and the offline build. On one CRC node the transfer is simulated, and the demo says so.");

{
  const s = S();
  addDiagramSlide(s, "PYTHON LANE · AIR GAP", "Carry verified inputs, do not open a port", "airgap-transfer-gate",
    "Curate on the connected side, pass a verified transfer gate, build with --no-index --require-hashes.");
  addNotes(s, "On the connected side we resolve dependencies with uv and export a fully hashed lockfile plus the wheel set. That bundle crosses the gap through a transfer gate that verifies checksums and refuses anything that does not match. On the high side the build installs with no-index and require-hashes, so a missing wheel or a changed hash fails the install. Nothing is fetched over a network. The same scan gate and signing then apply as in the Java lane. In the walkthrough a directory copy stands in for physical media, and the narration says that first.");
}

divider("05", "Supply-chain integrity", "SBOMs, the scan gate, signing design, and what FIPS work is provable versus deferred.",
  "This is the section that carries the main design argument: emit only after the gate. It covers the SBOM, the scan gate, the key-based signing design, and the FIPS split. State the FIPS split here in the abstract, so that when the last demo step reaches it nobody is surprised.");

{
  const s = S();
  addContentTitle(s, "INTEGRITY · SBOM AND GATE", "The SBOM and the scan gate");
  addBullets(s, [
    "Syft writes an SBOM for every build, so the contents of each image are on record.",
    "roxctl image check runs as a fail-closed gate: if the check cannot decide, the build does not pass.",
    "The gate blocks a fixable CVE before any digest is emitted, so nothing vulnerable reaches signing.",
    "Scanner V4 reads Python and Java package metadata directly, so it sees dependencies the OS package database does not list.",
  ], { fontSize: 17 });
  addNotes(s, "Every build produces a Syft SBOM. The scan gate then runs roxctl image check against the offline vulnerability database. Fail-closed means an error or an undecidable result stops the pipeline, instead of letting the image through. A fixable critical CVE exits non-zero, and the pipeline halts before the emit step, which is the negative test in demo step four. Scanner V4 matters because it reads language metadata such as Python dist-info and Java manifests, which is how it sees inside an application image.");
}

{
  const s = S();
  addDiagramSlide(s, "INTEGRITY · SIGNING", "Emit after the gate, then sign", "emit-after-gate-chains",
    "Key-based cosign, transparency.enabled=false (no Rekor, no Fulcio); this pipeline signs only the gated digest, and verifiers check its provenance.");
  addNotes(s, "Tekton Chains signs what the pipeline emits. If the image were emitted before the scan gate, an ungated digest would be signed and the signature would look like approval. Emitting only after the gate means every digest this pipeline signs has already passed. Chains would sign an image named by any other run on the cluster too, so verifiers also check the signed provenance: it names the pipeline and shows the gate task succeeded. We sign with a key we hold, with transparency disabled, because keyless signing needs Fulcio and Rekor and both need network reach that an air gap does not have. The public half of the key is what admission policy uses. The trade-off is that we own key custody and rotation.");
}

{
  const s = S();
  addDiagramSlide(s, "INTEGRITY · FIPS", "Provable on CRC versus deferred to a FIPS cluster", "crc-vs-fips-split",
    "CRC cannot set fips:true, so two confirmations are deferred and labeled.");
  addNotes(s, "Say this plainly and early. Everything in the walkthrough is provable on a CRC node except two confirmations. CRC cannot be installed with fips set to true, and FIPS mode is fixed at install time. So the FIPS module check, with a Java TLS 1.3 handshake under it, and the no-bundled-crypto runtime check are deferred to a real FIPS cluster. The script prints them as deferred with the exact command to run there. We never show a green check for either one.");
}

divider("06", "Delivery on the cluster", "Live signing, admission policy, GitOps, rollouts, and observability.",
  "Now the signed image meets the cluster. Admission policy checks the signer and the CVE status, Argo CD delivers by digest, a Rollouts canary limits the blast radius, and observability shows the result. Steps five and six of the walkthrough show these.");

{
  const s = S();
  addContentTitle(s, "DELIVERY · ON THE CLUSTER", "Admit, deliver, observe");
  addBullets(s, [
    "Argo CD syncs manifests from clavis-gitops, and every image reference is a digest.",
    "StackRox admission checks the Trusted image signers policy and CVE status before a pod starts.",
    "An Argo Rollouts canary steps through its weights, then promotes or rolls back.",
    "Traces and metrics from both services reach Grafana through OpenTelemetry.",
  ], { fontSize: 17 });
  addNotes(s, "Delivery reads manifests from Git, and each image is pinned by digest, so what runs is exactly what was gated and signed. The admission controller enforces the Trusted image signers policy: an unsigned image is denied, and the denial message names the policy. The canary sends a fraction of traffic to the new ReplicaSet before promotion, and an abort plus undo returns to the previous revision. Both services report traces and metrics to the same Grafana, which is how we watch the rollout and later measure the time from detection to a clean digest.");
}

divider("07", "The walkthrough demo", "One scripted run of the whole loop from a found CVE to a confirmed fix.",
  "The walkthrough is the closing act and runs six steps in order. Each step prints what it is about to do and a label saying CRC-provable or needs-FIPS-cluster. Read the label aloud, since it is part of the point. This deck frames the walkthrough as the script to run. No step has been executed end to end yet, so nothing here quotes a result.");

{
  const s = S();
  addContentTitle(s, "DEMO · SETUP", "Six steps, each labeled");
  addStatusTable(s, [
    { code: "01", name: "Bring up the cluster", purpose: "CRC-provable" },
    { code: "02", name: "Build and sign, Java lane", purpose: "CRC-provable" },
    { code: "03", name: "Air-gap transfer and Python build", purpose: "CRC-provable (transfer simulated)" },
    { code: "04", name: "Scan and admission gate", purpose: "CRC-provable" },
    { code: "05", name: "Deliver and canary rollout", purpose: "CRC-provable" },
    { code: "06", name: "Observe and close the loop", purpose: "CRC-provable, plus two FIPS-cluster confirmations" },
  ], { colW: [1.2, 5.2, 5.69] });
  addCaption(s, "Six steps, one cluster. Everything real except the physical air gap and two FIPS checks.");
  addNotes(s, "Show this table and name the two deferred confirmations before leaving the slides. Tell the audience: six steps, one cluster, and everything is real except the physical air gap and two FIPS checks that I will name when we get there. The demo runs phase by phase so a single node is never asked to hold every component at once. If the cluster misbehaves, the script has an explain mode that prints each step and its label without needing a cluster, and we walk it as a script.");
}

{
  const s = S();
  addContentTitle(s, "DEMO · STEP 01", "Bring up the cluster");
  addBullets(s, [
    "Starts or confirms a single CRC node and installs the operators at pinned versions.",
    "Creates the build, delivery, and scanning namespaces, plus the registry and package mirror.",
    "Generates the Chains signing key with openssl and creates the roxctl token Secret; no value is printed.",
    "Watch for each operator reaching Succeeded and Central reporting a recent offline vulnerability database.",
  ], { fontSize: 17 });
  addNotes(s, "CRC is already running from the day-before checklist, so this step confirms and shows rather than starting cold. Show the node, the operators at Succeeded, and the in-cluster registry and package mirror. Check that the two Secrets exist by name, and never print their values. Say that everything is pinned, so what you see is what the tutorial installs. If the cluster is cold, do not wait on it live; show the operator list and move on. The label for this step is CRC-provable.");
}

{
  const s = S();
  addContentTitle(s, "DEMO · STEP 02", "Build and sign, Java lane");
  addBullets(s, [
    "Runs the Shipwright build from UBI, then the Syft SBOM and the scan gate.",
    "emit-image starts only after scan-gate succeeds, so only a gated digest is emitted.",
    "Chains annotates the run as signed; cosign verify with the public key checks the digest, not a tag.",
    "Watch for transparency disabled: --insecure-ignore-tlog keeps cosign away from Rekor.",
  ], { fontSize: 17 });
  addNotes(s, "Start the pipeline and follow the logs in the second terminal. Point at the SBOM task, the scan gate, and the emit step that comes after the gate. When the run finishes, show that the run carries the signed annotation, then verify the signature and the provenance attestation with the public key. The talking point during the wait is why emit follows the gate: a signed digest has always been gated. This step proves what a signed, SBOM-carrying image looks like leaving the pipeline. Label: CRC-provable.");
}

{
  const s = S();
  addContentTitle(s, "DEMO · STEP 03", "Air-gap transfer and Python build");
  addBullets(s, [
    "Resolves and hashes dependencies on the connected side, then carries the bundle through the transfer gate.",
    "The gate verifies checksums and rejects a bundle with one altered file.",
    "The build installs with --no-index --require-hashes and fails on a missing wheel or a changed hash.",
    "The transfer is simulated on one node; the gate and the offline build are real.",
  ], { fontSize: 17 });
  addNotes(s, "Say the simulation first: the transfer is simulated on one node, and the gate is real. Show the transfer gate verifying checksums on the carried inputs, then the Python build running with no network access from hashed inputs only. If a quick negative is cheap, show the build failing on an input outside the hashed set. The pipeline ends with the same image URL and digest results as the Java lane, then the same gate and signing apply. One node changes where the boundary sits, not what the boundary checks. Label: CRC-provable, transfer simulated.");
}

{
  const s = S();
  addContentTitle(s, "DEMO · STEP 04", "Scan and admission gate");
  addBullets(s, [
    "roxctl image check passes a clean image and fails an image with a fixable critical CVE before emit-image.",
    "An unsigned image is denied at admission by the Trusted image signers policy.",
    "The signed, gated image is admitted.",
    "Watch the negative tests: a gate that passes the CVE image means no enforced policy exists.",
  ], { fontSize: 17 });
  addNotes(s, "Show the scanner using the offline database, the gate result, and then the admission policy. The strongest moment is a rejection: try to run an unsigned image and show the policy refuse it, with the denial naming the Trusted image signers policy in the namespace events. Then run the signed digest and show it admitted. Use the ACS console tab to show the violation. This step proves two independent controls: one at build time, one at deploy time. Label: CRC-provable.");
}

{
  const s = S();
  addContentTitle(s, "DEMO · STEP 05", "Deliver and canary rollout");
  addBullets(s, [
    "Argo CD registers the clavis-gitops Application and syncs the digest-pinned manifests.",
    "The Application should show Synced and Healthy, with a sha256 digest in the image field.",
    "The Rollouts canary takes a fraction of traffic before promotion to full traffic.",
    "A second release is aborted and undone, returning the stable ReplicaSet to all traffic.",
  ], { fontSize: 17 });
  addNotes(s, "Argo CD syncs by digest, which is visible in the Argo CD tab. Show the Rollouts canary stepping through its weights, then promote it. Point out that the deployed reference is a digest, which is what ties delivery back to the signed, gated artifact. Then show a rollback: abort and undo return to the previous revision while the Application stays in sync with Git. This step proves delivery is tied to the gated digest and that a bad release has a limited blast radius. Label: CRC-provable.");
}

{
  const s = S();
  addContentTitle(s, "DEMO · STEP 06", "Observe and close the loop");
  addBullets(s, [
    "Traces and metrics from both services appear in Grafana; a re-scan of the new digest should show the finding gone.",
    "The time from detection to a clean digest is the loop's time to remediate.",
    "Needs a FIPS cluster: FIPS module active, and a Java TLS 1.3 handshake under FIPS.",
    "Needs a FIPS cluster: no bundled cryptography in the image. CRC cannot prove either; both print as deferred.",
  ], { fontSize: 17 });
  addNotes(s, "Show traces and metrics from both services in Grafana. Then follow one CVE: scan the running digest and see the finding, apply the version bump, let the pipeline and Argo CD deliver the new digest, and re-scan to confirm it is gone. That is the loop closing. Finish by reading the two deferred confirmations as deferred. Narrate it like this: these two checks need a cluster installed in FIPS mode, and CRC cannot be, so I am not going to claim them; the script prints the exact command to run on a FIPS cluster. Do not show a green check for either one.");
}

divider("08", "In the field and productized paths", "Where the pattern applies in regulated shops, and how Hummingbird images fit.",
  "A short closing section. It covers where the pattern fits in regulated shops, how Hummingbird images fit as a smaller runtime base, and the productized Red Hat path. Keep it to what the tutorial's field chapters say, and avoid promising a drop-in.");

{
  const s = S();
  addContentTitle(s, "FIELD · WHERE IT APPLIES", "Where clavis applies");
  addBullets(s, [
    "Regulated, FIPS, and air-gapped shops that must prove what was built, scanned, signed, and run.",
    "Project Hummingbird images are a smaller runtime base that can replace the runtime stage in the lanes.",
    "clavis is a reference for the pattern, not a drop-in replacement for an existing pipeline.",
  ], { fontSize: 17 });
  addNotes(s, "The pattern fits shops where an auditor can ask which bytes are running and how they got there. Project Hummingbird offers smaller runtime images, which shrinks the surface a scanner has to examine; the lanes swap the runtime stage while keeping the same gate and signing. The honest answer to whether this replaces your pipeline is no. It is a reference for the pattern, and you would adapt the pieces to your own tooling. The next two slides cover the productized path and an AI-assisted variant.");
}

{
  const s = S();
  addDiagramSlide(s, "FIELD · PRODUCTIZED PATH", "RHTAP and Konflux", "productized-swap",
    "The upstream pieces swap for their productized Red Hat counterparts without changing the loop.");
  addNotes(s, "The upstream components in the tutorial each have a productized counterpart. Upstream StackRox is the community project behind Red Hat Advanced Cluster Security, and the OpenShift Builds operator is the documented swap for upstream Shipwright. The RHTAP and Konflux path packages build, scan, and sign as a managed flow. The loop itself does not change, only who supports each stage. Treat this as a map of where each piece goes in a productized environment.");
}

{
  const s = S();
  addDiagramSlide(s, "FIELD · AI-ASSISTED", "AI-assisted remediation", "ai-remediation-overlay",
    "An AI assistant proposes the fix; the same gate, signing, and re-scan decide whether it counts.");
  addNotes(s, "An AI assistant can sit on top of the loop to propose the version bump or the patch. The important property is that it only proposes. The same scan gate, signing, admission, and re-scan decide whether the change is accepted, so the assistant gets no special trust. The loop is closed by the running digest being re-scanned, not by anyone's confidence in the suggestion.");
}

// ---- Lightwell remediated dependencies ----------------------------------------
divider("09", "Lightwell remediated dependencies", "When the fix exists only on a line you cannot take: where a remediated build enters the loop.",
  "This section covers the case the loop so far assumes away: a CVE whose fix exists upstream only on a release line you cannot move to. Lightwell supplies a security-only backport on the line you run. Everything in this section is the integration design from the tutorial's appendix. The clavis steps are the ones the earlier sections ran; the Lightwell steps follow the Red Hat Lightwell Network documentation, and the configuration has not been run against the Lightwell repositories in this project. Tell the audience this before the first slide.");

{
  const s = S();
  addContentTitle(s, "LIGHTWELL · WHAT IT IS", "Security-only fixes on the line you already run");
  addBullets(s, [
    "A Red Hat and IBM initiative that maintains third-party application dependencies and their transitive dependencies.",
    "Backports a security fix onto the exact upstream version you ship: 3.14.0 becomes 3.14.0.rhlw-00001.",
    "Signed artifacts with SLSA build provenance, in each ecosystem's native repository format.",
    "Every fix ships with an OSV record naming the fixed version and an OpenVEX statement by package URL.",
  ], { fontSize: 17 });
  addNotes(s, "Lightwell is the Red Hat and IBM initiative that maintains third-party application dependencies: libraries, frameworks, build tools and the transitive dependencies they pull in. The output is narrow: a security-only fix on the version you already run, marked with an rhlw suffix and a counter. The artifacts are signed with SLSA provenance, and each fix comes with an advisory. The OSV record's fixed event names the remediated version, and the OpenVEX document marks the upstream coordinate affected and the remediated one fixed. The example coordinate on this slide is the one used throughout the section.");
}

{
  const s = S();
  addDiagramSlide(s, "LIGHTWELL · WHERE IT FITS", "One decision changes", "lightwell-loop-branch",
    "If upstream has a fix you can take, Renovate bumps it. If not, pin the remediated build. Both join the same path.");
  addNotes(s, "Lightwell changes exactly one decision in the loop. When RHACS reports a CVE on a package a lane ships, ask whether upstream has fixed it on a line you can take. If yes, Renovate proposes the bump and nothing in this section applies. If no, because the fix needs a major-version jump, or a framework pins the library, or a partner certified one build, the Lightwell remediated build is the fix. From the pin onward, the pass is identical: build, gate, sign, deliver, re-scan.");
}

{
  const s = S();
  addDiagramSlide(s, "LIGHTWELL · WHERE IT FITS", "Lightwell supplies the input; clavis decides", "lightwell-fit",
    "The remediated build enters through an internal repository; the scan gate is the step to watch.");
  addNotes(s, "Left side: Lightwell backports the fix onto your line and publishes the remediated build with its advisory. Right side: clavis pulls it through a repository into the lane build, then runs the scan gate, Chains signing and admission exactly as before. The amber arrow is the open question. RHACS matches components against its own vulnerability data, and Red Hat's Lightwell workshop says policy evaluation is separate and that loading an advisory does not guarantee ACS recognizes it, so treat that as unconfirmed. So a scanner that keys the CVE on the upstream line can still flag the remediated build. We come back to that on the retest slide.");
}

{
  const s = S();
  addDiagramSlide(s, "LIGHTWELL · REPOSITORIES", "Validated, Remediated, Predisclosure", "lightwell-repo-tiers",
    "Remediated is the tier for a pin; the counter after .rhlw- increases with each fix on the same version.");
  addNotes(s, "Each ecosystem gets three repositories. Validated holds upstream versions rebuilt by Red Hat, for when you want verified builds but no patch yet. Remediated holds backported fixes for the exact versions you run; that is the one this section uses. Predisclosure holds fixes for vulnerabilities not yet public, and those fixes are promoted to Remediated on disclosure; the documentation notes it is not in every membership. The suffix is a counter: rhlw-00001 is the first Lightwell build with security patches on that version, rhlw-00002 the next. Predisclosure adds another suffix on top. Python packages follow Python's version rules, so read the exact version from the index before pinning.");
}

{
  const s = S();
  addDiagramSlide(s, "LIGHTWELL · ACCESS", "Two credentials, two purposes", "lightwell-access-model",
    "Builds need only the registry service account. The API account is for finding candidates and reading advisories.");
  addNotes(s, "This is where teams get confused, so be precise. The repositories on packages.redhat.com take a registry service account: a username in the form number, pipe, name, where the whole string is the username, and a token as the password, sent as basic auth. That is all the builds need. The Lightwell API on console.redhat.com takes a different credential: a Hybrid Console service account in a User Access group with the Repositories viewer role. Its client ID and secret are exchanged at Red Hat SSO for a bearer token that lasts about fifteen minutes. The documentation's examples write credentials to a netrc file; clavis keeps them off disk. They live in a secret store, reach the cluster as Secrets the operator creates from their own shell, feeding each value through a pipe rather than --from-literal so it stays out of the process list and shell history, and reach the build only as a secret mount or environment variables.");
}

{
  const s = S();
  addDiagramSlide(s, "LIGHTWELL · FIND THE CANDIDATE", "Compare what ships with what is remediated", "lightwell-find-candidate",
    "Match the whole version: 2.21.8.rhlw-00001 fits a shipped 2.21.8; 2.21.80.rhlw-00001 does not.");
  addNotes(s, "Start from the resolved versions the lanes ship, not from the source files. For Python that is every package in uv.lock. For Java it is the resolved runtime list from mvn dependency:list, because the Quarkus BOM sets most versions. Then look each one up in the Remediated repository, either through the repository listings with the registry credential, maven-metadata.xml for Maven and the simple index for Python, or through the Lightwell API with the console credential, where package_versions filters by ecosystem, name and security level, and resolves_cve_id starts from the CVE. A candidate is a remediated version on the shipped line. Before pinning, read the advisory and confirm the fixed event names it and the CVE is the one RHACS reported.");
}

{
  const s = S();
  addDiagramSlide(s, "LIGHTWELL · JAVA LANE", "Move one version, add one repository", "lightwell-java-pin",
    "The explicit entry overrides the BOM for one artifact; the credential exists only during the build step.");
  addNotes(s, "In the Java lane most versions come from the Quarkus BOM. An explicit entry in the project's own dependencyManagement overrides the version an imported BOM sets, so the pin moves one library and leaves the rest of the BOM alone. Maven resolves the rhlw version only if it can reach the Remediated repository, so settings.xml adds it next to Maven Central, with the credential read from environment variables. The image builds inside a Containerfile, so the design adds a secret volume and --secret flags to the Shipwright build strategy, and the Containerfile mounts one secret file per value, readable by the non-root build user, only for the mvn step. Nothing lands in a layer. The variables live only in the mvn process tree, so keep the plugin set small and never run that step with mvn -X or set -x. This build runs on the low side, the only place the repository is reachable; the jar reaches the high side only inside the signed image. Without the repository the build fails on an unresolvable version, which is the quickest proof the pin is real.");
}

{
  const s = S();
  addCodeSlide(s, "LIGHTWELL · JAVA LANE", "The pin in pom.xml", "XML", [
    "<dependencyManagement>",
    "  <dependencies>",
    "    <!-- the remediated coordinate wins over the BOM for this artifact -->",
    "    <dependency>",
    "      <groupId>org.apache.commons</groupId>",
    "      <artifactId>commons-lang3</artifactId>",
    "      <version>3.14.0.rhlw-00001</version>",
    "    </dependency>",
    "    <!-- the existing Quarkus BOM import, unchanged -->",
    "    <dependency>",
    "      <groupId>${quarkus.platform.group-id}</groupId>",
    "      <artifactId>${quarkus.platform.artifact-id}</artifactId>",
    "      <version>${quarkus.platform.version}</version>",
    "      <type>pom</type><scope>import</scope>",
    "    </dependency>",
    "  </dependencies>",
    "</dependencyManagement>",
  ], "Design shape, using the example coordinate. settings.xml adds the Remediated repository with ${env.*} credentials.", { fontSize: 12 });
  addNotes(s, "Walk the two entries. The first is the remediated coordinate, the example used throughout, and it wins over the BOM for that one artifact. The second is the existing BOM import, unchanged, still setting every other version. The matching settings.xml has a server and a repository with the same id, lightwell-remediated, because that is how Maven pairs a credential with a URL; the username and password are environment references that Maven reads at build time. The exact rhlw version is the control: it fixes that one coordinate, and review of the pom change is what keeps it. This is the design shape from the appendix, not output from a run.");
}

{
  const s = S();
  addDiagramSlide(s, "LIGHTWELL · PYTHON LANE", "Curate on the low side, cross the gate", "lightwell-python-pin",
    "The remediated wheel is an ordinary input once locked; the high side never talks to Lightwell.");
  addNotes(s, "The Python lane changes on the low side, where the network is. pyproject.toml pins the package to the Lightwell index, uv lock records the remediated file's hash, and the curation step downloads exactly the hashed files the lock names. The provenance check runs here, before the bundle is signed, so a wheel without valid provenance never reaches the gate. Then it is an ordinary input: bundled with checksums and a detached signature, checked at the transfer gate, served from the internal mirror, and installed with no index and required hashes. The high side never contacts Lightwell, and it never holds the credential.");
}

{
  const s = S();
  addCodeSlide(s, "LIGHTWELL · PYTHON LANE", "One package from one index", "TOML", [
    "[project]",
    "dependencies = [",
    "    \"httpx==<remediated version from the index>\",",
    "]",
    "",
    "[[tool.uv.index]]",
    "name = \"lightwell-remediated\"",
    "url = \"https://packages.redhat.com/lightwell/python/remediated/simple\"",
    "explicit = true        # used only by packages that name it",
    "",
    "[tool.uv.sources]",
    "httpx = { index = \"lightwell-remediated\" }",
    "",
    "# credentials: UV_INDEX_LIGHTWELL_REMEDIATED_USERNAME / _PASSWORD",
    "# transitive packages: [tool.uv] override-dependencies (confirm with uv lock)",
  ], "Design shape. No .netrc: uv reads the index credential from environment variables.", { fontSize: 13 });
  addNotes(s, "uv can pin a single package to a named index while everything else resolves from the usual one. explicit true stops uv from using this index for any package that does not name it. The sources table points the one package at it. The credential comes from two environment variables derived from the index name, so nothing is written to disk. httpx is a direct dependency of the lane; for a transitive package such as starlette under FastAPI, the pin goes in override-dependencies, and you confirm with uv lock that the file resolves from the Lightwell index. CI runs uv lock --check so a refreshed lock cannot pull a same-named package from PyPI. The version is a placeholder: read the exact remediated version from the index listing.");
}

{
  const s = S();
  addDiagramSlide(s, "LIGHTWELL · PROVENANCE", "Hashes prove integrity; provenance proves origin", "lightwell-provenance",
    "cosign checks the SLSA provenance against published Red Hat keys; the cosign step needs only the files and the key.");
  addNotes(s, "A hash proves the file did not change after you locked it; it says nothing about who built it. Lightwell publishes SLSA provenance for both ecosystems. For a Java artifact, the jar sits next to a provenance.sigstore.json bundle, checked against the PNC Provenance Signing Key 1 public key with cosign verify-blob-attestation. For a Python wheel, the PEP 740 provenance comes from the Pulp Integrity API, is mapped to a DSSE envelope, and is checked against the Red Hat RELEASE3 key. The cosign step needs only the files and the public key; fetching the Python provenance needs the network and the credential, so that check runs on the low side. Be exact about what it proves: the provenance was signed by that key and its subject digest matches the artifact. Judging the builder and source it names takes a policy check. The keys are the trust root, so confirm their fingerprints from two Red Hat sources and keep them behind required review. The Python check passes --insecure-ignore-tlog because it skips the transparency log, so it carries no revocation or timestamp evidence; key rotation and review of the pinned key carry that weight instead.");
}

{
  const s = S();
  addDiagramSlide(s, "LIGHTWELL · RETEST", "Same pipeline, one new branch", "lightwell-retest",
    "If the scanner still keys the CVE on the upstream line, record a narrow exception with approver and expiry; the gate stays as strict.");
  addNotes(s, "The pin change is a commit, so the lane pipeline runs unchanged: tests, build, SBOM, scan gate, then emit-image and Chains signing. The SBOM is where you confirm the suffixed version shipped. The open question is the gate. If Scanner V4 keys the finding on the upstream version, it can report the CVE against the remediated build and break the run on a fixed component; whether it does is unconfirmed, so check it on your own deployment. If it does, record an exception and keep the gate as strict as it is. RHACS vulnerability exception management records a deferral or false positive with a scope, an expiry and an approver. Scope it to one CVE on one component in one image, because a broad exception would hide a later real vulnerability, and cite the Lightwell advisory. Confirm that the build-stage gate honours an approved exception before relying on it.");
}

{
  const s = S();
  addDiagramSlide(s, "LIGHTWELL · REDEPLOY", "Delivery moves a digest", "lightwell-redeploy",
    "Admission, Argo CD, Rollouts and the re-scan do not know the fix came from Lightwell.");
  addNotes(s, "Delivery moves image digests and never looks at dependency versions, so nothing here changes. The signed digest goes into a pull request against clavis-gitops, admission checks the trusted signer, Argo CD syncs, and Argo Rollouts runs the canary. A failed analysis aborts and leaves the old digest serving. After promotion, RHACS re-scans the running digest, and the loop closes for this CVE when the finding is gone, with the SBOM, scan result, signature and commit as evidence. The delivery modules in the tutorial are still being written; this follows the same design.");
}

{
  const s = S();
  addDiagramSlide(s, "LIGHTWELL · MAINTENANCE", "Keeping the pin current", "lightwell-renovate",
    "Follow newer fixes on the same line; leave the suffix only in a reviewed change.");
  addNotes(s, "A remediated pin is maintained like any other version, with two rules. First, Lightwell publishes newer fixes on the same line, rhlw-00002 after rhlw-00001, and Renovate can detect them and open a pull request that runs the same pipeline; the Lightwell documentation covers that configuration. Second, when an upstream release you can take ships the fix, move to it in a reviewed change, and stop automation from replacing the suffixed build with an upstream version on the same line that lacks the fix. Neither rule exists in the clavis Renovate configuration yet, so review those pull requests by hand, and give Renovate the registry credential only through a low-side hostRules entry.");
}

{
  const s = S();
  addDiagramSlide(s, "LIGHTWELL · TRUST MODELS", "Two signatures, two trust models", "signing-trust-roots",
    "Lightwell's provenance signature covers the dependency; the Chains signature covers the image built from it.");
  addNotes(s, "Two signatures, independent of each other: Lightwell's provenance covers the dependency Red Hat built, and Chains covers the image the lane built from it. A remediated dependency is checked against the first, and the image is admitted on the second. clavis signs with a key held in a Secret the pipeline cannot read, with the transparency log off, and RHACS checks the signer at admission; that works across an air gap at the cost of key custody. A connected target can sign keyless instead: a service account identity gets a short-lived Fulcio certificate, the signature is logged in Rekor, and Conforma checks policy. Nothing long-lived to guard, but the verifier needs the trust root and the log.");
}

{
  const s = S();
  addContentTitle(s, "LIGHTWELL · IMPLEMENTATION", "What the deployment needs first");
  addTwoColBullets(s, [
    "Membership covering Remediated for Maven and Python",
    "Registry service account for builds; API account optional",
    "Secrets created from the operator's shell, low side only",
    "Low-side egress to packages.redhat.com; high side unchanged",
  ], [
    "Java build strategy mounts the Secret as a build secret",
    "Python curation sets the uv index variables",
    "PNC and RELEASE3 public keys pinned for provenance checks",
    "RHACS exception path and Renovate rules documented",
  ], { fontSize: 16 });
  addNotes(s, "This is the checklist from the appendix. Membership that covers the Remediated tier for both ecosystems. A registry service account for the builds, and optionally the console account for the API. Secrets created by an operator from their own shell, in the low-side build namespace only, never in the GitOps repository and never on the high side. Egress from low-side build pods to packages.redhat.com, with the high side unchanged. On the build side, the Java strategy mounts the Secret as a build secret and the Python curation sets the uv index variables. The two provenance public keys pinned where the checks run. And two policies written down before the first pin: the RHACS exception path and the Renovate rules.");
}

{
  const s = S();
  addContentTitle(s, "LIGHTWELL · WHEN TO USE WHICH", "Lightwell decides the input; clavis decides what runs");
  addBullets(s, [
    "Upstream fix on a line you can take: Renovate and the plain clavis loop.",
    "Fix only on a line you cannot take: pin the Lightwell remediated build, same gates.",
    "Connected target, no long-lived keys wanted: keyless with Trusted Artifact Signer and Conforma.",
    "Air-gapped target: key-based signing with the log off, public key carried to the high side.",
    "No Nexus or Artifactory required: Maven reads several repositories; Python uses the curated mirror.",
  ], { fontSize: 16 });
  addNotes(s, "Close the section on the decision rules. If upstream has a fix you can take, you do not need Lightwell. If the fix exists only on a line you cannot move to, the remediated build is the fix, and it goes through the same gates. Keyless signing suits a connected target; key-based suits an air gap. And a repository manager is optional: it helps in production for one credential, caching and one endpoint, but Maven can read several repositories directly and the Python lane already has its curated mirror. The two compose: Lightwell decides what goes into the build, clavis decides whether the result is allowed to run.");
}

{
  const s = S();
  addDiagramSlide(s, "LIGHTWELL · BEYOND THE WORKSHOP", "Where clavis goes further", "lightwell-beyond-workshop",
    "The workshop proves the chain on one connected cluster; clavis carries it to a FIPS cluster and an air gap.");
  addNotes(s, "You do not need the Lightwell workshop for anything in this section, but people who have run it will ask how clavis compares. The middle column is common ground: pinned dependencies, an SBOM per image, a signed image by digest, Renovate configuration and Argo CD; in clavis, Renovate is configured but not running yet. The left column is what the workshop shows and clavis leaves out: keyless signing, a Conforma check, Trusted Profile Analyzer evidence, a verified base-image mirror and a hermetic Java build. The right column is what clavis adds. The Python lane builds on the high side with no network, after curation on the low side; the transfer gate is designed and ships as a stub today. The build follows FIPS constraints, and the site separates what OpenShift Local proves from what needs a FIPS cluster. roxctl image check stops a failing image before it is signed. Both projects check signatures at admission; clavis does it with RHACS against its key-based signer and guards the break-glass annotation with a ValidatingAdmissionPolicy. The scanner database loads without a network, and the design closes a finding only when the running digest is re-scanned clean; that post-delivery step is still being built.");
}

{
  const s = S();
  addContentTitle(s, "LIGHTWELL · BEYOND THE WORKSHOP", "How the two differ");
  addStatusTable(s, [
    { code: "Goal", name: "Teach the Red Hat supply-chain products", purpose: "Reference loop for FIPS and air-gapped clusters" },
    { code: "Apps", name: "One Java application", purpose: "Java lane plus an air-gapped Python lane" },
    { code: "Network", name: "Connected cluster", purpose: "Connected low side, disconnected high side" },
    { code: "Signing", name: "Keyless by default, key-based shown", purpose: "Key-based only, transparency log off" },
    { code: "Policy", name: "Conforma; signature checked at admission", purpose: "RHACS scan gate; RHACS signer check at admission" },
    { code: "Evidence", name: "Trusted Profile Analyzer, OSV, OpenVEX", purpose: "SBOM and signatures as referrer tags" },
    { code: "Deps", name: "In-cluster Nexus proxy", purpose: "Direct repositories; curated Python mirror" },
  ], { colW: [1.8, 4.9, 5.39] });
  addCaption(s, "Middle column: the Lightwell workshop. Right column: clavis.");
  addNotes(s, "Read across a few rows rather than all of them. The workshop teaches the Red Hat products on a connected cluster with one Java application. clavis is a reference loop for clusters that are FIPS and air-gapped, so it has a second, disconnected lane. It signs with a key and the transparency log off because there is no certificate authority or log to reach on the high side, and it uses RHACS in two places: the scan gate in the pipeline and the signer check at admission, where the workshop also verifies signatures. Evidence stays in the registry as referrer tags next to the image. Where you need keyless signing, Conforma, Trusted Profile Analyzer with VEX, or a verified base-image mirror, the workshop and the productized path cover them.");
}

{
  const s = S();
  addContentTitle(s, "CLOSING · TAKEAWAYS", "Key takeaways");
  addBullets(s, [
    "The loop is closed only when the running digest is re-scanned and the finding is gone.",
    "Key-based signing is what makes the air gap workable, because it needs no network.",
    "Emit after the gate keeps every signature meaningful.",
    "The line between what CRC proves and what a FIPS cluster proves is stated, not blurred.",
  ], { fontSize: 18 });
  addNotes(s, "Restate these in plain terms. First, a build-time scan is a point in time, so the loop closes when the running digest is re-scanned. Second, keyless signing needs Fulcio and Rekor and therefore network reach, while a key you hold works across an air gap, at the cost of key custody. Third, emitting only after the gate means a signature always implies the image passed. Fourth, two FIPS confirmations are deferred and labeled as such. Leave the clavis repository tab up for the QR code.");
}

{
  const s = S();
  addContentTitle(s, "CLOSING · REFERENCES AND Q&A", "References and where to go deeper");
  addBullets(s, [
    "The clavis repository: github.com/patterncatalyst/clavis, with the live tutorial site and demo scripts.",
    "Built on Tekton and Tekton Chains, Sigstore cosign, and Shipwright.",
    "Scanning and SBOMs from Red Hat Advanced Cluster Security (StackRox) and Syft (Anchore).",
    "Delivery with Argo CD and Argo Rollouts; runtimes on UBI, Quarkus, and FastAPI.",
  ], { fontSize: 17 });
  addNotes(s, "The repository is github.com/patterncatalyst/clavis, and the tutorial site walks every chapter and demo step. Credit goes to the upstream projects this pattern uses: Tekton and Tekton Chains for pipelines and signing, Sigstore cosign for key-based signatures, Red Hat Advanced Cluster Security and its upstream StackRox for scanning and admission, Syft from Anchore for SBOMs, Argo CD and Argo Rollouts for delivery, Shipwright for builds, Red Hat Universal Base Images, Quarkus, and FastAPI. Take questions now. Likely ones: why key-based cosign, how this is air-gapped on one node, whether CRC proves FIPS, and whether this replaces an existing pipeline. The answers are on the earlier slides.");
}

pres.writeFile({ fileName: OUT })
  .then(p => console.log("WROTE", p))
  .catch(e => { console.error(e); process.exit(1); });
