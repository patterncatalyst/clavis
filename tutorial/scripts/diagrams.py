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
        {"x": 250, "y": 180, "w": 180, "h": 60, "style": "box", "lines": ["make-bundle.sh", "every input, signed"]},
        {"x": 490, "y": 120, "w": 180, "h": 80, "style": "accent", "lines": ["ingest-bundle.sh", "signature first,", "then every checksum"]},
        {"x": 730, "y": 80, "w": 190, "h": 60, "style": "muted", "lines": ["Verified bundle only", "bases + source image"]},
        {"x": 950, "y": 80, "w": 190, "h": 60, "style": "box", "lines": ["Hermetic build", "no network, hashed lock"]},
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


def lightwell_loop_branch():
    bands = [{"x": 20, "y": 40, "w": 1160, "h": 400, "label": "One remediation pass", "fill": "#fafafa"}]
    nodes = [
        {"x": 40, "y": 190, "w": 200, "h": 70, "style": "box", "lines": ["CVE reported", "on a shipped package"]},
        {"x": 290, "y": 180, "w": 230, "h": 90, "style": "ink", "lines": ["Fixed upstream", "on a line you", "can take?"]},
        {"x": 580, "y": 70, "w": 260, "h": 70, "style": "box", "lines": ["Renovate bumps", "to the upstream fix"]},
        {"x": 580, "y": 310, "w": 260, "h": 70, "style": "accent", "lines": ["Pin the Lightwell", "remediated build (.rhlw)"]},
        {"x": 900, "y": 190, "w": 260, "h": 70, "style": "muted", "lines": ["Same path from here", "build, gate, sign, deliver"]},
    ]
    edges = [
        {"x1": 240, "y1": 225, "x2": 290, "y2": 225},
        {"x1": 405, "y1": 180, "x2": 580, "y2": 105, "label": "yes"},
        {"x1": 405, "y1": 270, "x2": 580, "y2": 345, "label": "no", "amber": True},
        {"x1": 840, "y1": 105, "x2": 900, "y2": 210},
        {"x1": 840, "y1": 345, "x2": 900, "y2": 240},
    ]
    g.emit("lightwell-loop-branch", 1200, 460, bands=bands, nodes=nodes, edges=edges)


def lightwell_repo_tiers():
    bands = [{"x": 20, "y": 40, "w": 1160, "h": 330, "label": "Three repositories per ecosystem", "fill": "#fafafa"}]
    nodes = [
        {"x": 40, "y": 90, "w": 320, "h": 110, "style": "box", "lines": ["Validated", "upstream versions, rebuilt", "5.3.17"]},
        {"x": 410, "y": 90, "w": 320, "h": 110, "style": "accent", "lines": ["Remediated", "backported fixes, same line", "5.3.17.rhlw-00001"]},
        {"x": 840, "y": 90, "w": 320, "h": 110, "style": "ink", "lines": ["Predisclosure", "fixes not yet public", "5.3.17.rhlw-00001-n0001"]},
        {"x": 410, "y": 260, "w": 320, "h": 70, "style": "muted", "lines": ["Next fix on the same line", "5.3.17.rhlw-00002"]},
    ]
    edges = [
        {"x1": 840, "y1": 160, "x2": 730, "y2": 160, "label": "promoted", "amber": True},
        {"x1": 570, "y1": 200, "x2": 570, "y2": 260},
    ]
    g.emit("lightwell-repo-tiers", 1200, 390, bands=bands, nodes=nodes, edges=edges)


