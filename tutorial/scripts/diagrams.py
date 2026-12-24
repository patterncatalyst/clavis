#!/usr/bin/env python3
"""Specs for the module diagrams. Run from tutorial/: python3 scripts/diagrams.py [name...]

Each spec emits assets/diagrams/<name>.svg and <name>.excalidraw. Earlier
diagrams were generated before this file existed; new ones are added here so
they can be regenerated.
"""
import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).parent))
import generate_diagram as g  # noqa: E402

g.OUT = "assets/diagrams"


def lane_inputs():
    W = 1180
    bands = [
        {"x": 20, "y": 40, "w": 430, "h": 230, "label": "Connected side: clavis-java", "fill": "#fafafa"},
        {"x": 470, "y": 40, "w": 220, "h": 230, "label": "The boundary", "fill": "#fff8ef"},
        {"x": 710, "y": 40, "w": 450, "h": 230, "label": "Air-gapped side: clavis-python", "fill": "#fafafa"},
        {"x": 20, "y": 300, "w": 1140, "h": 110, "label": "The cluster: clavis-gitops", "fill": "#f1f5f9"},
    ]
    nodes = [
        {"x": 40, "y": 80, "w": 180, "h": 60, "style": "box", "lines": ["Shipwright build", "base pinned by digest"]},
        {"x": 250, "y": 80, "w": 180, "h": 60, "style": "box", "lines": ["Tekton: SBOM,", "scan gate, emit"]},
        {"x": 40, "y": 180, "w": 180, "h": 60, "style": "muted", "lines": ["Public registries", "and Maven Central"]},
        {"x": 250, "y": 180, "w": 180, "h": 60, "style": "box", "lines": ["Curate wheels", "hashed uv.lock, bundle"]},
        {"x": 490, "y": 120, "w": 180, "h": 80, "style": "accent", "lines": ["verify-bundle.sh", "signature first,", "then every checksum"]},
        {"x": 730, "y": 80, "w": 190, "h": 60, "style": "muted", "lines": ["Internal PyPI and", "registry mirrors only"]},
        {"x": 950, "y": 80, "w": 190, "h": 60, "style": "box", "lines": ["Offline build", "--no-index, hashed lock"]},
        {"x": 950, "y": 180, "w": 190, "h": 60, "style": "box", "lines": ["Tekton: SBOM,", "scan gate, emit"]},
        {"x": 40, "y": 335, "w": 250, "h": 55, "style": "ink", "lines": ["Operators and identities"]},
        {"x": 320, "y": 335, "w": 250, "h": 55, "style": "ink", "lines": ["Chains signing, RHACS"]},
        {"x": 600, "y": 335, "w": 250, "h": 55, "style": "ink", "lines": ["Argo CD and Rollouts"]},
        {"x": 880, "y": 335, "w": 260, "h": 55, "style": "ink", "lines": ["Observability"]},
    ]
    edges = [
        {"x1": 130, "y1": 180, "x2": 130, "y2": 140},
        {"x1": 220, "y1": 110, "x2": 250, "y2": 110},
        {"x1": 220, "y1": 210, "x2": 250, "y2": 210},
        {"x1": 430, "y1": 210, "x2": 490, "y2": 175, "amber": True},
        {"x1": 670, "y1": 145, "x2": 730, "y2": 120, "amber": True},
        {"x1": 920, "y1": 110, "x2": 950, "y2": 110},
        {"x1": 1045, "y1": 140, "x2": 1045, "y2": 180},
    ]
    g.emit("lane-inputs", W, 430, bands=bands, nodes=nodes, edges=edges)


