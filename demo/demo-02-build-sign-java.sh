#!/usr/bin/env bash
# ============================================================
# Demo 2: Build, scan, and sign the Java image
# Runs the clavis-java pipeline on a pinned commit, follows the digest
# from task to task, then verifies the Chains signature and provenance
# and reads the SBOM stored beside the digest.
#
# Proves: CRC-provable. Only a digest that passed the scan gate is
#   reported, signed, and given provenance; the SBOM is named by it.
#
# Run: ./demo-02-build-sign-java.sh [--explain]
#   CLAVIS_JAVA_SHA=<commit>  build this commit (default: clavis-java origin/main)
# ============================================================
set -euo pipefail

DEMO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
. "$DEMO_DIR/lib.sh"
parse_args "$@"

banner "DEMO 02: Build, scan, and sign clavis-java"
status_note
crc_provable "pipeline, digest handoff, Chains signature, provenance, SBOM"
require_crc
session

step 1 "Apply the build and the pipeline"
info "Shipwright builds the image; the Tekton pipeline wraps it with the SBOM, the scan gate and the digest handoff."
apply_java() {
    oc apply -k "$JAVA/shipwright/" | applied
    "$GITOPS/tools/with-tool-images.sh" "$JAVA/tekton/" | oc apply -f - | applied
}
act apply_java
PROVES "the build and the pipeline are cluster resources from git, with tool images by recorded digest"

step 2 "Run the pipeline on a pinned commit"
info "git-revision is a commit SHA, never a branch. The pipeline clones clavis-java from GitHub at that commit."
if [ "$EXPLAIN" != "1" ]; then
    if [ -z "${CLAVIS_JAVA_SHA:-}" ]; then
        git -C "$JAVA" fetch -q origin main
        CLAVIS_JAVA_SHA="$(git -C "$JAVA" rev-parse origin/main)"
    fi
    valid_sha "$CLAVIS_JAVA_SHA" CLAVIS_JAVA_SHA
fi
RUN_ID="$(new_run_id)"
build() {
    echo "commit $CLAVIS_JAVA_SHA"
    java_build "$RUN_ID" "$CLAVIS_JAVA_SHA"
}
act build
[ "$EXPLAIN" = "1" ] || expect_run_succeeded "$CLAVIS_NS" "$RUN_ID" "the Java pipeline run"
pause "Press Enter to follow the digest"

step 3 "Follow the digest"
info "await-buildrun hands the built digest on as BUILT_SHA, a name Chains ignores. Only emit-image, after the gate, reports IMAGE_DIGEST."
follow() {
    pr="$(run_name "$CLAVIS_NS" "$RUN_ID")"
    tkn pipelinerun describe "$pr" -n "$CLAVIS_NS" | sed -n '/^Results/,/^Workspaces/p;/^Taskruns/,$p'
    digest="$(oc get pipelinerun "$pr" -n "$CLAVIS_NS" -o jsonpath='{.status.results[?(@.name=="IMAGE_DIGEST")].value}')"
}
act follow
pause "Press Enter to verify the signature"

step 4 "Verify the signature and the provenance"
info "Chains signed the reported digest with the cluster's key. cosign reads the public key from the Secret; there is no Rekor and no Fulcio."
verify() {
    wait_signed "$CLAVIS_NS" "$pr"
    registry_login
    img="$reg/clavis/clavis-java@$digest"
    # cosign reports its checks on stderr; keep it, and show it if a check fails.
    cos verify --key "k8s://$CHAINS_NS/signing-secrets" --insecure-ignore-tlog "$img" \
        > "$work/sig.json" 2> "$work/cosign.err" || { cat "$work/cosign.err" >&2; return 1; }
    jq '.[0].critical' "$work/sig.json"
    cos verify-attestation --key "k8s://$CHAINS_NS/signing-secrets" --insecure-ignore-tlog \
        --type slsaprovenance "$img" > "$work/att.json" 2> "$work/cosign.err" || { cat "$work/cosign.err" >&2; return 1; }
    jq -r '.payload | @base64d | fromjson | .predicate | select(.buildType | endswith("/PipelineRun")) |
          "pipeline: \(.invocation.environment.labels["tekton.dev/pipeline"])",
          "revision: \(.invocation.parameters["git-revision"])",
          (.buildConfig.tasks[] | "task: \(.name) \(.status)")' "$work/att.json"
}
act verify
PROVES "the signature verifies against the cluster key, and the provenance names the commit and every task"
pause "Press Enter to read the SBOM"

step 5 "Read the SBOM stored for the digest"
info "The registry has no referrers API, so the SBOM sits under the tag sha256-<hex>.sbom."
sbom() {
    orasr pull -o "$work/sbom" "$reg/clavis/clavis-java:sha256-${digest#sha256:}.sbom" >/dev/null
    jq -r '.spdxVersion, "\(.packages | length) packages"' "$work/sbom/sbom.spdx.json"
    jq -r '[.packages[].externalRefs[]? | select(.referenceType=="purl") | .referenceLocator
            | capture("^pkg:(?<t>[a-z]+)/").t] | group_by(.) | map("\(.[0]) \(length)") | .[]' "$work/sbom/sbom.spdx.json"
}
act sbom
PROVES "the SBOM is named by the exact gated digest, not by a release tag"

echo
ok_final "Java lane done. Next: ./demo-03-airgap-python.sh"