def lightwell_access_model():
    bands = [
        {"x": 20, "y": 40, "w": 1160, "h": 170, "label": "Build tools: registry service account", "fill": "#fafafa"},
        {"x": 20, "y": 240, "w": 1160, "h": 170, "label": "Automation: Hybrid Console service account", "fill": "#fafafa"},
    ]
    nodes = [
        {"x": 40, "y": 90, "w": 260, "h": 90, "style": "box", "lines": ["Username <number>|<name>", "and token"]},
        {"x": 360, "y": 90, "w": 300, "h": 90, "style": "ink", "lines": ["Cluster Secret, created", "from the operator's shell"]},
        {"x": 720, "y": 90, "w": 420, "h": 90, "style": "muted", "lines": ["packages.redhat.com/lightwell", "Maven and Python repositories, basic auth"]},
        {"x": 40, "y": 290, "w": 260, "h": 90, "style": "box", "lines": ["Client ID and secret", "group role: Repositories viewer"]},
        {"x": 360, "y": 290, "w": 300, "h": 90, "style": "ink", "lines": ["sso.redhat.com", "client_credentials, ~15 min token"]},
        {"x": 720, "y": 290, "w": 420, "h": 90, "style": "muted", "lines": ["console.redhat.com Lightwell API", "package versions, advisories"]},
    ]
    edges = [
        {"x1": 300, "y1": 135, "x2": 360, "y2": 135},
        {"x1": 660, "y1": 135, "x2": 720, "y2": 135},
        {"x1": 300, "y1": 335, "x2": 360, "y2": 335},
        {"x1": 660, "y1": 335, "x2": 720, "y2": 335, "label": "bearer"},
    ]
    g.emit("lightwell-access-model", 1200, 430, bands=bands, nodes=nodes, edges=edges)


def lightwell_find_candidate():
    bands = [{"x": 20, "y": 40, "w": 1160, "h": 360, "label": "Is there a remediated build for what we ship?", "fill": "#fafafa"}]
    nodes = [
        {"x": 40, "y": 140, "w": 300, "h": 90, "style": "box", "lines": ["Shipped versions", "uv.lock, mvn dependency:list"]},
        {"x": 420, "y": 80, "w": 340, "h": 80, "style": "ink", "lines": ["Repository listing", "simple index, maven-metadata.xml"]},
        {"x": 420, "y": 210, "w": 340, "h": 80, "style": "ink", "lines": ["Lightwell API", "package_versions, resolves_cve_id"]},
        {"x": 840, "y": 140, "w": 320, "h": 90, "style": "accent", "lines": ["Candidate on the shipped line", "2.21.8 -> 2.21.8.rhlw-00001"]},
        {"x": 840, "y": 290, "w": 320, "h": 80, "style": "muted", "lines": ["Advisory confirms the CVE", "OSV fixed event, OpenVEX"]},
    ]
    edges = [
        {"x1": 340, "y1": 170, "x2": 420, "y2": 120},
        {"x1": 340, "y1": 200, "x2": 420, "y2": 250},
        {"x1": 760, "y1": 120, "x2": 840, "y2": 170},
        {"x1": 760, "y1": 250, "x2": 840, "y2": 200},
        {"x1": 1000, "y1": 230, "x2": 1000, "y2": 290},
    ]
    g.emit("lightwell-find-candidate", 1200, 420, bands=bands, nodes=nodes, edges=edges)


