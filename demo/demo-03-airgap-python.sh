#!/usr/bin/env bash
# ============================================================
# Demo 3: Air-gapped Python build
# Curates hashed inputs on the connected side, carries them
# through a verified transfer gate, and builds clavis-python on
# the high side with --no-index --require-hashes.
#
# Proves: CRC-provable for the flow and the hash enforcement.
#   The air gap is simulated on one node; the transfer is a copy
#   between two namespaces, not a physical boundary.
# Status: not yet run end to end on OpenShift Local. Read it without a
#   cluster with --explain.
#
# Run: ./demo-03-airgap-python.sh [--explain]
# ============================================================
set -euo pipefail

DEMO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
. "$DEMO_DIR/lib.sh"
parse_args "$@"

banner "DEMO 03: Air-gapped Python build"
status_note
crc_provable "hashed inputs, transfer verification, offline build"
echo

require_crc

step 1 "Curate the inputs on the low side"
info "Resolve once, with network, into a lockfile where every file has a hash."
run git clone "$CLAVIS_ORG/clavis-python" clavis-python
run uv lock --directory clavis-python
run uv export --directory clavis-python --frozen --no-dev --no-emit-project --format requirements-txt -o requirements.txt
PROVES "every wheel and sdist the build may use has a recorded digest"
pause "Press Enter to cross the transfer gate"

step 2 "Verified transfer gate"
info "The bundle carries wheels, build tools and the lockfile. The gate re-checks every digest before anything enters the high side."
run "$CLAVIS_HOME/clavis-python/transfer/verify-bundle.sh" bundle/
PROVES "intent: the gate re-checks digests before the high side sees a bundle. This run verifies an untampered bundle; the tampered-bundle rejection is asserted in the first end-to-end run"
note "On CRC the transfer is simulated: bundle contents are copied into $CLAVIS_NS_HIGH on the same node."
run oc rsync bundle/ "deploy/pypi-mirror:/data" -n "$CLAVIS_NS_HIGH"

step 3 "Build on the high side with no network"
info "AIRGAP=1 uses --no-index --find-links against the internal mirror, with --require-hashes."
run oc apply -k "$CLAVIS_HOME/clavis-python/shipwright" -n "$CLAVIS_NS_HIGH"
apply_with_tool_images "$CLAVIS_HOME/clavis-python/tekton" -n "$CLAVIS_NS_HIGH"
RUN_ID="$(new_run_id)"
run tkn pipeline start clavis-python -n "$CLAVIS_NS_HIGH" \
    --labels "$(run_label "$RUN_ID")" \
    --use-param-defaults \
    --param central-endpoint="$CLAVIS_CENTRAL_IN_CLUSTER" \
    --serviceaccount clavis-builder \
    --workspace name=sbom,volumeClaimTemplateFile="$CLAVIS_HOME/clavis-python/tekton/sbom-pvc.yaml" \
    --workspace name=registry-auth,secret=clavis-registry-auth \
    --showlog
expect_run_succeeded "$CLAVIS_NS_HIGH" "$RUN_ID" "the Python pipeline run"
PR="$(run_name "$CLAVIS_NS_HIGH" "$RUN_ID")"
PROVES "intent: the build installs from the internal mirror only. Egress blocking is checked by clavis-gitops infrastructure/verify-airgap.sh; this step does not assert it yet"

step 4 "Show the hash check rejecting a substitute"
info "Edit one hash in the exported requirements and rerun the install. It must fail."
show "uv pip install --no-index --find-links ./wheels --require-hashes -r requirements.tampered.txt"
PROVES "intent: the lockfile is the allow-list. The tampered-install failure is shown as a command only; the live assertion lands in the first end-to-end run"

step 5 "Gate, emit, sign"
info "The same scan-gate, emit-image and Chains path as the Java lane, using the offline vulnerability database."
run tkn pipelinerun describe "$PR" -n "$CLAVIS_NS_HIGH"
PROVES "the run record shows the gate, emit and sign tasks that ran. Comparing them with the Java lane is left to the reader; the live assertion lands in the first end-to-end run"

echo
ok_final "Python lane done. Next: ./demo-04-scan-gate.sh"
