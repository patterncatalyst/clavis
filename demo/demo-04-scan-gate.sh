#!/usr/bin/env bash
# ============================================================
# Demo 4: The scan gate and admission control
# A fixable-CVE image is stopped at the build gate (roxctl,
# fail-closed). An unsigned image is stopped at admission
# (Trusted image signers).
#
# Proves: CRC-provable. Both blocks are policy behavior, not
#   cluster FIPS mode.
# Status: not yet run end to end. Needs CRC 5, which is not yet
#   stood up. Read it without a cluster with --explain.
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

step 1 "Confirm Central has an enforced build-stage policy"
info "roxctl image check exits 0 when no enforced build-stage policy exists, so an empty Central passes everything."
info "Check this first; it is the failure mode that looks like success."
info "Confirm an enforced build-stage policy exists before trusting the gate. A scripted check against the Central policies API (or roxctl policy export, if your roxctl version has it) is preferable to a console step."
info "That live assertion is wired during the CRC 5 bring-up and is not yet exercised here."
PROVES "intent: the gate is armed before it is trusted. Not asserted by this script yet"

step 2 "Scan an image with a fixable CVE"
info "Pin an older base so a fixable CVE is present, then point the gate at it."
show "roxctl image check --image \"$CLAVIS_REGISTRY/$CLAVIS_NS/vulnerable-demo@<digest>\" --endpoint \"\$CENTRAL\""
if [ "$EXPLAIN" = "1" ]; then
    info "Expected: a violation table, non-zero exit, the pipeline task fails, emit-image never runs."
else
    VULN_IMAGE="${CLAVIS_VULN_IMAGE:?set CLAVIS_VULN_IMAGE to repo@digest}"
    printf '%s  $ roxctl image check --image %s --endpoint %s%s\n' "$BOLD" "$VULN_IMAGE" \
        "${CLAVIS_CENTRAL:-central-stackrox.apps-crc.testing:443}" "$RESET"
    rc=0
    out="$(roxctl image check --image "$VULN_IMAGE" \
        --endpoint "${CLAVIS_CENTRAL:-central-stackrox.apps-crc.testing:443}" 2>&1)" || rc=$?
    printf '%s\n' "$out"
    if [ "$rc" -eq 0 ]; then
        fail "The gate passed a vulnerable image. Check the build-stage policy in Central."
        exit 1
    fi
    if ! printf '%s\n' "$out" | grep -qiE 'policy|violation'; then
        fail "roxctl exited $rc but the output names no policy violation. This may be an auth or network error, not a gate decision."
        exit 1
    fi
    ok "Gate failed the image with a policy violation (exit $rc), as intended"
fi
PROVES "a fixable CVE stops the pipeline before any digest is emitted"
pause "Press Enter to test admission"

step 3 "Admit an unsigned image"
info "The Trusted image signers policy is enforced at deploy time. An image with no cosign signature is refused."
if [ "$EXPLAIN" = "1" ]; then
    show "oc run unsigned --image=$CLAVIS_REGISTRY/$CLAVIS_NS/unsigned-demo@<digest> -n $CLAVIS_NS"
    info "Expected: admission webhook denies the request naming the trusted-signer policy."
else
    UNSIGNED_IMAGE="${CLAVIS_UNSIGNED_IMAGE:?set CLAVIS_UNSIGNED_IMAGE to repo@digest}"
    # Remove the pod on every exit path so a wrongly admitted workload is not left running.
    trap 'oc delete pod unsigned -n "$CLAVIS_NS" --ignore-not-found --wait=false >/dev/null 2>&1 || true' EXIT
    printf '%s  $ oc run unsigned --image=%s -n %s%s\n' "$BOLD" "$UNSIGNED_IMAGE" "$CLAVIS_NS" "$RESET"
    rc=0
    out="$(oc run unsigned --image="$UNSIGNED_IMAGE" -n "$CLAVIS_NS" 2>&1)" || rc=$?
    printf '%s\n' "$out"
    if [ "$rc" -eq 0 ]; then
        fail "Admission allowed an unsigned image. Check the policy enforcement action. The pod is being deleted."
        exit 1
    fi
    if ! printf '%s\n' "$out" | grep -qiE 'denied|violat|policy|signature'; then
        fail "The request failed (exit $rc) but the output shows no admission denial. This may be an RBAC or API error."
        exit 1
    fi
    ok "Admission denied the unsigned image (exit $rc)"
fi
PROVES "only images signed with the clavis key may run"

step 4 "Admit the signed image"
run oc run signed --image="${CLAVIS_SIGNED_IMAGE:-<repo@digest from demo 02>}" -n "$CLAVIS_NS"
PROVES "the same cluster admits the gated, signed digest"

echo
ok_final "Gates verified. Next: ./demo-05-deliver-canary.sh"
