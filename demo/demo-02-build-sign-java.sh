#!/usr/bin/env bash
# ============================================================
# Demo 2: Build, scan, and sign the Java image
# Runs the clavis-java pipeline and shows each task hand a
# digest to the next, ending in a signature on the gated digest.
#
# Proves: CRC-provable. The pipeline order, the digest handoff,
#   the Chains signature, and the SBOM stored beside the gated digest.
# Status: the Java path (demos 01, 02 and 04) has been run piecewise on
#   OpenShift Local 4.22.14, not yet end to end as one walkthrough. Read it
#   without a cluster with --explain.
#
# Run: ./demo-02-build-sign-java.sh [--explain]
# ============================================================
set -euo pipefail

DEMO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
. "$DEMO_DIR/lib.sh"
parse_args "$@"

banner "DEMO 02: Build, scan, and sign clavis-java"
status_note
crc_provable "pipeline flow, signature, SBOM"
echo

require_crc

step 1 "Apply the Shipwright and Tekton resources"
info "clavis-java carries the ClusterBuildStrategy, Build, Pipeline, Tasks and RBAC."
run oc apply -k "$CLAVIS_HOME/clavis-java/shipwright"
apply_with_tool_images "$CLAVIS_HOME/clavis-java/tekton"
PROVES "the build and the pipeline are declarative cluster resources"

step 2 "Start the pipeline on a pinned commit"
info "git-revision is a commit SHA, never a branch name, so the run is reproducible."
RUN_ID="$(new_run_id)"
run tkn pipeline start clavis-java-build -n "$CLAVIS_NS" \
    --labels "$(run_label "$RUN_ID")" \
    --use-param-defaults \
    --param git-revision="${CLAVIS_JAVA_SHA:-<commit-sha>}" \
    --param central-endpoint="$CLAVIS_CENTRAL_IN_CLUSTER" \
    --workspace name=sbom,volumeClaimTemplateFile="$CLAVIS_HOME/clavis-java/tekton/sbom-pvc.yaml" \
    --workspace name=dockerconfig,secret=clavis-registry-auth \
    --showlog
expect_run_succeeded "$CLAVIS_NS" "$RUN_ID" "the Java pipeline run"
PR="$(run_name "$CLAVIS_NS" "$RUN_ID")"
pause "Press Enter to walk through the task results"

step 3 "Read the handoff between tasks"
info "create-buildrun makes a BuildRun. await-buildrun waits and returns BUILT_REPO and BUILT_SHA."
info "syft-sbom stores an SPDX SBOM under a tag derived from the digest. scan-gate runs roxctl image check and fails closed."
info "emit-image runs last and is the only task that returns IMAGE_URL and IMAGE_DIGEST."
run tkn pipelinerun describe "$PR" -n "$CLAVIS_NS"
PROVES "only a digest that passed the gate is ever exposed for signing"

step 4 "Confirm Tekton Chains signed that digest"
info "Chains matches result names ending in IMAGE_URL / IMAGE_DIGEST. BUILT_REPO and BUILT_SHA are named to stay out of its reach."
if [ "$EXPLAIN" = "1" ]; then
    show "DIGEST=\$(oc get pipelinerun $PR -n $CLAVIS_NS -o jsonpath='{.status.results[?(@.name==\"IMAGE_DIGEST\")].value}')"
else
    DIGEST="$(oc get pipelinerun "$PR" -n "$CLAVIS_NS" -o jsonpath='{.status.results[?(@.name=="IMAGE_DIGEST")].value}')"
    URL="$(oc get pipelinerun "$PR" -n "$CLAVIS_NS" -o jsonpath='{.status.results[?(@.name=="IMAGE_URL")].value}')"
fi
run cosign verify --key k8s://"${CLAVIS_CHAINS_NS:-openshift-pipelines}"/signing-secrets --insecure-ignore-tlog "${URL:-<IMAGE_URL>}@${DIGEST:-<IMAGE_DIGEST>}"
PROVES "key-based signature verifies with no Rekor and no Fulcio"

step 5 "Fetch the SBOM stored for the same digest"
info "The OpenShift registry has no referrers API, so the SBOM sits under the tag sha256-<hex>.sbom, the cosign convention."
SBOM_TAG="sha256-$(printf '%s' "${DIGEST:-sha256:<hex>}" | sed 's/^sha256://').sbom"
run oras manifest fetch --pretty "${URL:-<IMAGE_URL>}:$SBOM_TAG"
PROVES "the SBOM is named by the exact gated digest, not by a release tag"

echo
ok_final "Java lane done. Next: ./demo-03-airgap-python.sh"
