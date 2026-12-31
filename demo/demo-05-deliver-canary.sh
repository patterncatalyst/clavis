#!/usr/bin/env bash
# ============================================================
# Demo 5: Deliver with Argo CD and Rollouts
# Promotes the newest signed digest with one commit to the clavis-gitops
# clone, watches the canary pause at 50%, checks it and promotes it. Then
# promotes a digest the pipeline never signed, watches admission refuse
# Argo CD's sync, and rolls back with git revert.
#
# The promotions are commits in your clavis-gitops clone; Argo CD reads the
# Applications from what you apply. Run it on a branch you can throw away.
#
# Proves: CRC-provable. Promotion is a commit, traffic moves in steps,
#   admission checks the delivery controllers, and rollback is a revert.
#
# Run: ./demo-05-deliver-canary.sh [--explain]
# ============================================================
set -euo pipefail

DEMO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
. "$DEMO_DIR/lib.sh"
parse_args "$@"

banner "DEMO 05: Deliver, canary, rollback"
status_note
crc_provable "promotion by commit, paused canary, admission at sync, revert"
require_crc
gitops_ready

step 1 "Delivery as it stands"
info "The clavis Argo CD and the Rollouts controller run in clavis-delivery, where RHACS admission checks them."
state() {
    oc apply -k "$GITOPS/argocd/" | applied
    oc get application -n clavis-delivery
    oc argo rollouts list rollouts -n "$APPS_NS"
}
act state
pause "Press Enter to promote the new digest"

step 2 "Promote the newest signed digest"
info "One commit changes the digest in the Application. The Rollout starts one pod on it and pauses."
promote() {
    digest="$(signed_digest "$CLAVIS_NS")"
    valid_digest "$digest"
    old="$(oc get rollout clavis-java -n "$APPS_NS" -o jsonpath='{.status.stableRS}')"
    promote_to "$INTERNAL_REG/$CLAVIS_NS/clavis-java@$digest" "promote clavis-java ${digest:7:12}"
    oc apply -k "$GITOPS/argocd/" | applied
    oc wait rollout/clavis-java -n "$APPS_NS" --for=jsonpath='{.status.phase}'=Paused --timeout=180s
    oc argo rollouts get rollout clavis-java -n "$APPS_NS" --no-color | sed -n '1,11p'
}
act promote
PROVES "a promotion is a commit, and the canary waits for a decision"
pause "Press Enter to check the canary and promote"

step 3 "Check the canary and promote"
decide() {
    canary="$(oc get rollout clavis-java -n "$APPS_NS" -o jsonpath='{.status.currentPodHash}')"
    ready="$(oc exec -n "$APPS_NS" "$(oc get pod -n "$APPS_NS" -l rollouts-pod-template-hash="$canary" -o name | sed -n 1p)" \
        -- curl -sf localhost:8080/q/health/ready)"
    jq -c . <<<"$ready"
    jq -e '.status == "UP"' <<<"$ready" >/dev/null || { fail "the canary is not ready"; return 1; }
    oc argo rollouts promote clavis-java -n "$APPS_NS"
    oc argo rollouts status clavis-java -n "$APPS_NS" --timeout 180s
    oc wait pod -n "$APPS_NS" -l rollouts-pod-template-hash="$old" --for=delete --timeout=120s
}
act decide
PROVES "the new digest serves all traffic only after someone looked at it"
pause "Press Enter to promote the wrong digest"

step 4 "Promote a digest the pipeline never signed"
info "A digest copied from the wrong place. Argo CD syncs it; RHACS admission refuses the patch."
wrong() {
    stable="$(oc get rollout clavis-java -n "$APPS_NS" -o jsonpath='{.status.stableRS}')"
    promote_to "$UNSIGNED_IMAGE" "promote clavis-java (wrong digest)"
    oc apply -k "$GITOPS/argocd/" | applied
    refused=""
    for _ in $(seq 40); do
        refused="$(sync_failure "$UNSIGNED_IMAGE")"
        [ -n "$refused" ] && break
        sleep 3
    done
    [ -n "$refused" ] || { fail "no failed sync of the unsigned image after two minutes"; return 1; }
    oc get application clavis-java -n clavis-delivery
    grep -E '^Policy:|is not verified' <<<"$refused" || true
    grep -q 'clavis: image not signed by the Chains key' <<<"$refused" ||
        { fail "the sync failed for another reason"; return 1; }
    [ "$(oc get rollout clavis-java -n "$APPS_NS" -o jsonpath='{.status.stableRS}')" = "$stable" ] ||
        { fail "the stable ReplicaSet changed"; return 1; }
    oc argo rollouts list rollouts -n "$APPS_NS"
}
# If the script stops while the wrong digest is HEAD, say how to undo it.
wrong_hint() {
    [ "$(git -C "$GITOPS" log -1 --format=%s)" = "promote clavis-java (wrong digest)" ] || return 0
    warn "the wrong-digest commit is still HEAD; undo it with: git -C $GITOPS revert --no-edit HEAD && oc apply -k $GITOPS/argocd/"
}
[ "$EXPLAIN" = "1" ] || trap wrong_hint EXIT
act wrong
PROVES "the delivery controllers cannot run an unsigned image either; the running pods never changed"
pause "Press Enter to roll back"

step 5 "Roll back with git revert"
info "The revert puts the signed digest back in git. Ending the failed sync stops Argo CD retrying the unsigned one."
rollback() {
    [ "$(git -C "$GITOPS" log -1 --format=%s)" = "promote clavis-java (wrong digest)" ] ||
        { fail "HEAD of $GITOPS is not the wrong-digest commit; not reverting"; return 1; }
    git -C "$GITOPS" revert --no-edit HEAD | sed -n 1p
    oc apply -k "$GITOPS/argocd/" | applied
    if [ "$(oc get application clavis-java -n clavis-delivery -o jsonpath='{.status.operationState.phase}')" = Running ]; then
        oc patch application clavis-java -n clavis-delivery --type merge \
            -p '{"status":{"operationState":{"phase":"Terminating"}}}'
    fi
    synced=""
    for _ in $(seq 40); do
        synced="$(oc get application clavis-java -n clavis-delivery -o jsonpath='{.status.sync.status}/{.status.operationState.phase}')"
        case "$synced" in Synced/Running|Synced/Terminating) ;; Synced/*) break ;; esac
        sleep 3
    done
    oc get application clavis-java -n clavis-delivery \
        -o 'custom-columns=NAME:.metadata.name,SYNC:.status.sync.status,HEALTH:.status.health.status,LAST-SYNC:.status.operationState.phase'
    case "$synced" in
        Synced/Running|Synced/Terminating) fail "clavis-java is still syncing ($synced)"; return 1 ;;
        Synced/*) ;;
        *) fail "clavis-java is not back in sync (${synced:-unknown})"; return 1 ;;
    esac
}
act rollback
trap - EXIT
PROVES "a bad promotion is undone by reverting its commit"

echo
ok_final "Delivery shown. Next: ./demo-06-observe-close.sh"
