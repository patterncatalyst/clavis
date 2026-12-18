#!/usr/bin/env bash
# ============================================================
# Demo 5: Delivery and canary
# Argo CD syncs digest-pinned manifests from clavis-gitops.
# Argo Rollouts runs a canary, then promotes and rolls back.
#
# Proves: CRC-provable. Digest-pinned sync and canary behavior.
# Status: not yet run end to end. Needs CRC 5, which is not yet
#   stood up. Read it without a cluster with --explain.
#
# Run: ./demo-05-deliver-canary.sh [--explain]
# ============================================================
set -euo pipefail

DEMO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
. "$DEMO_DIR/lib.sh"
parse_args "$@"

banner "DEMO 05: Deliver by digest, canary, rollback"
status_note
crc_provable "GitOps sync by digest, canary promote and rollback"
echo

require_crc

step 1 "Create the Argo CD Application"
info "The Application points at clavis-gitops. Its manifests reference images by digest, never by tag."
run oc apply -f "$CLAVIS_HOME/clavis-gitops/argocd/application.yaml" -n openshift-gitops
run oc get application -n openshift-gitops
PROVES "the cluster state is whatever Git says it is"
pause "Press Enter to sync"

step 2 "Sync"
run argocd app sync clavis --core
run argocd app wait clavis --core --health
PROVES "intent: the running image digest matches the digest in Git. No comparison is made here; compare the digests in the next output by eye"
run oc get deploy,rollout -n "$CLAVIS_NS" -o wide

step 3 "Roll a new digest through the canary"
info "Commit the new IMAGE_DIGEST from demo 02 into clavis-gitops. Argo CD syncs; Rollouts shifts traffic in steps."
show "git -C clavis-gitops commit -am 'chore: bump clavis-java digest'"
run oc argo rollouts get rollout clavis-java -n "$CLAVIS_NS" --watch
pause "Press Enter to promote"
run oc argo rollouts promote clavis-java -n "$CLAVIS_NS"
PROVES "traffic moves to the new digest in steps, not all at once"

step 4 "Roll back"
info "Push a digest that fails its analysis or abort the rollout."
run oc argo rollouts abort clavis-java -n "$CLAVIS_NS"
run oc argo rollouts undo clavis-java -n "$CLAVIS_NS"
PROVES "a bad release returns to the last good digest"

echo
ok_final "Delivery shown. Next: ./demo-06-observe-close.sh"