def lightwell_java_pin():
    bands = [
        {"x": 20, "y": 40, "w": 560, "h": 360, "label": "clavis-java source", "fill": "#fafafa"},
        {"x": 620, "y": 40, "w": 560, "h": 360, "label": "Build pod (Shipwright, buildah)", "fill": "#fafafa"},
    ]
    nodes = [
        {"x": 40, "y": 80, "w": 520, "h": 80, "style": "accent", "lines": ["pom.xml dependencyManagement", "explicit entry: library at .rhlw version"]},
        {"x": 40, "y": 190, "w": 520, "h": 80, "style": "box", "lines": ["Quarkus BOM import", "still sets every other version"]},
        {"x": 40, "y": 300, "w": 520, "h": 80, "style": "box", "lines": ["settings.xml", "Remediated repository, ${env.*} credentials"]},
        {"x": 640, "y": 80, "w": 520, "h": 80, "style": "ink", "lines": ["RUN --mount=type=secret", "credentials never enter a layer"]},
        {"x": 640, "y": 190, "w": 250, "h": 80, "style": "muted", "lines": ["Maven Central", "everything else"]},
        {"x": 910, "y": 190, "w": 250, "h": 80, "style": "muted", "lines": ["Lightwell Remediated", "the .rhlw jar"]},
        {"x": 640, "y": 300, "w": 520, "h": 80, "style": "box", "lines": ["mvn package", "image carries the remediated jar"]},
    ]
    edges = [
        {"x1": 560, "y1": 120, "x2": 640, "y2": 120},
        {"x1": 560, "y1": 340, "x2": 640, "y2": 130},
        {"x1": 765, "y1": 160, "x2": 765, "y2": 190},
        {"x1": 1035, "y1": 160, "x2": 1035, "y2": 190},
        {"x1": 765, "y1": 270, "x2": 765, "y2": 300},
        {"x1": 1035, "y1": 270, "x2": 1035, "y2": 300},
    ]
    g.emit("lightwell-java-pin", 1200, 420, bands=bands, nodes=nodes, edges=edges)


def lightwell_python_pin():
    bands = [
        {"x": 20, "y": 40, "w": 560, "h": 380, "label": "Low side (connected)", "fill": "#fafafa"},
        {"x": 620, "y": 40, "w": 560, "h": 380, "label": "High side (air-gapped)", "fill": "#fafafa"},
    ]
    nodes = [
        {"x": 40, "y": 80, "w": 520, "h": 70, "style": "accent", "lines": ["pyproject.toml: pin or override", "package from the Lightwell index"]},
        {"x": 40, "y": 175, "w": 520, "h": 70, "style": "box", "lines": ["uv lock", "records the remediated file hashes"]},
        {"x": 40, "y": 270, "w": 250, "h": 70, "style": "box", "lines": ["Download the", "hashed files"]},
        {"x": 310, "y": 270, "w": 250, "h": 70, "style": "ink", "lines": ["Provenance check", "PEP 740, RELEASE3 key"]},
        {"x": 40, "y": 355, "w": 520, "h": 50, "style": "box", "lines": ["Bundle, SHA256SUMS, detached signature"]},
        {"x": 640, "y": 80, "w": 520, "h": 70, "style": "ink", "lines": ["Transfer gate", "signature, then every checksum"]},
        {"x": 640, "y": 190, "w": 520, "h": 70, "style": "box", "lines": ["Internal PyPI mirror", "flat directory, find-links"]},
        {"x": 640, "y": 300, "w": 520, "h": 80, "style": "muted", "lines": ["uv pip install --no-index", "--require-hashes (AIRGAP=1)"]},
    ]
    edges = [
        {"x1": 300, "y1": 150, "x2": 300, "y2": 175},
        {"x1": 165, "y1": 245, "x2": 165, "y2": 270},
        {"x1": 290, "y1": 305, "x2": 310, "y2": 305},
        {"x1": 435, "y1": 340, "x2": 435, "y2": 355},
        {"x1": 560, "y1": 380, "x2": 640, "y2": 115, "amber": True},
        {"x1": 900, "y1": 150, "x2": 900, "y2": 190},
        {"x1": 900, "y1": 260, "x2": 900, "y2": 300},
    ]
    g.emit("lightwell-python-pin", 1200, 440, bands=bands, nodes=nodes, edges=edges)


