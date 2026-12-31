#!/usr/bin/env bash
# ============================================================
# Demo 3: Air-gapped Python build
# Builds a signed transfer bundle on the connected side, shows the high
# side refuse a tampered copy and accept the real one, publishes the
# verified inputs to the cluster, and builds clavis-python with no network
# and an empty image store. Then verifies the Chains signature.
#
# Proves: CRC-provable for the flow, the signature check at the gap, and
#   the hermetic build. The gap is simulated on one node: the high side is
#   a namespace with egress denied (checked by demo 01), not a separate
#   network.
#
# Run: ./demo-03-airgap-python.sh [--explain]
#   CLAVIS_TRANSFER_KEY_DIR  where the transfer key lives
#                            (default: $CLAVIS_HOME/transfer-key, created if missing)
# ============================================================
set -euo pipefail

DEMO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
. "$DEMO_DIR/lib.sh"
parse_args "$@"

KEY_DIR="${CLAVIS_TRANSFER_KEY_DIR:-$CLAVIS_HOME/transfer-key}"

banner "DEMO 03: Air-gapped Python build"
status_note
crc_provable "signed bundle, verified ingest, hermetic build, signature"
require_crc
session
# The bundle is about 800 MB, and a copy is made to tamper with: keep both on
# disk, not in the memory-backed work directory or a tmpfs /tmp.
big="$(mktemp -d /var/tmp/clavis-bundle.XXXXXX)"

step 1 "Build the bundle on the low side"
info "Every input the build needs, by hash: the source at one commit, wheels and sdists, RPMs, vendored crates and the base images. One signature covers the checksum list."
low_side() {
    [ -f "$KEY_DIR/transfer-key.pem" ] || "$PYTHON/transfer/transfer-key.sh" "$KEY_DIR"
    (cd "$PYTHON" && transfer/make-bundle.sh "$big/bundle" "$KEY_DIR/transfer-key.pem")
}
act low_side
PROVES "the bundle names one commit and holds only hashed inputs"
pause "Press Enter to tamper with a copy"

step 2 "Tamper with a copy"
info "One byte appended to one wheel. The high side verifies the signature and every checksum before it unpacks anything."
tamper() {
    cp -r "$big/bundle" "$big/tampered"
    wheel=("$big"/tampered/wheels/fastapi-*)
    [ -f "${wheel[0]}" ] || { fail "no fastapi wheel in the bundle"; return 1; }
    printf 'x' >> "${wheel[0]}"
    if out="$("$PYTHON/transfer/ingest-bundle.sh" "$big/tampered" "$KEY_DIR/transfer-key.pub.pem" "$big/tampered-out" 2>&1)"; then
        printf '%s\n' "$out"; fail "the tampered bundle was accepted"; return 1
    fi
    printf '%s\n' "$out"
    grep -q '^REJECTED: ' <<<"$out" || { fail "ingest failed without a REJECTED verdict"; return 1; }
    [ ! -e "$big/tampered-out" ] || { fail "an output directory was created"; return 1; }
    echo "nothing unpacked"
    rm -rf -- "$big/tampered"
}
act tamper
PROVES "a changed input stops at the gap, before anything is unpacked"
pause "Press Enter to ingest the real bundle"

step 3 "Ingest and publish on the high side"
info "The real bundle verifies. publish.sh re-verifies the copy, then pushes the base images, the source context and the wheels into the cluster."
high_side() {
    "$PYTHON/transfer/ingest-bundle.sh" "$big/bundle" "$KEY_DIR/transfer-key.pub.pem" "$big/ingest"
    "$PYTHON/transfer/publish.sh" "$big/ingest" "$KEY_DIR/transfer-key.pub.pem"
}
act high_side
PROVES "only the verified copy reaches the cluster"
pause "Press Enter to build with no network"

step 4 "Build on the high side"
info "buildah runs with no network, an empty image store and --pull=never; uv installs with --no-index --require-hashes from the bundle."
build_python() {
    oc apply --server-side --force-conflicts -n "$CLAVIS_NS_HIGH" \
        -f "$PYTHON/shipwright/clusterbuildstrategy-buildah-airgap.yaml" -f "$PYTHON/shipwright/build.yaml" | applied
    "$GITOPS/tools/with-tool-images.sh" "$PYTHON/tekton/" |
        oc apply --server-side --force-conflicts -n "$CLAVIS_NS_HIGH" -f - | applied
    pr="$(oc create -n "$CLAVIS_NS_HIGH" -f "$PYTHON/tekton/pipelinerun.yaml" -o jsonpath='{.metadata.name}')"
    echo "PipelineRun started: $pr"
    run_outcome "$CLAVIS_NS_HIGH" "$pr" ||
        { tkn pipelinerun logs "$pr" -n "$CLAVIS_NS_HIGH" | tail -n 20; fail "PipelineRun $pr did not succeed"; return 1; }
    tkn pipelinerun logs "$pr" -n "$CLAVIS_NS_HIGH" | grep -E 'TOTAL:|emitted|ERROR' || true
    tkn pipelinerun describe "$pr" -n "$CLAVIS_NS_HIGH" | sed -n '/^Results/,/^Workspaces/p;/^Taskruns/,$p'
}
act build_python
PROVES "the image was built from the bundle alone, gated, and reported"
pause "Press Enter to verify the signature"

step 5 "Verify the signature and provenance"
verify_python() {
    digest="$(oc get pipelinerun "$pr" -n "$CLAVIS_NS_HIGH" -o jsonpath='{.status.results[?(@.name=="IMAGE_DIGEST")].value}')"
    valid_digest "$digest"
    wait_signed "$CLAVIS_NS_HIGH" "$pr"
    checks signing env PIPELINE=clavis-python "$GITOPS/infrastructure/verify-signing.sh" "$CLAVIS_NS_HIGH/clavis-python@$digest"
}
act verify_python
PROVES "the high-side image carries the same Chains signature and provenance as the Java lane"

echo
ok_final "Python lane done. Next: ./demo-04-scan-gate.sh"
