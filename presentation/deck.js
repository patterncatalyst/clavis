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
const OUT = require("path").join(__dirname, "clavis-r00.0.pptx");
const REV = "r00.0";

const pres = newDeck();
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
  ], { fontSize: 20 });
  addNotes(s, "Eight parts, in the order a fixed image travels. Orientation sets up the loop and the four repositories. Foundations covers the pinned versions that make every later step repeatable. The two lane sections cover the connected Java build and the air-gapped Python build. Integrity covers the SBOM, the scan gate, signing, and the line between what a CRC node can prove and what needs a FIPS cluster. Delivery covers admission, GitOps, and the canary. Then we run the walkthrough, and finish with where the pattern applies in the field. Roughly thirty minutes of concepts, twenty on the walkthrough, and a short close.");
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
    "Creates the build, delivery, and scanning namespaces, plus the registry, package mirror, and object store.",
    "Generates the Chains signing key with openssl and creates the roxctl token Secret; no value is printed.",
    "Watch for each operator reaching Succeeded and Central reporting a recent offline vulnerability database.",
  ], { fontSize: 17 });
  addNotes(s, "CRC is already running from the day-before checklist, so this step confirms and shows rather than starting cold. Show the node, the operators at Succeeded, and the in-cluster registry, mirror, and object store. Check that the two Secrets exist by name, and never print their values. Say that everything is pinned, so what you see is what the tutorial installs. If the cluster is cold, do not wait on it live; show the operator list and move on. The label for this step is CRC-provable.");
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