def workstation_and_cluster():
    bands = [
        {"x": 20, "y": 40, "w": 1140, "h": 330, "label": "Your workstation (Linux or macOS, 12 vCPU and 32 GB free for the VM)", "fill": "#fafafa"},
        {"x": 470, "y": 80, "w": 670, "h": 270, "label": "OpenShift Local VM: single-node OpenShift 4.22", "fill": "#f1f5f9"},
    ]
    nodes = [
        {"x": 40, "y": 90, "w": 190, "h": 60, "style": "box", "lines": ["CLIs on your PATH", "oc tkn cosign roxctl ..."]},
        {"x": 250, "y": 90, "w": 190, "h": 60, "style": "box", "lines": ["The four repos", "cloned side by side"]},
        {"x": 40, "y": 190, "w": 400, "h": 60, "style": "accent", "lines": ["check-prereqs.sh, then oc", "every tool, the VM settings and the cluster"]},
        {"x": 40, "y": 290, "w": 400, "h": 50, "style": "muted", "lines": ["Pull secret, passed to crc start"]},
        {"x": 490, "y": 120, "w": 200, "h": 60, "style": "ink", "lines": ["Operators", "Pipelines, Shipwright, RHACS"]},
        {"x": 710, "y": 120, "w": 200, "h": 60, "style": "ink", "lines": ["Internal registry", "and PyPI mirror"]},
        {"x": 930, "y": 120, "w": 190, "h": 60, "style": "ink", "lines": ["Argo CD", "and Rollouts"]},
        {"x": 490, "y": 230, "w": 300, "h": 60, "style": "box", "lines": ["clavis: connected Java lane"]},
        {"x": 820, "y": 230, "w": 300, "h": 60, "style": "box", "lines": ["clavis-highside: air-gapped lane"]},
    ]
    edges = [
        {"x1": 345, "y1": 150, "x2": 345, "y2": 190},
        {"x1": 135, "y1": 150, "x2": 135, "y2": 190},
        {"x1": 440, "y1": 220, "x2": 470, "y2": 220, "amber": True},
        {"x1": 440, "y1": 315, "x2": 470, "y2": 315},
    ]
    g.emit("workstation-and-cluster", 1180, 390, bands=bands, nodes=nodes, edges=edges)


def tag_and_digest():
    bands = [
        {"x": 20, "y": 40, "w": 960, "h": 140, "label": "registry.access.redhat.com/ubi10/openjdk-25: every build is a new manifest", "fill": "#fafafa"},
    ]
    nodes = [
        {"x": 40, "y": 80, "w": 220, "h": 70, "style": "ghost", "lines": ["Earlier builds", "each with its own digest"]},
        {"x": 330, "y": 80, "w": 280, "h": 70, "style": "box", "lines": ["Build of 2026-12-20", "sha256:9b2952a5..."]},
        {"x": 680, "y": 80, "w": 280, "h": 70, "style": "box", "lines": ["Build of 2026-12-22", "sha256:3ba803c8..."]},
        {"x": 290, "y": 240, "w": 360, "h": 70, "style": "accent", "lines": ["Containerfile pin", "openjdk-25:1.24@sha256:9b2952a5..."]},
        {"x": 700, "y": 240, "w": 240, "h": 70, "style": "muted", "lines": ["Tag 1.24", "moved on each rebuild"]},
    ]
    edges = [
        {"x1": 470, "y1": 240, "x2": 470, "y2": 150, "amber": True, "label": "fixed"},
        {"x1": 820, "y1": 240, "x2": 820, "y2": 150, "label": "moves"},
        {"x1": 260, "y1": 115, "x2": 330, "y2": 115},
        {"x1": 610, "y1": 115, "x2": 680, "y2": 115},
    ]
    g.emit("tag-and-digest", 1000, 330, bands=bands, nodes=nodes, edges=edges)