def lightwell_provenance():
    bands = [
        {"x": 20, "y": 40, "w": 1160, "h": 160, "label": "Java artifact", "fill": "#fafafa"},
        {"x": 20, "y": 230, "w": 1160, "h": 160, "label": "Python wheel", "fill": "#fafafa"},
    ]
    nodes = [
        {"x": 40, "y": 90, "w": 300, "h": 80, "style": "box", "lines": ["<artifact>-<version>.jar", ".provenance.sigstore.json"]},
        {"x": 400, "y": 90, "w": 300, "h": 80, "style": "ink", "lines": ["PNC Provenance", "Signing Key 1 (public)"]},
        {"x": 760, "y": 90, "w": 400, "h": 80, "style": "muted", "lines": ["cosign verify-blob-attestation", "SLSA provenance, subject digest"]},
        {"x": 40, "y": 280, "w": 300, "h": 80, "style": "box", "lines": ["Wheel plus provenance", "Pulp Integrity API (PEP 740)"]},
        {"x": 400, "y": 280, "w": 300, "h": 80, "style": "ink", "lines": ["DSSE envelope", "Red Hat RELEASE3 key"]},
        {"x": 760, "y": 280, "w": 400, "h": 80, "style": "muted", "lines": ["cosign verify-blob-attestation", "SLSA provenance, wheel digest"]},
    ]
    edges = [
        {"x1": 340, "y1": 130, "x2": 400, "y2": 130},
        {"x1": 700, "y1": 130, "x2": 760, "y2": 130},
        {"x1": 340, "y1": 320, "x2": 400, "y2": 320},
        {"x1": 700, "y1": 320, "x2": 760, "y2": 320},
    ]
    g.emit("lightwell-provenance", 1200, 410, bands=bands, nodes=nodes, edges=edges)


def lightwell_retest():
    bands = [{"x": 20, "y": 40, "w": 1160, "h": 350, "label": "Retest: the lane pipeline, unchanged", "fill": "#fafafa"}]
    nodes = [
        {"x": 40, "y": 90, "w": 190, "h": 70, "style": "box", "lines": ["Unit and", "contract tests"]},
        {"x": 260, "y": 90, "w": 190, "h": 70, "style": "box", "lines": ["Build", "by commit"]},
        {"x": 480, "y": 90, "w": 190, "h": 70, "style": "box", "lines": ["SBOM", "shows .rhlw"]},
        {"x": 700, "y": 90, "w": 220, "h": 70, "style": "ink", "lines": ["RHACS scan gate", "roxctl image check"]},
        {"x": 960, "y": 90, "w": 200, "h": 70, "style": "muted", "lines": ["emit-image,", "Chains signs"]},
        {"x": 620, "y": 270, "w": 380, "h": 90, "style": "accent", "lines": ["Still flagged on the upstream line?", "exception with approver, expiry,", "advisory reference"]},
        {"x": 40, "y": 270, "w": 480, "h": 90, "style": "box", "lines": ["Failed tests or a new finding", "stop the run: fix the pin, run again"]},
    ]
    edges = [
        {"x1": 230, "y1": 125, "x2": 260, "y2": 125},
        {"x1": 450, "y1": 125, "x2": 480, "y2": 125},
        {"x1": 670, "y1": 125, "x2": 700, "y2": 125},
        {"x1": 920, "y1": 125, "x2": 960, "y2": 125, "label": "pass"},
        {"x1": 810, "y1": 160, "x2": 810, "y2": 270, "label": "fail", "amber": True},
        {"x1": 960, "y1": 270, "x2": 890, "y2": 160, "label": "re-run gate"},
        {"x1": 135, "y1": 160, "x2": 135, "y2": 270, "amber": True},
    ]
    g.emit("lightwell-retest", 1200, 410, bands=bands, nodes=nodes, edges=edges)


