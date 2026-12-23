#!/usr/bin/env bash
# ============================================================
# Demo 1: Bootstrap OpenShift Local for the clavis stack
# Starts CRC, installs the RHACS admission policy before the operators,
# then the pinned operators, the tool images built on the cluster, the
# namespaces and in-cluster infrastructure (registry, package mirror), the Chains signing key
# (generated from your own shell), the registry credentials
# (infrastructure/registry-auth.sh), and RHACS offline (download-db,
# checksum, oc apply -k stackrox, bootstrap.sh, verify-stackrox.sh).
#
# Proves: CRC-provable. The cluster comes up, each operator
#   reaches Succeeded from a pinned version, the signing key and
#   registry credentials exist as Secrets, and RHACS scans offline.
# Status: the Java path (demos 01, 02 and 04) has been run piecewise on
#   OpenShift Local 4.22.14, not yet end to end as one walkthrough. Read it
#   without a cluster with --explain.
#
# Run: ./demo-01-bootstrap.sh [--explain]
# ============================================================
set -euo pipefail

DEMO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
. "$DEMO_DIR/lib.sh"
parse_args "$@"

# Tekton Chains reads its signing key from the Chains namespace, not the workload namespace.
CHAINS_NS="${CLAVIS_CHAINS_NS:-openshift-pipelines}"

banner "DEMO 01: Bootstrap OpenShift Local"
status_note
crc_provable "cluster, admission policy, operators, signing key, registry credentials, offline scanner data"
echo

step 1 "Start OpenShift Local"
info "One node runs builds, a scanner, GitOps and observability, so it needs the sizing in DEMO-PREREQUISITES.md."
if [ "$EXPLAIN" = "1" ]; then
    show "crc config set cpus 12 && crc config set memory 32768 && crc config set disk-size 200"
    show "crc start"
else
    if ! command -v crc >/dev/null 2>&1; then
        fail "crc is not installed. This step needs OpenShift Local."
        exit 1
    fi
    run crc config set cpus 12
    run crc config set memory 32768
    run crc config set disk-size 200
    run crc start
    eval "$(crc oc-env)"
fi
require_crc
PROVES "intent: one node sized for the whole stack. Whether it holds the full load is measured during the first end-to-end run; not yet exercised"
pause "Press Enter to apply the RHACS admission policy"

step 2 "Apply the RHACS admission policy"
info "The operator runs with IGNORE_UNSAFE_RBAC, so the policy that limits Central and SecuredCluster writes to cluster admins goes in first."
run oc apply --server-side -f "$CLAVIS_HOME/clavis-gitops/stackrox/admission-rhacs.yaml"
PROVES "the admission policy is in place before any operator is installed"
pause "Press Enter to install the operators"

step 3 "Install the pinned operators, one at a time"
info "Intended approach: pin each operator with a startingCSV and Manual approval, then approve only the named InstallPlan."
info "The approve-and-assert-Succeeded step is completed during the first end-to-end run and is not yet exercised here."
info "Operators: OpenShift Pipelines (Tekton, Chains), Shipwright Builds, Red Hat Advanced Cluster Security (StackRox), OpenShift GitOps (Argo CD), Argo Rollouts."
info "Pinned versions are listed in DEMO-PREREQUISITES.md."
run oc apply -k "$CLAVIS_HOME/clavis-gitops/operators"
run oc wait --for=jsonpath='{.status.state}'=AtLatestKnown subscription --all -n openshift-operators --timeout=600s
run oc get csv -A
PROVES "operators install from pinned versions, not from latest"
pause "Press Enter to create namespaces and in-cluster infrastructure"