def openssl_boundary():
    bands = [
        {"x": 20, "y": 40, "w": 460, "h": 290, "label": "pip install cryptography (manylinux wheel)", "fill": "#fafafa"},
        {"x": 520, "y": 40, "w": 460, "h": 290, "label": "--no-binary cryptography (built from the sdist)", "fill": "#fafafa"},
        {"x": 540, "y": 210, "w": 420, "h": 100, "label": "RHEL OpenSSL: the validated module", "fill": "#fff8ef"},
    ]
    nodes = [
        {"x": 60, "y": 90, "w": 380, "h": 70, "style": "box", "lines": ["cryptography/_rust.abi3.so", "site-packages"]},
        {"x": 60, "y": 220, "w": 380, "h": 70, "style": "muted", "lines": ["OpenSSL linked inside the .so", "outside the validated boundary"]},
        {"x": 560, "y": 90, "w": 380, "h": 70, "style": "box", "lines": ["cryptography/_rust.abi3.so", "compiled against openssl-devel"]},
        {"x": 560, "y": 245, "w": 380, "h": 50, "style": "accent", "lines": ["/usr/lib64/libcrypto.so.3 (openssl-libs RPM)"]},
    ]
    edges = [
        {"x1": 250, "y1": 160, "x2": 250, "y2": 220, "label": "static copy"},
        {"x1": 860, "y1": 160, "x2": 860, "y2": 245, "amber": True, "label": "dynamic link"},
    ]
    g.emit("openssl-boundary", 1000, 350, bands=bands, nodes=nodes, edges=edges)


def platform_bootstrap_order():
    bands = [
        {"x": 20, "y": 40, "w": 1160, "h": 120, "label": "Guards and identities first", "fill": "#fafafa"},
        {"x": 20, "y": 190, "w": 1160, "h": 120, "label": "Then what they guard", "fill": "#fafafa"},
    ]
    nodes = [
        {"x": 40, "y": 75, "w": 250, "h": 65, "style": "box", "lines": ["1. RHACS admission policy", "before the RHACS operator"]},
        {"x": 330, "y": 75, "w": 250, "h": 65, "style": "box", "lines": ["2. Pinned operators", "GitOps, Pipelines, RHACS"]},
        {"x": 620, "y": 75, "w": 250, "h": 65, "style": "box", "lines": ["3. Build strategy", "and the tool record"]},
        {"x": 910, "y": 75, "w": 250, "h": 65, "style": "box", "lines": ["4. Release admins", "may write the record"]},
        {"x": 910, "y": 225, "w": 250, "h": 65, "style": "accent", "lines": ["5. Tool images built", "digests recorded"]},
        {"x": 620, "y": 225, "w": 250, "h": 65, "style": "box", "lines": ["6. Infrastructure", "rendered with the digests"]},
        {"x": 330, "y": 225, "w": 250, "h": 65, "style": "box", "lines": ["7. Signing key", "and registry credentials"]},
        {"x": 40, "y": 225, "w": 250, "h": 65, "style": "box", "lines": ["8. StackRox offline", "trusts the public key"]},
        {"x": 40, "y": 340, "w": 1120, "h": 55, "style": "ink", "lines": ["Checkpoint: verify-tool-images.sh, verify-airgap.sh, verify-stackrox.sh"]},
    ]
    edges = [
        {"x1": 290, "y1": 107, "x2": 330, "y2": 107},
        {"x1": 580, "y1": 107, "x2": 620, "y2": 107},
        {"x1": 870, "y1": 107, "x2": 910, "y2": 107},
        {"x1": 1035, "y1": 140, "x2": 1035, "y2": 225, "amber": True},
        {"x1": 910, "y1": 257, "x2": 870, "y2": 257},
        {"x1": 620, "y1": 257, "x2": 580, "y2": 257},
        {"x1": 330, "y1": 257, "x2": 290, "y2": 257},
        {"x1": 165, "y1": 290, "x2": 165, "y2": 340},
    ]
    g.emit("platform-bootstrap-order", 1200, 415, bands=bands, nodes=nodes, edges=edges)


