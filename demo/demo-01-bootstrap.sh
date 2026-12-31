#!/usr/bin/env bash
# ============================================================
# Demo 1: Bring up (or check) the clavis platform on OpenShift Local
# Starts CRC if it is stopped, then applies every layer the later steps
# need and runs its verify script: the RHACS admission guard and the
# pinned operators, the tool images built on the cluster, the high-side
# infrastructure, the Chains signing key and registry credentials, RHACS
# offline, and observability. Each layer is skipped or re-applied without
# change when it is already in place, so the same script is the bootstrap
# and the day-of preflight.
#
# Proves: CRC-provable. Operators at pinned versions, tool images only by
#   recorded digest, the air gap's egress rules, the scan gate and
#   signed-only admission armed, and telemetry flowing.
#
# Run: ./demo-01-bootstrap.sh [--explain]
#   CLAVIS_VULN_BUNDLE=<zip>  load this offline vulnerability bundle (with
#                             <zip>.sha256 beside it). Unset, a bundle already
#                             loaded is kept; set, it is loaded again.
# ============================================================
set -euo pipefail

DEMO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
. "$DEMO_DIR/lib.sh"
parse_args "$@"

banner "DEMO 01: Bring up the platform"
status_note
crc_provable "operators, tool images, air gap, signing key, RHACS offline, observability"

step 1 "OpenShift Local"
info "One node runs the builds, the scanner, Argo CD and observability. Sizing: 12 CPUs and 32 GiB; the builds need disk headroom (crc config set needs the VM stopped)."
start_crc() {
    crc config view | grep -E 'cpus|memory|disk-size' || true
    if ! crc status 2>&1 | grep -q 'OpenShift:.*Running'; then
        crc start
        restarted=1
    fi
    crc status | grep -E 'CRC VM|OpenShift|Disk Usage'
}
restarted=0
act start_crc
require_crc
PROVES "the node is up and you are logged in"
pause "Press Enter to check the operators"

step 2 "Pinned operators"
info "The RHACS admission guard goes in before the operator that needs it. Each Subscription names a startingCSV with Manual approval; the script approves only that InstallPlan."
operators() {
    oc apply --server-side -f "$GITOPS/stackrox/admission-rhacs.yaml" | applied
    "$GITOPS/bootstrap/install-operators.sh" | tail -3
    oc get csv -n openshift-operators -o custom-columns=NAME:.metadata.name,PHASE:.status.phase
}
act operators
PROVES "every operator runs the version git names, and none upgraded on its own"
pause "Press Enter for the tool images and the high side"

step 3 "Tool images and the high side"
info "syft, oras and pypiserver are built on this cluster and recorded by digest; admission runs no other. The high side gets its mirror and egress rules."
platform() {
    oc apply -f "$JAVA/shipwright/clusterbuildstrategy-buildah.yaml" | applied
    oc apply -k "$GITOPS/tools/" | applied
    if ! oc get group clavis-release-admins -o jsonpath='{.users}' | grep -q "\"$(oc whoami)\""; then
        oc adm groups new clavis-release-admins "$(oc whoami)" 2>/dev/null ||
            oc adm groups add-users clavis-release-admins "$(oc whoami)"
        # admission sees the membership once the login picks it up (about two minutes)
        for _ in $(seq 36); do
            oc patch configmap clavis-tool-images -n clavis-tools --type merge -p '{}' --dry-run=server >/dev/null 2>&1 && break
            sleep 5
        done
    fi
    if [ -z "$(oc get configmap clavis-tool-images -n clavis-tools -o jsonpath='{.data.syft}')" ]; then
        # build-tools.sh builds the checked-out commit; it must be on the remote
        # so the recorded digests trace to a commit anyone can read
        git -C "$GITOPS" fetch -q origin
        [ -n "$(git -C "$GITOPS" branch -r --contains HEAD)" ] ||
            { fail "clavis-gitops HEAD is not pushed; check out a pushed commit"; return 1; }
        (cd "$GITOPS" && tools/build-tools.sh "$(git rev-parse HEAD)")
    fi
    oc apply --server-side --force-conflicts -f "$GITOPS/infrastructure/tektonconfig.yaml" | applied
    "$GITOPS/tools/with-tool-images.sh" "$GITOPS/infrastructure/" |
        oc apply --server-side --force-conflicts -f - | applied
    oc rollout status deploy/pypi-mirror -n "$CLAVIS_NS_HIGH" --timeout=300s
    oc patch configs.imageregistry.operator.openshift.io/cluster --type=merge -p '{"spec":{"defaultRoute":true}}'
    checks "tool images" "$GITOPS/tools/verify-tool-images.sh"
    checks "air gap" "$GITOPS/infrastructure/verify-airgap.sh"
}
act platform
PROVES "only recorded tool images run, and the high side is in place"
pause "Press Enter for the signing key and credentials"