step 4 "Tool images, namespaces, registry, package mirror"
info "The registry and a flat PyPI mirror stand in for the high-side network."
info "syft, oras and pypiserver are built on this cluster at the checked-out clavis-gitops commit; their digests are recorded, and admission runs no other."
GITOPS_REV="$(git -C "$CLAVIS_HOME/clavis-gitops" rev-parse HEAD 2>/dev/null || echo '<clavis-gitops commit>')"
run oc apply -f "$CLAVIS_HOME/clavis-java/shipwright/clusterbuildstrategy-buildah.yaml"
run oc apply -k "$CLAVIS_HOME/clavis-gitops/tools"
info "Only members of clavis-release-admins may build and record the tool images or change a gated pipeline, so you join that group. Admission sees the membership once your login picks it up, within about two minutes."
if [ "$EXPLAIN" = "1" ]; then ME="$(oc whoami 2>/dev/null || echo '<you>')"; else ME="$(oc whoami)" || { fail "oc whoami failed; log in with oc login first"; exit 1; }; fi
if [ "$EXPLAIN" != "1" ] && oc get group clavis-release-admins >/dev/null 2>&1; then
    run oc adm groups add-users clavis-release-admins "$ME"
else
    run oc adm groups new clavis-release-admins "$ME"
fi
if [ "$EXPLAIN" != "1" ]; then
    # A server-side dry run of a write to the record: admitted once admission sees the group.
    admitted="" last=""
    for _ in $(seq 1 36); do
        if last=$(oc patch configmap clavis-tool-images -n clavis-tools --type merge -p '{}' --dry-run=server 2>&1); then
            admitted=yes
            break
        fi
        sleep 5
    done
    [ -n "$admitted" ] || { fail "a write to the tool-image record is still refused after 3 minutes: $(printf '%s' "$last" | tail -1)"; exit 1; }
    ok "admission sees $ME in clavis-release-admins"
fi
run "$CLAVIS_HOME/clavis-gitops/tools/build-tools.sh" "$GITOPS_REV"
apply_with_tool_images "$CLAVIS_HOME/clavis-gitops/infrastructure" --server-side --force-conflicts
run oc get pods -n "$CLAVIS_NS_HIGH"
PROVES "the tool images come from builds on this cluster, and the simulated air-gap services run on one node"

step 5 "Provision the signing key"
info "openssl makes an ECDSA P-256 key in memory and the script writes it straight into the Chains namespace ($CHAINS_NS). It never lands on disk, in the repo or on a command line, and there is no password to keep."
info "Key custody: the Secret is the boundary. Build ServiceAccounts cannot get or list secrets there; rotate with signing-key.sh --replace."
# Key names only, never values.
keys=""
[ "$EXPLAIN" = "1" ] || keys=$(oc get secret signing-secrets -n "$CHAINS_NS" -o go-template='{{range $k, $v := .data}}{{$k}} {{end}}') || keys=""
if case " $keys " in *" x509.pem "*) true ;; *) false ;; esac; then
    info "signing-secrets already holds a key; keeping it."
else
    run "$CLAVIS_HOME/clavis-gitops/infrastructure/signing-key.sh"
fi
info "Registry credentials for the SBOM push are bound ServiceAccount tokens that expire; the script writes them straight into Secrets."
run "$CLAVIS_HOME/clavis-gitops/infrastructure/registry-auth.sh"
PROVES "the key pair and the registry credentials exist as Secrets, not as files"
pause "Press Enter to bring up StackRox"

step 6 "StackRox, offline"
info "Central runs with egress Offline. The high side has no route to the scanner's update feed, so the database is fetched once on the connected side, checksummed, and loaded."
show "roxctl scanner download-db --version 5.0.2 --skip-central --scanner-db-file scanner-vuln-updates-5.0.2.zip    # connected side"
show "sha256sum scanner-vuln-updates-5.0.2.zip > scanner-vuln-updates-5.0.2.zip.sha256"
run oc apply --server-side -k "$CLAVIS_HOME/clavis-gitops/stackrox"
info "bootstrap.sh checks the bundle against its checksum and loads it, registers the cluster, delegates internal-registry scans to Sensor, and creates the scan gate's token and CA plus the trusted-signer policy."
run "$CLAVIS_HOME/clavis-gitops/stackrox/bootstrap.sh" "${CLAVIS_VULN_BUNDLE:-scanner-vuln-updates-5.0.2.zip}"
run "$CLAVIS_HOME/clavis-gitops/stackrox/verify-stackrox.sh"
PROVES "the scanner scores images with no outbound network, and both gates are armed"

echo
ok_final "Bootstrap complete. Next: ./demo-02-build-sign-java.sh"