def sbom_tag_by_digest():
    bands = [
        {"x": 20, "y": 40, "w": 1060, "h": 300, "label": "Repository clavis/clavis-java in the internal registry", "fill": "#fafafa"},
    ]
    nodes = [
        {"x": 330, "y": 80, "w": 440, "h": 65, "style": "accent", "lines": ["Image manifest", "sha256:f4443d5a..."]},
        {"x": 840, "y": 80, "w": 220, "h": 65, "style": "muted", "lines": ["Tag 538e086...", "the commit; moves on rebuild"]},
        {"x": 40, "y": 240, "w": 320, "h": 70, "style": "box", "lines": ["sha256-f4443d5a....sbom", "SPDX SBOM, pushed by syft-sbom"]},
        {"x": 390, "y": 240, "w": 320, "h": 70, "style": "box", "lines": ["sha256-f4443d5a....sig", "signature, pushed by Chains"]},
        {"x": 740, "y": 240, "w": 320, "h": 70, "style": "box", "lines": ["sha256-f4443d5a....att", "provenance, pushed by Chains"]},
    ]
    edges = [
        {"x1": 200, "y1": 240, "x2": 420, "y2": 145, "amber": True},
        {"x1": 550, "y1": 240, "x2": 550, "y2": 145, "amber": True, "label": "tag named by the digest"},
        {"x1": 900, "y1": 240, "x2": 680, "y2": 145, "amber": True},
        {"x1": 840, "y1": 112, "x2": 770, "y2": 112},
    ]
    g.emit("sbom-tag-by-digest", 1100, 360, bands=bands, nodes=nodes, edges=edges)


def scan_gate_decision():
    bands = [
        {"x": 20, "y": 40, "w": 1140, "h": 330, "label": "One scan-gate run", "fill": "#fafafa"},
        {"x": 330, "y": 70, "w": 470, "h": 150, "label": "RHACS Central (offline vulnerability data)", "fill": "#f1f5f9"},
    ]
    nodes = [
        {"x": 40, "y": 110, "w": 250, "h": 70, "style": "box", "lines": ["roxctl image check", "repo@sha256:..."]},
        {"x": 350, "y": 110, "w": 200, "h": 70, "style": "ink", "lines": ["Scanner V4", "packages and CVEs"]},
        {"x": 580, "y": 110, "w": 200, "h": 70, "style": "ink", "lines": ["Build-stage policies", "enforced ones decide"]},
        {"x": 860, "y": 90, "w": 280, "h": 70, "style": "muted", "lines": ["No enforced violation", "exit 0, emit-image runs"]},
        {"x": 860, "y": 190, "w": 280, "h": 70, "style": "accent", "lines": ["Enforced violation", "exit 1, emit-image skipped"]},
        {"x": 330, "y": 280, "w": 470, "h": 60, "style": "ghost", "lines": ["No enforced build-stage policy at all: every image passes"]},
    ]
    edges = [
        {"x1": 290, "y1": 145, "x2": 350, "y2": 145},
        {"x1": 550, "y1": 145, "x2": 580, "y2": 145},
        {"x1": 780, "y1": 130, "x2": 860, "y2": 125},
        {"x1": 780, "y1": 160, "x2": 860, "y2": 225, "amber": True},
        {"x1": 680, "y1": 180, "x2": 680, "y2": 280},
    ]
    g.emit("scan-gate-decision", 1180, 390, bands=bands, nodes=nodes, edges=edges)


def chains_sign_verify():
    bands = [
        {"x": 20, "y": 40, "w": 360, "h": 300, "label": "openshift-pipelines", "fill": "#fafafa"},
        {"x": 420, "y": 40, "w": 360, "h": 300, "label": "Internal registry: clavis/clavis-java", "fill": "#fafafa"},
        {"x": 820, "y": 40, "w": 360, "h": 300, "label": "Verifiers (public key only)", "fill": "#fafafa"},
    ]
    nodes = [
        {"x": 40, "y": 80, "w": 320, "h": 65, "style": "box", "lines": ["Succeeded PipelineRun", "IMAGE_URL, IMAGE_DIGEST"]},
        {"x": 40, "y": 180, "w": 320, "h": 65, "style": "accent", "lines": ["Chains controller", "signs with x509.pem"]},
        {"x": 40, "y": 270, "w": 320, "h": 50, "style": "muted", "lines": ["Secret signing-secrets: x509.pem, cosign.pub"]},
        {"x": 440, "y": 80, "w": 320, "h": 55, "style": "box", "lines": ["Image sha256:f4443d5a..."]},
        {"x": 440, "y": 170, "w": 320, "h": 55, "style": "box", "lines": ["sha256-f4443d5a....sig", "signature"]},
        {"x": 440, "y": 255, "w": 320, "h": 55, "style": "box", "lines": ["sha256-f4443d5a....att", "SLSA provenance of the run"]},
        {"x": 840, "y": 120, "w": 320, "h": 65, "style": "ink", "lines": ["cosign verify, verify-attestation", "verify-signing.sh"]},
        {"x": 840, "y": 230, "w": 320, "h": 65, "style": "ink", "lines": ["RHACS admission", "clavis-chains integration"]},
    ]
    edges = [
        {"x1": 200, "y1": 145, "x2": 200, "y2": 180},
        {"x1": 200, "y1": 270, "x2": 200, "y2": 245},
        {"x1": 360, "y1": 200, "x2": 440, "y2": 197, "amber": True},
        {"x1": 360, "y1": 230, "x2": 440, "y2": 282, "amber": True},
        {"x1": 840, "y1": 152, "x2": 760, "y2": 197},
        {"x1": 840, "y1": 262, "x2": 760, "y2": 197},
    ]
    g.emit("chains-sign-verify", 1200, 360, bands=bands, nodes=nodes, edges=edges)


