#!/usr/bin/env bash
# ============================================================
# Demo 6: Observe and close the loop
# Shows both lanes' traces in Tempo. Builds a commit that adds
# commons-text 1.9 (CVE-2022-42889) and watches the scan gate stop it,
# builds the fix, promotes it through the canary while Tempo shows each
# pod's requests, re-scans the digest that is running, and times the loop.
# Ends with the two checks that need a FIPS cluster.
#
# Promotions are commits in your clavis-gitops clone, as in demo 05.
#
# Proves: CRC-provable for observability and the remediation loop. The
#   FIPS module and Java TLS under FIPS need a cluster installed with
#   fips: true, which CRC cannot be.
#
# Run: ./demo-06-observe-close.sh [--explain]
#   CLAVIS_JAVA_BAD_SHA / CLAVIS_JAVA_FIXED_SHA  the two commits (default: the
#   pinned pair on clavis-java's reference/cve-loop branch; either must be
#   on that branch)
# ============================================================
set -euo pipefail

DEMO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
. "$DEMO_DIR/lib.sh"
parse_args "$@"

banner "DEMO 06: Observe and close the loop"
status_note
crc_provable "traces per service and per pod, gate failure, fix, canary, re-scan of the running digest, MTTR"
needs_fips_cluster "FIPS module active; Java TLS under FIPS"
require_crc
session
gitops_ready
# The commit that adds commons-text 1.9, and the one that fixes it.
CLAVIS_JAVA_BAD_SHA="${CLAVIS_JAVA_BAD_SHA:-018bd89a49cf2ae4480c93a4b5d1b3200b206ec8}"
CLAVIS_JAVA_FIXED_SHA="${CLAVIS_JAVA_FIXED_SHA:-9d4e59f6e3172eb1e3f162eca2802c506ea112db}"
if [ "$EXPLAIN" != "1" ]; then
    valid_sha "$CLAVIS_JAVA_BAD_SHA" CLAVIS_JAVA_BAD_SHA
    valid_sha "$CLAVIS_JAVA_FIXED_SHA" CLAVIS_JAVA_FIXED_SHA
    git -C "$JAVA" fetch -q origin reference/cve-loop
    for c in "$CLAVIS_JAVA_BAD_SHA" "$CLAVIS_JAVA_FIXED_SHA"; do
        git -C "$JAVA" merge-base --is-ancestor "$c" origin/reference/cve-loop ||
            { fail "$c is not on clavis-java's reference/cve-loop branch"; exit 1; }
    done
    grafana="https://$(oc get route grafana -n clavis-observability -o jsonpath='{.spec.host}')"
fi

step 1 "Traces from both lanes"
info "Both lanes export OTLP to the collector. Grafana is behind the OAuth proxy; this asks Tempo through it with your token."
telemetry() {
    echo "Grafana: $grafana"
    since="$(date +%s)"
    requests clavis-java 5
    requests clavis-python 5
    sleep 20
    traces="$(tempo '{name="GET /crypto-selftest"} | count_over_time() by (resource.service.name)' "$since")"
    printf '%s\n' "$traces"
    for lane in clavis-java clavis-python; do
        grep -q "^$lane [1-9]" <<<"$traces" || { fail "no traces from $lane"; return 1; }
    done
}
act telemetry
PROVES "the delivered digests emit traces under their own service names"
pause "Press Enter to build a commit with a Critical CVE"

step 2 "Build a commit with a Critical CVE"
info "The commit adds commons-text 1.9 (CVE-2022-42889, fixed in 1.10.0) to clavis-java."
BAD_ID="$(new_run_id)"
bad_build() {
    echo "commit $CLAVIS_JAVA_BAD_SHA"
    java_build "$BAD_ID" "$CLAVIS_JAVA_BAD_SHA" > "$work/bad.log" 2>&1
    ( expect_gate_failure "$CLAVIS_NS" "$BAD_ID" ) || { tail -n 20 "$work/bad.log"; return 1; }
    paused_at_failure=$PAUSED
    grep -oE "Fixable CVE-[0-9-]+ \(CVSS [0-9.]+\) \(severity [A-Za-z]+\) found in component '[^']+' \(version [^)]+\), resolved by version [0-9.]+" "$work/bad.log" | sort -u
    grep -E 'ERROR:[[:space:]]+Policy' "$work/bad.log" | sed 's/ - Possible remediation.*//'
}
act bad_build
PROVES "the pipeline stops at the gate: no digest is reported, so nothing is signed or delivered"
pause "Press Enter to build the fix"

step 3 "Build the fix"
info "The next commit moves commons-text to 1.15.0. The clock starts when this build starts."
FIXED_ID="$(new_run_id)"
fixed_build() {
    echo "commit $CLAVIS_JAVA_FIXED_SHA"
    paused_at_start=$PAUSED
    java_build "$FIXED_ID" "$CLAVIS_JAVA_FIXED_SHA" > "$work/fixed.log" 2>&1
    ( expect_run_succeeded "$CLAVIS_NS" "$FIXED_ID" "the fixed build" ) || { tail -n 20 "$work/fixed.log"; return 1; }
    grep -E 'TOTAL:|emitted' "$work/fixed.log"
}
act fixed_build
pause "Press Enter to promote it"