step 4 "Signing key and registry credentials"
info "openssl makes the Chains key in memory and writes it straight into a Secret; it never touches disk. Registry credentials are short-lived ServiceAccount tokens, refreshed here."
keys() {
    if ! oc get secret signing-secrets -n "$CHAINS_NS" -o go-template='{{range $k, $v := .data}}{{$k}} {{end}}' | grep -q x509.pem; then
        "$GITOPS/infrastructure/signing-key.sh"
    fi
    oc get secret signing-secrets -n "$CHAINS_NS" -o go-template='{{range $k, $v := .data}}{{$k}} {{end}}{{"\n"}}'
    "$GITOPS/infrastructure/registry-auth.sh" | tail -2
}
act keys
PROVES "the key and the credentials exist as Secrets, not files; names are shown, never values"
pause "Press Enter for RHACS"

step 5 "RHACS, offline"
info "Central runs with no route to its update feed. The vulnerability bundle is fetched on the connected side, checksummed, and loaded once."
rhacs() {
    oc apply --server-side -k "$GITOPS/stackrox/" | applied
    if [ -n "${CLAVIS_VULN_BUNDLE:-}" ] || ! oc get configmap clavis-vuln-bundle -n stackrox >/dev/null 2>&1; then
        "$GITOPS/stackrox/bootstrap.sh" "${CLAVIS_VULN_BUNDLE:?set CLAVIS_VULN_BUNDLE to the offline bundle zip}"
    fi
    oc get configmap clavis-vuln-bundle -n stackrox -o jsonpath='bundle sha256 {.data.sha256}{"\n"}'
    if [ "$restarted" = 1 ]; then
        oc rollout restart deploy/sensor -n stackrox   # Sensor caches a registry TLS failure from boot
        oc rollout status deploy/sensor -n stackrox --timeout=300s
    fi
    d="$(signed_digest "$CLAVIS_NS")"   # empty before the first Java build
    checks RHACS env ${d:+SIGNED_IMAGE="$INTERNAL_REG/clavis/clavis-java@$d"} \
        "$GITOPS/stackrox/verify-stackrox.sh"
}
act rhacs
PROVES "the scanner works with no outbound network, and the build gate and signed-only admission are armed"
pause "Press Enter for observability"

step 6 "Observability"
info "Both lanes export OTLP to an in-cluster collector. Grafana sits behind the OpenShift OAuth proxy."
observability() {
    oc apply -k "$GITOPS/observability/" | applied
    "$GITOPS/observability/grafana-proxy-session.sh"
    oc wait deployment/lgtm deployment/grafana-proxy -n clavis-observability --for=condition=Available --timeout=300s
    checks observability "$GITOPS/observability/verify-observability.sh"
}
act observability
PROVES "telemetry flows, and Grafana answers only to users who may read the namespace"

echo
ok_final "Platform ready. Next: ./demo-02-build-sign-java.sh"