def admission_paths():
    bands = [
        {"x": 20, "y": 40, "w": 1160, "h": 380, "label": "A Deployment created in clavis-apps", "fill": "#fafafa"},
    ]
    nodes = [
        {"x": 40, "y": 80, "w": 260, "h": 60, "style": "box", "lines": ["Image signed by the Chains key", "by digest"]},
        {"x": 40, "y": 190, "w": 260, "h": 60, "style": "box", "lines": ["Image without that signature"]},
        {"x": 40, "y": 300, "w": 260, "h": 70, "style": "box", "lines": ["Break-glass annotation", "admission.stackrox.io/break-glass"]},
        {"x": 370, "y": 300, "w": 300, "h": 70, "style": "ink", "lines": ["ValidatingAdmissionPolicy", "only clavis-release-admins"]},
        {"x": 370, "y": 80, "w": 300, "h": 170, "style": "ink", "lines": ["RHACS admission webhook", "signature verified by clavis-chains?", "fails closed"]},
        {"x": 750, "y": 80, "w": 400, "h": 60, "style": "muted", "lines": ["Admitted, pod runs"]},
        {"x": 750, "y": 190, "w": 400, "h": 60, "style": "accent", "lines": ["Denied: clavis: image not signed by the Chains key"]},
        {"x": 750, "y": 300, "w": 400, "h": 70, "style": "accent", "lines": ["Anyone else: denied", "release admin: RHACS check bypassed"]},
    ]
    edges = [
        {"x1": 300, "y1": 110, "x2": 370, "y2": 110},
        {"x1": 300, "y1": 220, "x2": 370, "y2": 220},
        {"x1": 300, "y1": 335, "x2": 370, "y2": 335},
        {"x1": 670, "y1": 110, "x2": 750, "y2": 110},
        {"x1": 670, "y1": 220, "x2": 750, "y2": 220, "amber": True},
        {"x1": 670, "y1": 335, "x2": 750, "y2": 335, "amber": True},
    ]
    g.emit("admission-paths", 1200, 440, bands=bands, nodes=nodes, edges=edges)