step 4 "Promote through the canary, watch it in Tempo"
info "One commit, as in demo 05. At the pause, 20 requests go to the Route and Tempo counts the ones each pod served."
canary() {
    pr="$(run_name "$CLAVIS_NS" "$FIXED_ID")"
    wait_signed "$CLAVIS_NS" "$pr"
    digest="$(oc get pipelinerun "$pr" -n "$CLAVIS_NS" -o jsonpath='{.status.results[?(@.name=="IMAGE_DIGEST")].value}')"
    valid_digest "$digest"
    old="$(oc get rollout clavis-java -n "$APPS_NS" -o jsonpath='{.status.stableRS}')"
    promote_to "$INTERNAL_REG/$CLAVIS_NS/clavis-java@$digest" "promote clavis-java ${digest:7:12} (commons-text fix)"
    oc apply -k "$GITOPS/argocd/" | applied
    oc wait rollout/clavis-java -n "$APPS_NS" --for=jsonpath='{.status.phase}'=Paused --timeout=180s
    since="$(date +%s)"
    requests clavis-java 20
    sleep 20
    traces="$(tempo '{resource.service.name="clavis-java" && name="GET /crypto-selftest"} | count_over_time() by (resource.host.name)' "$since")"
    printf '%s\n' "$traces"
    hash="$(oc get rollout clavis-java -n "$APPS_NS" -o jsonpath='{.status.currentPodHash}')"
    echo "canary hash $hash"
    grep -q "^clavis-java-$hash-[a-z0-9]* [1-9]" <<<"$traces" || { fail "the canary pod served no traced requests"; return 1; }
}
act canary
PROVES "the canary pod answers real requests on the new digest before anyone promotes it"
pause "Press Enter to promote and re-scan"

step 5 "Promote, re-scan what is running, stop the clock"
info "The finding closes only when the digest the pods run scans clean, so wait for the old pod to go first."
close_loop() {
    oc argo rollouts promote clavis-java -n "$APPS_NS"
    oc argo rollouts status clavis-java -n "$APPS_NS" --timeout 180s
    oc wait pod -n "$APPS_NS" -l rollouts-pod-template-hash="$old" --for=delete --timeout=120s
    running="$(oc get pods -n "$APPS_NS" -l app.kubernetes.io/name=clavis-java --field-selector=status.phase=Running \
        -o jsonpath='{range .items[*]}{.status.containerStatuses[0].imageID}{"\n"}{end}' | sort -u)"
    echo "$running"
    [ -n "$running" ] || { fail "no clavis-java pod is running"; return 1; }
    [ "$(printf '%s\n' "$running" | wc -l)" -eq 1 ] || { fail "the pods run more than one image"; return 1; }
    case "$running" in
        *"@$digest") ;;
        *) fail "the running image is not the fixed digest $digest"; return 1 ;;
    esac
    rox image scan --image "$running" --namespace "$CLAVIS_NS" --output json > "$work/scan.json"
    fixable="$(jq '[(.result.vulnerabilities // [])[] | select(.cveSeverity == "CRITICAL" or .cveSeverity == "IMPORTANT") | select(.componentFixedVersion != "")] | length' "$work/scan.json")"
    cve="$(jq '[(.result.vulnerabilities // [])[] | select(.cveId == "CVE-2022-42889")] | length' "$work/scan.json")"
    components="$(jq '.result.summary["TOTAL-COMPONENTS"] // 0' "$work/scan.json")"
    echo "components scanned: $components"
    echo "fixable Important or Critical: $fixable"
    echo "CVE-2022-42889 findings: $cve"
    [ "$components" -gt 0 ] || { fail "the scan saw no components"; return 1; }
    [ "$fixable" -eq 0 ] && [ "$cve" -eq 0 ] || { fail "the running digest still has fixable findings"; return 1; }
    rox image check --image "$running" --namespace "$CLAVIS_NS" --send-notifications=false > "$work/check.txt" 2>&1 ||
        { cat "$work/check.txt"; fail "the running digest fails the image check"; return 1; }
    clean="$(date +%s)"
    echo "image check passed"
    failed="$(oc get pipelinerun "$(run_name "$CLAVIS_NS" "$BAD_ID")" -n "$CLAVIS_NS" -o jsonpath='{.status.completionTime}')"
    started="$(oc get pipelinerun "$(run_name "$CLAVIS_NS" "$FIXED_ID")" -n "$CLAVIS_NS" -o jsonpath='{.metadata.creationTimestamp}')"
    # time spent at the presenter's prompts is not part of the loop
    s=$(( clean - $(date -d "$started" +%s) - (PAUSED - paused_at_start) )); echo "fix build to clean    $((s / 60))m$((s % 60))s"
    s=$(( clean - $(date -d "$failed" +%s) - (PAUSED - paused_at_failure) )); echo "failure to clean      $((s / 60))m$((s % 60))s"
}
act close_loop
PROVES "the fixed digest is the one running, it scans clean, and the loop has a measured time"
pause "Press Enter for the FIPS checks"

step 6 "What needs a FIPS cluster"
needs_fips_cluster "FIPS mode is set when a cluster is installed; CRC cannot be installed with fips: true."
fips() {
    node="$(oc get nodes -o name | sed -n 1p)"
    oc debug "$node" -q -- chroot /host cat /proc/sys/crypto/fips_enabled
}
act fips
info "0 means the kernel's FIPS mode is off on this node. On a FIPS cluster the same command prints 1, and then:"
show "oc exec deploy/clavis-java -n $APPS_NS -- curl -s localhost:8080/tls-selftest    # TLS 1.3 handshake with FIPS-approved groups"
PROVES "the deferred checks are named with the command that would prove them, and nothing here claims them"

echo
ok_final "Walkthrough complete. The FIPS-cluster checks remain deferred."
