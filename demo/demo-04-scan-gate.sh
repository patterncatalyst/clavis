#!/usr/bin/env bash
# ============================================================
# Demo 4: The scan gate and signed-only admission
# The build gate fails an image with fixable CVEs (roxctl image check,
# the same check the pipeline's scan-gate task runs). Admission in
# clavis-apps refuses an image the Chains key did not sign and admits the
# digest demo 02 built.
#
# Proves: CRC-provable. Both are policy behavior, not cluster FIPS mode.
#
# Run: ./demo-04-scan-gate.sh [--explain]
# ============================================================
set -euo pipefail

DEMO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
. "$DEMO_DIR/lib.sh"
parse_args "$@"

# ubi9/ubi-minimal from 2022: it has fixable Important CVEs today.
OLD_UBI="registry.access.redhat.com/ubi9/ubi-minimal@sha256:058913b247adb61e488c14ee8ab0f5c8022fd08dc945a9d900a02f32effde5c2"

banner "DEMO 04: Scan gate and admission"
status_note
crc_provable "build-stage enforcement, signed-only admission"
require_crc
session
[ "$EXPLAIN" = "1" ] || trap 'oc delete imagestream gate-probe -n "$CLAVIS_NS" --ignore-not-found >/dev/null || true; cleanup_session' EXIT

step 1 "Confirm the gate is armed"
info "roxctl image check passes everything when no enforced build-stage policy exists, so check the policies first."
armed() {
    oc get securitypolicy -n stackrox \
        -o custom-columns='NAME:.metadata.name,STAGES:.spec.lifecycleStages,ENFORCE:.spec.enforcementActions,ACCEPTED:.status.conditions[?(@.type=="AcceptedByCentral")].status'
    oc get securitypolicy clavis-fixable-cve-build-gate -n stackrox \
        -o jsonpath='{.status.conditions[?(@.type=="AcceptedByCentral")].status} {.spec.enforcementActions}' |
        grep -q 'True.*FAIL_BUILD_ENFORCEMENT'
}
act armed
PROVES "the gate is armed before anyone trusts a pass"
pause "Press Enter to check an old image"

step 2 "Check an image with fixable CVEs"
info "A 2022 UBI image, imported into the internal registry where the gate looks. Same roxctl, token and CA as the pipeline task."
gate() {
    oc import-image gate-probe:old -n "$CLAVIS_NS" --from="$OLD_UBI" --confirm | sed -n 1p
    if rox image check --image "$INTERNAL_REG/$CLAVIS_NS/gate-probe@${OLD_UBI#*@}" --namespace "$CLAVIS_NS" \
        --send-notifications=false --output table > "$work/old.txt" 2>&1; then
        echo "the gate passed a vulnerable image"; return 1
    fi
    grep -E '^ERROR:' "$work/old.txt" | sed 's/ - Possible remediation.*//'
    grep -q "$GATE_POLICY" "$work/old.txt"
}
act gate
PROVES "a fixable Important CVE fails the check, so the pipeline emits no digest and Chains signs nothing"
pause "Press Enter to test admission"

step 3 "Deploy an image the Chains key did not sign"
info "Server-side dry runs: admission decides exactly as for a real create, and nothing is left behind."
unsigned() {
    if oc create deployment unsigned-probe -n "$APPS_NS" --image="$UNSIGNED_IMAGE" --dry-run=server > "$work/unsigned.txt" 2>&1; then
        echo "admission allowed an unsigned image"; return 1
    fi
    grep -E 'denied|^Policy:|is not verified' "$work/unsigned.txt"
    grep -q 'clavis: image not signed by the Chains key' "$work/unsigned.txt"
}
act unsigned
PROVES "an image without the clavis signature does not run in clavis-apps"
pause "Press Enter to deploy the signed digest"

step 4 "Deploy the signed digest"
info "The newest digest the Java pipeline reported, signed by Chains after the gate passed."
signed() {
    oc create deployment signed-probe -n "$APPS_NS" --dry-run=server \
        --image="$INTERNAL_REG/$CLAVIS_NS/clavis-java@$(signed_digest "$CLAVIS_NS")"
}
act signed
PROVES "the same cluster admits the gated, signed digest"

echo
ok_final "Gates verified. Next: ./demo-05-deliver-canary.sh"