def lightwell_fit():
    bands = [
        {"x": 20, "y": 40, "w": 470, "h": 380, "label": "Lightwell supplies the fixed input", "fill": "#fafafa"},
        {"x": 530, "y": 40, "w": 650, "h": 380, "label": "clavis builds, gates, signs, admits", "fill": "#fafafa"},
    ]
    nodes = [
        {"x": 40, "y": 80, "w": 430, "h": 70, "style": "box", "lines": ["Upstream release line you run", "CVE, no fix on that line"]},
        {"x": 40, "y": 200, "w": 430, "h": 70, "style": "accent", "lines": ["Remediated build, same line", "version suffix .rhlw-NNNNN"]},
        {"x": 40, "y": 320, "w": 430, "h": 70, "style": "ink", "lines": ["Advisory for that coordinate", "OSV record and OpenVEX"]},
        {"x": 560, "y": 80, "w": 280, "h": 70, "style": "box", "lines": ["Internal repository", "proxy (Java) or mirror (Python)"]},
        {"x": 880, "y": 80, "w": 280, "h": 70, "style": "box", "lines": ["Lane build", "pinned version, SBOM"]},
        {"x": 880, "y": 200, "w": 280, "h": 70, "style": "ink", "lines": ["RHACS scan gate", "roxctl image check"]},
        {"x": 880, "y": 320, "w": 280, "h": 70, "style": "muted", "lines": ["Chains signs, admission", "admits by digest"]},
    ]
    edges = [
        {"x1": 255, "y1": 150, "x2": 255, "y2": 200, "label": "backport"},
        {"x1": 470, "y1": 235, "x2": 560, "y2": 115},
        {"x1": 840, "y1": 115, "x2": 880, "y2": 115},
        {"x1": 1020, "y1": 150, "x2": 1020, "y2": 200},
        {"x1": 1020, "y1": 270, "x2": 1020, "y2": 320},
        {"x1": 470, "y1": 355, "x2": 880, "y2": 255, "label": "read by the scanner?", "amber": True},
    ]
    g.emit("lightwell-fit", 1200, 440, bands=bands, nodes=nodes, edges=edges)


def signing_trust_roots():
    bands = [
        {"x": 20, "y": 40, "w": 1160, "h": 160, "label": "Keyless (the Lightwell workshop default)", "fill": "#fafafa"},
        {"x": 20, "y": 230, "w": 1160, "h": 160, "label": "Key-based (clavis)", "fill": "#fafafa"},
    ]
    nodes = [
        {"x": 40, "y": 90, "w": 250, "h": 80, "style": "box", "lines": ["Build identity", "Kubernetes service account"]},
        {"x": 340, "y": 90, "w": 250, "h": 80, "style": "ink", "lines": ["Fulcio short-lived cert", "Rekor transparency log"]},
        {"x": 640, "y": 90, "w": 250, "h": 80, "style": "box", "lines": ["Signature and", "attestation in registry"]},
        {"x": 940, "y": 90, "w": 220, "h": 80, "style": "muted", "lines": ["Conforma (ec)", "policy check"]},
        {"x": 40, "y": 280, "w": 250, "h": 80, "style": "box", "lines": ["Long-lived x509 key", "Secret in openshift-pipelines"]},
        {"x": 340, "y": 280, "w": 250, "h": 80, "style": "ink", "lines": ["Tekton Chains signs", "transparency log off"]},
        {"x": 640, "y": 280, "w": 250, "h": 80, "style": "box", "lines": ["Signature and", "attestation in registry"]},
        {"x": 940, "y": 280, "w": 220, "h": 80, "style": "muted", "lines": ["RHACS trusted", "signer at admission"]},
    ]
    edges = [
        {"x1": 290, "y1": 130, "x2": 340, "y2": 130},
        {"x1": 590, "y1": 130, "x2": 640, "y2": 130},
        {"x1": 890, "y1": 130, "x2": 940, "y2": 130},
        {"x1": 290, "y1": 320, "x2": 340, "y2": 320},
        {"x1": 590, "y1": 320, "x2": 640, "y2": 320},
        {"x1": 890, "y1": 320, "x2": 940, "y2": 320},
    ]
    g.emit("signing-trust-roots", 1200, 410, bands=bands, nodes=nodes, edges=edges)


SPECS = {
    "lane-inputs": lane_inputs,
    "workstation-and-cluster": workstation_and_cluster,
    "tag-and-digest": tag_and_digest,
    "openssl-boundary": openssl_boundary,
    "platform-bootstrap-order": platform_bootstrap_order,
    "sbom-tag-by-digest": sbom_tag_by_digest,
    "scan-gate-decision": scan_gate_decision,
    "chains-sign-verify": chains_sign_verify,
    "admission-paths": admission_paths,
    "lightwell-fit": lightwell_fit,
    "signing-trust-roots": signing_trust_roots,
}

if __name__ == "__main__":
    for name in sys.argv[1:] or SPECS:
        SPECS[name]()
        print(f"wrote {g.OUT}/{name}.svg and .excalidraw")