def lightwell_redeploy():
    bands = [{"x": 20, "y": 40, "w": 1160, "h": 340, "label": "Redeploy by digest", "fill": "#fafafa"}]
    nodes = [
        {"x": 40, "y": 90, "w": 240, "h": 80, "style": "box", "lines": ["Signed digest", "from the lane run"]},
        {"x": 320, "y": 90, "w": 260, "h": 80, "style": "box", "lines": ["Pull request to", "clavis-gitops: new digest"]},
        {"x": 620, "y": 90, "w": 240, "h": 80, "style": "ink", "lines": ["Admission:", "trusted signer"]},
        {"x": 900, "y": 90, "w": 260, "h": 80, "style": "box", "lines": ["Argo CD sync,", "Rollouts canary"]},
        {"x": 40, "y": 260, "w": 340, "h": 80, "style": "accent", "lines": ["Canary fails analysis:", "Rollouts aborts, old digest stays"]},
        {"x": 460, "y": 260, "w": 380, "h": 80, "style": "box", "lines": ["Loop closed for this CVE", "SBOM, scan, signature, commit"]},
        {"x": 900, "y": 260, "w": 260, "h": 80, "style": "muted", "lines": ["Re-scan the running", "digest: finding gone"]},
    ]
    edges = [
        {"x1": 280, "y1": 130, "x2": 320, "y2": 130},
        {"x1": 580, "y1": 130, "x2": 620, "y2": 130},
        {"x1": 860, "y1": 130, "x2": 900, "y2": 130},
        {"x1": 1030, "y1": 170, "x2": 1030, "y2": 260, "label": "promote"},
        {"x1": 940, "y1": 170, "x2": 300, "y2": 260, "label": "abort", "amber": True},
        {"x1": 900, "y1": 300, "x2": 840, "y2": 300},
    ]
    g.emit("lightwell-redeploy", 1200, 400, bands=bands, nodes=nodes, edges=edges)


def lightwell_renovate():
    bands = [{"x": 20, "y": 40, "w": 1160, "h": 300, "label": "Keeping the pin current", "fill": "#fafafa"}]
    nodes = [
        {"x": 40, "y": 100, "w": 260, "h": 80, "style": "accent", "lines": ["Pinned", "5.3.39.rhlw-00001"]},
        {"x": 360, "y": 100, "w": 300, "h": 80, "style": "box", "lines": ["Renovate sees", "5.3.39.rhlw-00002"]},
        {"x": 720, "y": 100, "w": 440, "h": 80, "style": "muted", "lines": ["Pull request: same lane pipeline,", "same gate, same delivery"]},
        {"x": 360, "y": 230, "w": 300, "h": 80, "style": "box", "lines": ["Upstream line you can", "now take ships the fix"]},
        {"x": 720, "y": 230, "w": 440, "h": 80, "style": "ink", "lines": ["Move off the suffix in a review;", "never to a lower upstream version"]},
    ]
    edges = [
        {"x1": 300, "y1": 140, "x2": 360, "y2": 140},
        {"x1": 660, "y1": 140, "x2": 720, "y2": 140},
        {"x1": 170, "y1": 180, "x2": 360, "y2": 270},
        {"x1": 660, "y1": 270, "x2": 720, "y2": 270},
    ]
    g.emit("lightwell-renovate", 1200, 360, bands=bands, nodes=nodes, edges=edges)


def lightwell_beyond_workshop():
    bands = [
        {"x": 20, "y": 40, "w": 360, "h": 470, "label": "Workshop only", "fill": "#fafafa"},
        {"x": 400, "y": 40, "w": 360, "h": 470, "label": "Both", "fill": "#fafafa"},
        {"x": 780, "y": 40, "w": 400, "h": 470, "label": "clavis adds", "fill": "#fff7ed"},
    ]
    col = lambda x, w, items, style: [
        {"x": x, "y": 80 + i * 70, "w": w, "h": 56, "style": style, "lines": ln} for i, ln in enumerate(items)
    ]
    nodes = (
        col(40, 320, [
            ["Keyless signing", "Trusted Artifact Signer, Rekor"],
            ["Conforma policy check", "in the pipeline"],
            ["Trusted Profile Analyzer", "SBOM, OSV and OpenVEX evidence"],
            ["Verified base-image mirror", "oc-mirror, re-verified digest"],
            ["Hermetic Java build", "prefetch, egress NetworkPolicy"],
        ], "muted")
        + col(420, 320, [
            ["Pinned dependencies", "base-image pins checked in CI"],
            ["SBOM per image", "CycloneDX or SPDX"],
            ["Signed image by digest", "provenance attestation"],
            ["Renovate configuration", "clavis: configured, not running"],
            ["Argo CD by digest", "same digest promoted"],
        ], "box")
        + col(800, 360, [
            ["Air-gapped Python lane", "signed bundle, hermetic build"],
            ["FIPS constraints", "system OpenSSL, FIPS-clean code, TLS groups"],
            ["Scan gate fails the build", "roxctl image check before signing"],
            ["RHACS at admission", "key-based signer, guarded break-glass"],
            ["Offline vulnerability data", "scanner DB carried to the high side"],
            ["Loop closes on the running digest", "post-delivery re-scan (designed)"],
        ], "accent")
    )
    g.emit("lightwell-beyond-workshop", 1200, 530, bands=bands, nodes=nodes, edges=[])


