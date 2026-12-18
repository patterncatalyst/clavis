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
info "Confirm in the ACS Central console under Platform Configuration, Policy Management that a build-stage policy is set to inform and enforce, or query the policies API. roxctl has no policy-export subcommand, so this check is out of band."
PROVES "the gate is armed before it is trusted"

step 2 "Scan an image with a fixable CVE"
info "Pin an older base so a fixable CVE is present, then point the gate at it."
show "roxctl image check --image \"$CLAVIS_REGISTRY/$CLAVIS_NS/vulnerable-demo@<digest>\" --endpoint \"\$CENTRAL\""
if [ "$EXPLAIN" = "1" ]; then
    info "Expected: a violation table, non-zero exit, the pipeline task fails, emit-image never runs."
else
    if run roxctl image check --image "${CLAVIS_VULN_IMAGE:?set CLAVIS_VULN_IMAGE to repo@digest}" \
        --endpoint "${CLAVIS_CENTRAL:-central-stackrox.apps-crc.testing:443}"; then
        fail "The gate passed a vulnerable image. Check the build-stage policy in Central."
        exit 1
    fi
    ok "Gate failed the image, as intended"
fi
PROVES "a fixable CVE stops the pipeline before any digest is emitted"
pause "Press Enter to test admission"

step 3 "Admit an unsigned image"
info "The Trusted image signers policy is enforced at deploy time. An image with no cosign signature is refused."
if [ "$EXPLAIN" = "1" ]; then
    show "oc run unsigned --image=$CLAVIS_REGISTRY/$CLAVIS_NS/unsigned-demo@<digest> -n $CLAVIS_NS"
    info "Expected: admission webhook denies the request naming the trusted-signer policy."
else
    if oc run unsigned --image="${CLAVIS_UNSIGNED_IMAGE:?set CLAVIS_UNSIGNED_IMAGE to repo@digest}" -n "$CLAVIS_NS"; then
        fail "Admission allowed an unsigned image. Check the policy enforcement action."
        exit 1
    fi
    ok "Admission refused the unsigned image"
fi
PROVES "only images signed with the clavis key may run"

step 4 "Admit the signed image"
run oc run signed --image="${CLAVIS_SIGNED_IMAGE:-<repo@digest from demo 02>}" -n "$CLAVIS_NS"
PROVES "the same cluster admits the gated, signed digest"

echo
ok "Gates verified. Next: ./demo-05-deliver-canary.sh"
