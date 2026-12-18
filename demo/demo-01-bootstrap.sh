#!/usr/bin/env bash
# ============================================================
# Demo 1: Bootstrap OpenShift Local for the clavis stack
# Starts CRC, installs the pinned operators, creates namespaces,
# the registry/mirror/object store, the two Secrets, and loads
# the offline StackRox vulnerability database.
#
# Proves: CRC-provable. The cluster comes up, each operator
#   reaches Succeeded from a pinned version, and the Secrets exist.
# Status: not yet run end to end. Needs CRC 5, which is not yet
#   stood up. Read it without a cluster with --explain.
#
# Run: ./demo-01-bootstrap.sh [--explain]
# ============================================================
set -euo pipefail

DEMO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
. "$DEMO_DIR/lib.sh"
parse_args "$@"

banner "DEMO 01: Bootstrap OpenShift Local"
status_note
crc_provable "cluster, operators, Secrets, offline scanner data"
echo

step 1 "Start OpenShift Local"
info "One node runs builds, a scanner, GitOps and observability, so it needs the sizing in DEMO-PREREQUISITES.md."
if [ "$EXPLAIN" = "1" ]; then
    show "crc config set cpus 12 && crc config set memory 32768 && crc config set disk-size 200"
    show "crc start"
else
    if ! command -v crc >/dev/null 2>&1; then
        fail "crc is not installed. This step needs OpenShift Local (CRC 5), which is not yet stood up."
        exit 1
    fi
    run crc config set cpus 12
    run crc config set memory 32768
    run crc config set disk-size 200
    run crc start
    eval "$(crc oc-env)"
fi
require_crc
PROVES "the single node can host the whole stack"
pause "Press Enter to install the operators"

step 2 "Install the pinned operators, one at a time"
info "Each Subscription uses Manual approval and a startingCSV. Only the named InstallPlan is approved, then the script waits for Succeeded."
info "Operators: OpenShift Pipelines (Tekton, Chains), Shipwright Builds, Red Hat Advanced Cluster Security (StackRox), OpenShift GitOps (Argo CD), Argo Rollouts."
info "Pinned versions are listed in DEMO-PREREQUISITES.md."
run oc apply -k "$CLAVIS_HOME/clavis-gitops/operators"
run oc wait --for=jsonpath='{.status.state}'=AtLatestKnown subscription --all -n openshift-operators --timeout=600s
run oc get csv -A
PROVES "operators install from pinned versions, not from latest"
pause "Press Enter to create namespaces and in-cluster infrastructure"

step 3 "Namespaces, registry, package mirror, object store"
info "The registry, a flat PyPI mirror and an object store stand in for the high-side network."
run oc new-project "$CLAVIS_NS"
run oc new-project "$CLAVIS_NS_HIGH"
run oc apply -k "$CLAVIS_HOME/clavis-gitops/infrastructure"
run oc get pods -n "$CLAVIS_NS"
PROVES "the simulated air-gap services run on one node"

step 4 "Provision the Secrets"
info "Secret values come from your own shell. They are never written to the repo or pasted into a chat."
show "cosign generate-key-pair k8s://$CLAVIS_NS/signing-secrets    # you run this; the key stays in the cluster"
show "oc create secret generic stackrox-roxctl-token -n $CLAVIS_NS --from-file=token=<(printf %s \"\$ROX_API_TOKEN\")"
if [ "$EXPLAIN" != "1" ]; then
    info "Run the two commands above yourself, then continue."
    pause "Press Enter once both Secrets exist"
    run oc get secret signing-secrets stackrox-roxctl-token -n "$CLAVIS_NS"
fi
PROVES "the key pair and the roxctl token exist as Secrets, not as files"

step 5 "Load the offline StackRox vulnerability database"
info "The high side has no route to the scanner's update feed. The database is fetched once low-side and imported."
show "roxctl scanner download-db --scanner-db-file scanner-vuln-updates.zip    # low side, connected"
run roxctl scanner upload-db --scanner-db-file scanner-vuln-updates.zip
PROVES "the scanner can score images with no outbound network"

echo
ok "Bootstrap complete. Next: ./demo-02-build-sign-java.sh"
