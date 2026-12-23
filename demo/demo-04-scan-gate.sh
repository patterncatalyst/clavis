#!/usr/bin/env bash
# ============================================================
# Demo 4: The scan gate and admission control
# A fixable-CVE image is stopped at the build gate (roxctl,
# fail-closed). An unsigned image is stopped at admission
# (the trusted-signer policy in clavis-apps).
#
# Proves: CRC-provable. Both blocks are policy behavior, not
#   cluster FIPS mode.
# Status: the Java path (demos 01, 02 and 04) has been run piecewise on
#   OpenShift Local 4.22.14, not yet end to end as one walkthrough. Read it
#   without a cluster with --explain.
#
# Run: ./demo-04-scan-gate.sh [--explain]
# ============================================================
set -euo pipefail

DEMO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
. "$DEMO_DIR/lib.sh"
parse_args "$@"

banner "DEMO 04: Scan gate and admission"
status_note
crc_provable "build-stage enforcement, signature admission"
echo

require_crc

APPS_NS="${CLAVIS_APPS_NS:-clavis-apps}"
# ubi9/ubi-minimal 9.0.0 (2022): fixable Important CVEs since. Imported into the
# internal registry, where every image the gate sees lives.
VULN_SOURCE="${CLAVIS_VULN_SOURCE:-registry.access.redhat.com/ubi9/ubi-minimal@sha256:058913b247adb61e488c14ee8ab0f5c8022fd08dc945a9d900a02f32effde5c2}"
UNSIGNED_IMAGE="${CLAVIS_UNSIGNED_IMAGE:-registry.access.redhat.com/ubi10/ubi-minimal:10.3@sha256:e4afdd8e55559329964e4935c83bfe0dafe65dd3ece550c4e5f531127b6c31ae}"
if [ "$EXPLAIN" != "1" ]; then
    : "${CLAVIS_SIGNED_IMAGE:?set CLAVIS_SIGNED_IMAGE to the repo@sha256 digest demo 02 produced}"
fi
UNSIGNED_NAME="clavis-probe-unsigned-$$"
SIGNED_NAME="clavis-probe-signed-$$"
work="$(mktemp -d)"
chmod 700 "$work"
cleanup() {
    oc delete deployment "$UNSIGNED_NAME" "$SIGNED_NAME" -n "$APPS_NS" --ignore-not-found --wait=false >/dev/null 2>&1 || true
    oc delete imagestream clavis-gate-probe -n "$CLAVIS_NS" --ignore-not-found >/dev/null 2>&1 || true
    rm -rf "$work"
}
trap cleanup EXIT

step 1 "Confirm Central has an enforced build-stage policy"
info "roxctl image check exits 0 when no enforced build-stage policy exists, so an empty Central passes everything."
info "Check this first; it is the failure mode that looks like success. The policies are SecurityPolicy resources from clavis-gitops/stackrox/policies."
run oc get securitypolicy -n stackrox \
    -o custom-columns='NAME:.metadata.name,STAGES:.spec.lifecycleStages,ENFORCE:.spec.enforcementActions,ACCEPTED:.status.conditions[?(@.type=="AcceptedByCentral")].status'
if [ "$EXPLAIN" != "1" ]; then
    gate_state="$(oc get securitypolicy clavis-fixable-cve-build-gate -n stackrox \
        -o jsonpath='{.status.conditions[?(@.type=="AcceptedByCentral")].status} {.spec.enforcementActions}')"
    case "$gate_state" in
        True*FAIL_BUILD_ENFORCEMENT*) ok "the fixable-CVE build gate is accepted by Central and enforced" ;;
        *) fail "the build gate is not armed ($gate_state). Run clavis-gitops/stackrox/bootstrap.sh."; exit 1 ;;
    esac
fi
PROVES "the gate is armed before it is trusted"
pause "Press Enter to scan a vulnerable image"

step 2 "Scan an image with fixable CVEs"
info "An old UBI base, imported into the internal registry. The gate runs the same roxctl, token and CA as the pipeline task."
run oc import-image clavis-gate-probe:old -n "$CLAVIS_NS" --from="$VULN_SOURCE" --confirm
VULN_IMAGE="$CLAVIS_REGISTRY/$CLAVIS_NS/clavis-gate-probe@${VULN_SOURCE#*@}"
show "roxctl image check --endpoint $CLAVIS_CENTRAL --image $VULN_IMAGE --namespace $CLAVIS_NS"
if [ "$EXPLAIN" = "1" ]; then
    info "Expected: a violation table naming 'clavis: fixable Important or Critical CVE', non-zero exit."
else
    oc get secret central-tls -n stackrox -o jsonpath='{.data.ca\.pem}' | base64 -d >"$work/ca.pem"
    rc=0
    out="$(ROX_API_TOKEN="$(oc get secret stackrox-roxctl-token -n "$CLAVIS_NS" -o jsonpath='{.data.token}' | base64 -d)" \
        ROX_CA_CERT_FILE="$work/ca.pem" \
        roxctl image check --endpoint "$CLAVIS_CENTRAL" --image "$VULN_IMAGE" --namespace "$CLAVIS_NS" \
        --send-notifications=false --output table 2>&1)" || rc=$?
    printf '%s\n' "$out" | tail -25
    if [ "$rc" -eq 0 ]; then
        fail "The gate passed a vulnerable image. Check the build-stage policy in Central."
        exit 1
    fi
    if ! printf '%s\n' "$out" | grep -q 'clavis: fixable Important or Critical CVE'; then
        fail "roxctl exited $rc but the output does not name the build-gate policy. This may be an auth, network or scanner error."
        exit 1
    fi
    ok "the gate failed the image on the clavis build-gate policy (exit $rc)"
fi
PROVES "a fixable CVE stops the pipeline before any digest is emitted"
pause "Press Enter to test admission"

step 3 "Deploy an image the Chains key did not sign"
info "clavis-apps admits only images whose cosign signature verifies against the Tekton Chains public key."
show "oc create deployment $UNSIGNED_NAME --image=$UNSIGNED_IMAGE -n $APPS_NS"
if [ "$EXPLAIN" = "1" ]; then
    info "Expected: the StackRox admission webhook denies it, naming 'clavis: image not signed by the Chains key'."
else
    rc=0
    out="$(oc create deployment "$UNSIGNED_NAME" --image="$UNSIGNED_IMAGE" -n "$APPS_NS" 2>&1)" || rc=$?
    printf '%s\n' "$out" | head -12
    if [ "$rc" -eq 0 ]; then
        fail "Admission allowed an unsigned image. Check the policy enforcement action. The deployment is being deleted."
        exit 1
    fi
    if ! printf '%s\n' "$out" | grep -q 'clavis: image not signed by the Chains key'; then
        fail "The request failed (exit $rc) but the output shows no trusted-signer denial. This may be an RBAC or API error."
        exit 1
    fi
    ok "admission denied the unsigned image (exit $rc)"
fi
PROVES "only images signed with the clavis key may run"
pause "Press Enter to deploy the signed image"

step 4 "Deploy the signed image"
info "The digest demo 02 emitted, signed by Chains after the gate passed."
SIGNED_IMAGE="${CLAVIS_SIGNED_IMAGE:-<repo@digest from demo 02>}"
run oc create deployment "$SIGNED_NAME" --image="$SIGNED_IMAGE" -n "$APPS_NS"
PROVES "the same cluster admits the gated, signed digest"

echo
ok_final "Gates verified. Next: ./demo-05-deliver-canary.sh"