def hermetic_build_path():
    W, H = 1180, 380
    bands = [
        {"x": 20, "y": 40, "w": 250, "h": 310, "label": "Low side (connected)", "fill": "#fafafa"},
        {"x": 290, "y": 40, "w": 230, "h": 310, "label": "Transfer gate", "fill": "#fff8ef"},
        {"x": 540, "y": 40, "w": 240, "h": 310, "label": "clavis-transfer", "fill": "#f1f5f9"},
        {"x": 800, "y": 40, "w": 360, "h": 310, "label": "Build pod in clavis-highside", "fill": "#fafafa"},
    ]
    nodes = [
        {"x": 40, "y": 85, "w": 210, "h": 90, "style": "box", "lines": ["make-bundle.sh", "source, wheels, RPMs,", "crates, base images,", "SHA256SUMS + signature"]},
        {"x": 310, "y": 90, "w": 190, "h": 80, "style": "accent", "lines": ["ingest-bundle.sh", "signature, paths,", "completeness, checksums"]},
        {"x": 310, "y": 250, "w": 190, "h": 70, "style": "ink", "lines": ["Tampered bundle", "rejected, nothing unpacked"]},
        {"x": 560, "y": 95, "w": 200, "h": 70, "style": "box", "lines": ["Base images", "by digest"]},
        {"x": 560, "y": 250, "w": 200, "h": 70, "style": "box", "lines": ["OCI source bundle", "source + airgap/"]},
        {"x": 820, "y": 95, "w": 150, "h": 70, "style": "box", "lines": ["Pull bases", "registries.conf mirror"]},
        {"x": 990, "y": 95, "w": 150, "h": 70, "style": "accent", "lines": ["buildah build", "no network (unshare)"]},
        {"x": 990, "y": 250, "w": 150, "h": 70, "style": "box", "lines": ["Push by digest"]},
        {"x": 820, "y": 250, "w": 150, "h": 70, "style": "ink", "lines": ["SBOM, scan gate,", "emit, Chains signs"]},
    ]
    edges = [
        {"x1": 250, "y1": 130, "x2": 310, "y2": 130, "label": "bundle", "amber": True},
        {"x1": 405, "y1": 170, "x2": 405, "y2": 250, "label": "fail"},
        {"x1": 500, "y1": 130, "x2": 560, "y2": 130, "label": "publish", "amber": True},
        {"x1": 500, "y1": 160, "x2": 560, "y2": 260, "amber": True},
        {"x1": 760, "y1": 130, "x2": 820, "y2": 130},
        {"x1": 760, "y1": 270, "x2": 1000, "y2": 165, "label": "context", "lx": -40, "ly": -10},
        {"x1": 970, "y1": 130, "x2": 990, "y2": 130},
        {"x1": 1065, "y1": 165, "x2": 1065, "y2": 250},
        {"x1": 990, "y1": 285, "x2": 970, "y2": 285},
    ]
    g.emit("hermetic-build-path", W, H, bands=bands, nodes=nodes, edges=edges)

