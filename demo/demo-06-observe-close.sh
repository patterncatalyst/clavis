#!/usr/bin/env bash
# ============================================================
# Demo 6: Observe and close the loop
# Traces and metrics reach Grafana. A CVE is introduced,
# remediated, rebuilt and re-scanned clean. Then the two checks
# that need a real FIPS cluster.
#
# Proves: CRC-provable for observability, the remediation loop,
#   and the static "image bundles no crypto" check. The FIPS
#   module and Java TLS 1.3 under FIPS need a FIPS cluster:
#   CRC cannot run in cluster FIPS mode (no fips: true).
# Status: not yet run end to end on OpenShift Local. Read it without a
#   cluster with --explain.
#
# Run: ./demo-06-observe-close.sh [--explain]
# ============================================================
set -euo pipefail

DEMO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
. "$DEMO_DIR/lib.sh"
parse_args "$@"

banner "DEMO 06: Observe and close the loop"
status_note
crc_provable "observability, remediation loop, static no-bundled-crypto check"
needs_fips_cluster "FIPS module active; Java TLS 1.3 under FIPS"
echo

require_crc

step 1 "Traces and metrics in Grafana"
info "The services export OTLP to the in-cluster collector, which feeds Grafana."
run oc get route grafana -n "$CLAVIS_NS" -o jsonpath='{.spec.host}{"\n"}'
note "Open the route. Check the request trace for clavis-java and the rollout metrics."
PROVES "the delivered digest emits telemetry under its own service name"
pause "Press Enter to introduce a CVE"

step 2 "Introduce a CVE and watch the gate block it"
info "Pin a dependency to a version with a fixable CVE and push it."
show "git -C clavis-java commit -am 'test: pin vulnerable dependency'"
BAD_RUN_ID="$(new_run_id)-bad"
run tkn pipeline start clavis-java-build -n "$CLAVIS_NS" \
    --labels "$(run_label "$BAD_RUN_ID")" \
    --param git-revision="${CLAVIS_JAVA_BAD_SHA:-<commit-sha>}" \
    --param central-endpoint="$CLAVIS_CENTRAL_IN_CLUSTER" \
    --use-param-defaults \
    --workspace name=sbom,volumeClaimTemplateFile="$CLAVIS_HOME/clavis-java/tekton/sbom-pvc.yaml" \
    --workspace name=dockerconfig,secret=clavis-registry-auth \
    --showlog
expect_gate_failure "$CLAVIS_NS" "$BAD_RUN_ID"
if [ "$EXPLAIN" != "1" ]; then
    BAD_PR="$(run_name "$CLAVIS_NS" "$BAD_RUN_ID")"
    BAD_DIGEST="$(oc get pipelinerun "$BAD_PR" -n "$CLAVIS_NS" -o jsonpath='{.status.results[?(@.name=="IMAGE_DIGEST")].value}')"
    if [ -n "$BAD_DIGEST" ]; then
        fail "The vulnerable run emitted IMAGE_DIGEST=$BAD_DIGEST. The gate did not stop it."
        exit 1
    fi
    ok "No IMAGE_DIGEST result exists for the vulnerable run"
fi
PROVES "the pipeline stops; nothing is signed or deployed"

step 3 "Remediate, rebuild, re-scan clean"
info "Revert the pin to the fixed version, rebuild, and run the gate again."
STARTED="$(date +%s)"
FIXED_RUN_ID="$(new_run_id)-fixed"
run tkn pipeline start clavis-java-build -n "$CLAVIS_NS" \
    --labels "$(run_label "$FIXED_RUN_ID")" \
    --param git-revision="${CLAVIS_JAVA_FIXED_SHA:-<commit-sha>}" \
    --param central-endpoint="$CLAVIS_CENTRAL_IN_CLUSTER" \
    --use-param-defaults \
    --workspace name=sbom,volumeClaimTemplateFile="$CLAVIS_HOME/clavis-java/tekton/sbom-pvc.yaml" \
    --workspace name=dockerconfig,secret=clavis-registry-auth \
    --showlog
expect_run_succeeded "$CLAVIS_NS" "$FIXED_RUN_ID" "the fixed rebuild"
FIXED_DIGEST="<IMAGE_URL>@<IMAGE_DIGEST of the fixed run>"
if [ "$EXPLAIN" != "1" ]; then
    FIXED_PR="$(run_name "$CLAVIS_NS" "$FIXED_RUN_ID")"
    FIXED_URL="$(oc get pipelinerun "$FIXED_PR" -n "$CLAVIS_NS" -o jsonpath='{.status.results[?(@.name=="IMAGE_URL")].value}')"
    FIXED_SHA="$(oc get pipelinerun "$FIXED_PR" -n "$CLAVIS_NS" -o jsonpath='{.status.results[?(@.name=="IMAGE_DIGEST")].value}')"
    if [ -z "$FIXED_URL" ] || [ -z "$FIXED_SHA" ]; then
        fail "The fixed rebuild produced no IMAGE_URL / IMAGE_DIGEST."
        exit 1
    fi
    FIXED_DIGEST="$FIXED_URL@$FIXED_SHA"
fi
run roxctl image check --image "$FIXED_DIGEST" \
    --endpoint "$CLAVIS_CENTRAL"
if [ "$EXPLAIN" != "1" ]; then
    # Reached only if the re-scan exited 0 (set -e).
    ok "Loop closed in $(( $(date +%s) - STARTED )) seconds from pipeline start to clean scan (MTTR for this demo CVE)"
fi
PROVES "a fixed commit flows through build, gate, sign and re-scan with no manual step"

step 4 "Static check: the image bundles no crypto"
crc_provable "reads the image contents; needs no FIPS cluster"
info "The Java image must carry no crypto provider of its own, so it uses the host's."
run "$CLAVIS_HOME/clavis-java/scripts/verify-image.sh" "${CLAVIS_JAVA_IMAGE:-<local image>}"
PROVES "the image relies on the platform crypto module, not a bundled one"
pause "Press Enter for the FIPS-cluster checks"

step 5 "FIPS module active (deferred)"
needs_fips_cluster "CRC does not set fips: true, so this cannot be shown on CRC."
show "oc debug node/<node> -- chroot /host cat /proc/sys/crypto/fips_enabled    # expect 1"
PROVES "(on a FIPS cluster) the node kernel is in FIPS mode"

step 6 "Java TLS 1.3 under FIPS (deferred)"
needs_fips_cluster "Needs a node with the FIPS module active."
show "oc exec deploy/clavis-java -n $CLAVIS_NS -- curl -sk --tlsv1.3 https://localhost:8443/q/health"
PROVES "(on a FIPS cluster) the service completes a TLS 1.3 handshake with FIPS-approved groups"

echo
ok_final "Walkthrough complete. The FIPS-cluster checks remain deferred."