def airgap_transfer_gate():
    W, H = 1100, 340
    bands = [
        {"x": 20, "y": 40, "w": 330, "h": 280, "label": "Low side (connected)", "fill": "#fafafa"},
        {"x": 370, "y": 40, "w": 340, "h": 280, "label": "Transfer gate", "fill": "#fff8ef"},
        {"x": 730, "y": 40, "w": 350, "h": 280, "label": "High side (air-gapped)", "fill": "#fafafa"},
    ]
    nodes = [
        {"x": 40, "y": 85, "w": 290, "h": 70, "style": "box", "lines": ["Collect every input", "source, wheels, RPMs, crates, bases"]},
        {"x": 40, "y": 215, "w": 290, "h": 70, "style": "box", "lines": ["Sign SHA256SUMS", "ECDSA P-256, key id in bundle.json"]},
        {"x": 390, "y": 80, "w": 300, "h": 90, "style": "accent", "lines": ["Verify a private copy", "signature, paths, exact file set,", "checksums, key id, replay"]},
        {"x": 390, "y": 225, "w": 300, "h": 60, "style": "ink", "lines": ["Rejected", "nothing unpacked"]},
        {"x": 750, "y": 85, "w": 310, "h": 70, "style": "box", "lines": ["Publish", "bases by digest, OCI source image"]},
        {"x": 750, "y": 215, "w": 310, "h": 70, "style": "accent", "lines": ["Hermetic build", "no network, no credentials"]},
    ]
    edges = [
        {"x1": 185, "y1": 155, "x2": 185, "y2": 215},
        {"x1": 330, "y1": 250, "x2": 390, "y2": 150, "label": "bundle", "amber": True, "lx": -18},
        {"x1": 540, "y1": 170, "x2": 540, "y2": 225, "label": "fail"},
        {"x1": 690, "y1": 120, "x2": 750, "y2": 120, "label": "accepted", "amber": True},
        {"x1": 905, "y1": 155, "x2": 905, "y2": 215},
    ]
    g.emit("airgap-transfer-gate", W, H, bands=bands, nodes=nodes, edges=edges)


def delivery_path():
    bands = [
        {"x": 20, "y": 40, "w": 320, "h": 380, "label": "clavis-gitops (your clone)", "fill": "#fafafa"},
        {"x": 420, "y": 40, "w": 320, "h": 380, "label": "clavis-delivery", "fill": "#fafafa"},
        {"x": 820, "y": 40, "w": 360, "h": 380, "label": "clavis-apps", "fill": "#fafafa"},
    ]
    nodes = [
        {"x": 40, "y": 90, "w": 280, "h": 80, "style": "box", "lines": ["applications/clavis-java.yaml", "lane commit + signed digest"]},
        {"x": 40, "y": 290, "w": 280, "h": 80, "style": "muted", "lines": ["git revert", "is the rollback"]},
        {"x": 440, "y": 90, "w": 280, "h": 80, "style": "ink", "lines": ["Argo CD instance clavis", "syncs each Application"]},
        {"x": 440, "y": 290, "w": 280, "h": 80, "style": "ink", "lines": ["Argo Rollouts controller", "runs the canary"]},
        {"x": 840, "y": 70, "w": 320, "h": 70, "style": "muted", "lines": ["RHACS admission", "signed by the Chains key?"]},
        {"x": 840, "y": 190, "w": 320, "h": 70, "style": "box", "lines": ["Deployment", "pod template, 0 replicas"]},
        {"x": 840, "y": 310, "w": 320, "h": 80, "style": "accent", "lines": ["Rollout canary", "50%, pause, promote, 100%"]},
    ]
    edges = [
        {"x1": 320, "y1": 130, "x2": 440, "y2": 130, "label": "oc apply -k"},
        {"x1": 180, "y1": 290, "x2": 180, "y2": 170, "label": "revert commit"},
        {"x1": 720, "y1": 150, "x2": 840, "y2": 225, "label": "sync"},
        {"x1": 720, "y1": 330, "x2": 840, "y2": 350, "label": "ReplicaSets"},
        {"x1": 1000, "y1": 260, "x2": 1000, "y2": 310, "label": "template"},
        {"x1": 720, "y1": 108, "x2": 840, "y2": 105, "label": "every write", "amber": True},
    ]
    g.emit("delivery-path", 1200, 440, bands=bands, nodes=nodes, edges=edges)


def close_the_loop():
    bands = [
        {"x": 20, "y": 30, "w": 1160, "h": 130, "label": "commons-text 1.9: CVE-2022-42889, Critical, fixed in 1.10.0", "fill": "#fafafa"},
        {"x": 20, "y": 190, "w": 1160, "h": 250, "label": "commons-text 1.15.0: the fix, timed from build start", "fill": "#fafafa"},
    ]
    nodes = [
        {"x": 40, "y": 70, "w": 220, "h": 70, "style": "box", "lines": ["build the commit", "Shipwright + SBOM"]},
        {"x": 340, "y": 70, "w": 240, "h": 70, "style": "accent", "lines": ["scan gate fails", "fixable Critical CVE"]},
        {"x": 660, "y": 70, "w": 300, "h": 70, "style": "muted", "lines": ["no digest emitted", "nothing signed or delivered"]},
        {"x": 40, "y": 230, "w": 220, "h": 70, "style": "box", "lines": ["build + gate pass", "digest emitted"]},
        {"x": 340, "y": 230, "w": 240, "h": 70, "style": "ink", "lines": ["Chains signs", "promotion commit"]},
        {"x": 660, "y": 230, "w": 240, "h": 70, "style": "ink", "lines": ["canary at 50%", "Tempo: traffic per pod"]},
        {"x": 960, "y": 230, "w": 200, "h": 70, "style": "box", "lines": ["promote", "to 100%"]},
        {"x": 660, "y": 350, "w": 500, "h": 70, "style": "accent", "lines": ["re-scan the running digest: clean", "the loop is closed; the clock stops"]},
        {"x": 40, "y": 350, "w": 540, "h": 70, "style": "muted", "lines": ["the same path when the finding comes from", "a fresh vulnerability bundle on a running image"]},
    ]
    edges = [
        {"x1": 260, "y1": 105, "x2": 340, "y2": 105, "label": ""},
        {"x1": 580, "y1": 105, "x2": 660, "y2": 105, "label": "exit 1"},
        {"x1": 260, "y1": 265, "x2": 340, "y2": 265, "label": ""},
        {"x1": 580, "y1": 265, "x2": 660, "y2": 265, "label": "sync"},
        {"x1": 900, "y1": 265, "x2": 960, "y2": 265, "label": ""},
        {"x1": 1060, "y1": 300, "x2": 1060, "y2": 350, "label": "pod imageID", "amber": True},
    ]
    g.emit("close-the-loop", 1200, 460, bands=bands, nodes=nodes, edges=edges)


SPECS = {
    "airgap-transfer-gate": airgap_transfer_gate,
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
    "lightwell-loop-branch": lightwell_loop_branch,
    "lightwell-repo-tiers": lightwell_repo_tiers,
    "lightwell-access-model": lightwell_access_model,
    "lightwell-find-candidate": lightwell_find_candidate,
    "lightwell-java-pin": lightwell_java_pin,
    "lightwell-python-pin": lightwell_python_pin,
    "lightwell-provenance": lightwell_provenance,
    "lightwell-retest": lightwell_retest,
    "lightwell-redeploy": lightwell_redeploy,
    "lightwell-renovate": lightwell_renovate,
    "lightwell-beyond-workshop": lightwell_beyond_workshop,
    "hermetic-build-path": hermetic_build_path,
    "delivery-path": delivery_path,
    "close-the-loop": close_the_loop,
}

if __name__ == "__main__":
    for name in sys.argv[1:] or SPECS:
        SPECS[name]()
        print(f"wrote {g.OUT}/{name}.svg and .excalidraw")
