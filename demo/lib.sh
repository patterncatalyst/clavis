#!/usr/bin/env bash
# Names set here are used by the step scripts that source this file.
# shellcheck disable=SC2034
# ============================================================
# clavis demo: shared helpers, sourced by the step scripts.
#
# Each demo step is a bash function. `act <function>` prints the function's
# commands and then runs it, so what the audience reads is what runs.
# --explain prints the same listing and runs nothing.
# ============================================================

# Guard against re-sourcing.
if [ -n "${CLAVIS_DEMO_LIB_LOADED:-}" ]; then
    return 0
fi
CLAVIS_DEMO_LIB_LOADED=1

CYAN=$'\033[0;36m'
GREEN=$'\033[0;32m'
RED=$'\033[0;31m'
YELLOW=$'\033[1;33m'
BLUE=$'\033[0;34m'
DIM=$'\033[2m'
BOLD=$'\033[1m'
RESET=$'\033[0m'

# EXPLAIN=1 prints the narration and the commands without running them.
EXPLAIN="${CLAVIS_EXPLAIN:-0}"

CLAVIS_NS="${CLAVIS_NS:-clavis}"
CLAVIS_NS_HIGH="${CLAVIS_NS_HIGH:-clavis-highside}"
APPS_NS="${CLAVIS_APPS_NS:-clavis-apps}"
CHAINS_NS="${CLAVIS_CHAINS_NS:-openshift-pipelines}"
# Pipeline runs reach Central here; clavis-gitops admission requires this value.
CENTRAL_IN_CLUSTER="central.stackrox.svc:443"
INTERNAL_REG="image-registry.openshift-image-registry.svc:5000"
# Directory holding local clones of clavis-java, clavis-python and clavis-gitops.
CLAVIS_HOME="${CLAVIS_HOME:-$HOME/Dev}"
GITOPS="$CLAVIS_HOME/clavis-gitops"
JAVA="$CLAVIS_HOME/clavis-java"
PYTHON="$CLAVIS_HOME/clavis-python"
# An image the Chains key never signed (UBI 10 minimal, by digest).
UNSIGNED_IMAGE="registry.access.redhat.com/ubi10/ubi-minimal:10.3@sha256:e4afdd8e55559329964e4935c83bfe0dafe65dd3ece550c4e5f531127b6c31ae"

# run-all.sh runs each step as its own process, so an `eval "$(crc oc-env)"`
# in one step does not reach the next. Put CRC's oc on PATH here instead.
# Only the PATH line is taken from its output; nothing else is evaluated.
if ! command -v oc >/dev/null 2>&1 && command -v crc >/dev/null 2>&1; then
    crc_oc_path="$(crc oc-env 2>/dev/null | sed -n 's/^export PATH="\([^"$`]*\):\$PATH"$/\1/p' | sed -n 1p)" || true
    if [ -n "$crc_oc_path" ] && [ -x "$crc_oc_path/oc" ]; then
        PATH="$crc_oc_path:$PATH"
    fi
    unset crc_oc_path
fi

# The colour variables hold literal escape bytes, so every helper prints
# its text through %s: a backslash in a value is printed, never interpreted.
banner() {
    printf '\n%s%s%s\n' "$GREEN" "================================================================" "$RESET"
    printf '%s%s  %s%s\n' "$GREEN" "$BOLD" "$*" "$RESET"
    printf '%s%s%s\n' "$GREEN" "================================================================" "$RESET"
}

info() { printf '  %s%s%s\n' "$CYAN" "$*" "$RESET"; }
warn() { printf '  %sWARN: %s%s\n' "$YELLOW" "$*" "$RESET"; }
ok()   { printf '  %sOK: %s%s\n' "$GREEN" "$*" "$RESET"; }
fail() { printf '  %s%sFAIL: %s%s\n' "$RED" "$BOLD" "$*" "$RESET" >&2; }
note() { printf '  %s%s%s\n' "$BLUE" "$*" "$RESET"; }

step() {
    printf '\n%s%sStep %s: %s%s\n' "$YELLOW" "$BOLD" "$1" "$2" "$RESET"
}

# Label what a step proves.
PROVES() {
    printf '  %sProves:%s %s\n' "$BOLD" "$RESET" "$*"
}

crc_provable() {
    printf '  %s[CRC-provable]%s %s\n' "$GREEN" "$RESET" "$*"
}

needs_fips_cluster() {
    printf '  %s[needs a FIPS cluster]%s %s\n' "$RED" "$RESET" "$*"
}

# Wait for Enter. Skipped in explain mode or when stdin is not a terminal.
# PAUSED accumulates the seconds spent waiting, so a timed span can leave
# the presenter's talking out of its total.
PAUSED=0
pause() {
    local t0
    if [ "$EXPLAIN" = "1" ] || [ ! -t 0 ]; then
        return 0
    fi
    t0=$(date +%s)
    read -rp "  ${YELLOW}> ${*:-Press Enter to continue}${RESET} " _ || true
    PAUSED=$(( PAUSED + $(date +%s) - t0 ))
}

# Final success line. In explain mode nothing ran, so the line says so.
ok_final() {
    if [ "$EXPLAIN" = "1" ]; then
        printf '  %s[EXPLAIN] %s (narration only, nothing was run)%s\n' "$YELLOW" "$*" "$RESET"
    else
        ok "$*"
    fi
}

# act <function>: print the body of a step function, then run it (not in
# explain mode). The function runs in this shell, so the variables it sets
# carry to later steps. Returns the function's status.
act() {
    declare -f "$1" | sed '1,2d;$d' | sed -e 's/;$//' -e "s/^    /  ${DIM}|${RESET} /"
    if [ "$EXPLAIN" = "1" ]; then
        return 0
    fi
    "$1"
}

# Print a command that is shown but never run.
show() {
    printf '  %s$%s %s\n' "$DIM" "$RESET" "$*"
}

# valid_sha <value> <name>: exit unless the value is a full 40-hex commit SHA.
# git-revision is a commit, never a branch, so every run is reproducible.
valid_sha() {
    case "$1" in
        *[!0-9a-f]*|"") fail "$2 must be a 40-character commit SHA (got '$1')"; exit 1 ;;
    esac
    [ "${#1}" -eq 40 ] || { fail "$2 must be a 40-character commit SHA (got '$1')"; exit 1; }
}

# Parse the flags every step script accepts.
parse_args() {
    while [ $# -gt 0 ]; do
        case "$1" in
            --explain) EXPLAIN=1 ;;
            -h|--help)
                echo "Usage: $0 [--explain]"
                echo "  --explain  print the narration and commands without a cluster"
                exit 0
                ;;
            *) echo "unknown arg: $1" >&2; exit 1 ;;
        esac
        shift
    done
    export CLAVIS_EXPLAIN="$EXPLAIN"
}

# Stop early with a clear message when no cluster is reachable.
require_crc() {
    if [ "$EXPLAIN" = "1" ]; then
        warn "Explain mode: cluster commands are printed, not run."
        return 0
    fi
    if ! command -v oc >/dev/null 2>&1; then
        fail "oc is not installed. This step needs OpenShift Local."
        info "Read the walkthrough without a cluster: $0 --explain"
        exit 1
    fi
    if ! oc whoami >/dev/null 2>&1; then
        fail "No cluster reachable. Start OpenShift Local (demo-01-bootstrap.sh) first."
        info "Read the walkthrough without a cluster: $0 --explain"
        exit 1
    fi
    ok "Cluster reachable as $(oc whoami)"
}

# applied: read `oc apply` output, print the objects that changed and a
# count. Under pipefail a failed apply still fails the pipeline.
applied() {
    awk '/ (created|configured)$/ {print} {n++} END {printf "  %d objects applied\n", n}'
}

# checks <label> <command...>: run a verify script, print every result line
# that is not PASS (with the indented detail lines under it) and the PASS
# tally. Returns the script's status, or 1 when not one check passed.
checks() {
    local label=$1 out rc=0 n
    shift
    out="$("$@" 2>&1)" || rc=$?
    printf '%s\n' "$out" | awk '/^(FAIL|SKIP|ERROR)/ {keep=1; print; next} /^[[:space:]]/ && keep {print; next} {keep=0}'
    # a script that aborted without a result line: show how it ended
    if [ "$rc" -ne 0 ] && ! printf '%s\n' "$out" | grep -qE '^(FAIL|SKIP|ERROR)'; then
        printf '%s\n' "$out" | tail -n 5
    fi
    n="$(printf '%s\n' "$out" | grep -c '^PASS' || true)"
    printf '  %s: %s checks PASS\n' "$label" "$n"
    if [ "$rc" -eq 0 ] && [ "$n" -eq 0 ]; then
        fail "$label: no check passed"
        rc=1
    fi
    return "$rc"
}

# ---- session: a private work directory, CAs, and tool wrappers ----------
# The work directory lives in memory-backed space ($XDG_RUNTIME_DIR, else
# /dev/shm) and is removed on exit. It holds public CAs and, after registry_login, the
# registry credential that cosign and oras read; never a printed token.
work="" big="" central="" grafana="" reg=""
cleanup_session() {
    [ -z "$work" ] || rm -rf -- "$work"
    [ -z "$big" ] || rm -rf -- "$big"
}
session() {
    local base=${XDG_RUNTIME_DIR:-}
    umask 077
    [ -n "$base" ] && [ -d "$base" ] && [ -w "$base" ] || base=/dev/shm
    if [ ! -d "$base" ] || [ ! -w "$base" ]; then
        base=${TMPDIR:-/tmp}
        warn "no memory-backed temp space; the registry credential is written under $base until exit"
    fi
    work="$(mktemp -d "$base/clavis-demo.XXXXXX")"
    chmod 700 "$work"
    trap cleanup_session EXIT
    [ "$EXPLAIN" = "1" ] && return 0
    oc get secret central-tls -n stackrox -o jsonpath='{.data.ca\.pem}' | base64 -d > "$work/central-ca.pem"
    oc get configmap default-ingress-cert -n openshift-config-managed \
        -o jsonpath='{.data.ca-bundle\.crt}' > "$work/ingress-ca.pem"
    central="$(oc get route central -n stackrox -o jsonpath='{.spec.host}'):443"
}

# The registry's public route, for cosign and oras on this machine (the
# in-cluster name does not resolve here).
registry_login() {
    reg="$(oc get route default-route -n openshift-image-registry -o jsonpath='{.spec.host}')"
    oc registry login --registry="$reg" --to="$work/config.json" >/dev/null
}

# roxctl with the scan gate's token in its environment only; never printed.
rox() {
    { set +x; } 2>/dev/null
    ROX_API_TOKEN="$(oc get secret stackrox-roxctl-token -n "$CLAVIS_NS" -o jsonpath='{.data.token}' | base64 -d)" \
        roxctl "$@" --endpoint "$central" --ca "$work/central-ca.pem"
}
cos() { SSL_CERT_FILE="$work/ingress-ca.pem" DOCKER_CONFIG="$work" cosign "$@"; }
orasr() { oras "$@" --ca-file "$work/ingress-ca.pem" --registry-config "$work/config.json"; }

# signed_digest <namespace>: IMAGE_DIGEST of the newest Succeeded PipelineRun
# that Chains has signed.
signed_digest() {
    oc get pipelinerun -n "$1" -o json | jq -r '
        [.items[] | select(.status.conditions[0].reason == "Succeeded")
                  | select(.metadata.annotations["chains.tekton.dev/signed"] == "true")]
        | sort_by(.metadata.creationTimestamp) | last
        | .status.results[]? | select(.name == "IMAGE_DIGEST") | .value'
}

# wait_signed <namespace> <pipelinerun>: wait up to three minutes for Chains
# to sign the run; it signs a few seconds after the run ends.
wait_signed() {
    local _
    for _ in $(seq 36); do
        [ "$(oc get pipelinerun "$2" -n "$1" -o jsonpath='{.metadata.annotations.chains\.tekton\.dev/signed}')" = true ] && return 0
        sleep 5
    done
    fail "Chains has not signed PipelineRun $2 after three minutes"
    return 1
}

# tempo <TraceQL metrics query> [start-epoch]: from start (default: the last
# 10 minutes) to now, through the Grafana oauth-proxy. The token reaches curl
# through a file descriptor, not argv.
tempo() {
    { set +x; } 2>/dev/null
    curl -sS --cacert "$work/ingress-ca.pem" -H @<(printf 'Authorization: Bearer %s\n' "$(oc whoami -t)") \
        -G "$grafana/api/datasources/proxy/uid/tempo/api/metrics/query" --data-urlencode "q=$1" \
        --data-urlencode "start=${2:-$(( $(date +%s) - 600 ))}" --data-urlencode "end=$(date +%s)" |
        jq -r '.series[] | "\(.labels[0].value.stringValue) \(.value)"'
}

# requests <lane> <n>: send n requests to a lane's /crypto-selftest route.
requests() {
    local url _
    url="https://$(oc get route "$1" -n "$APPS_NS" -o jsonpath='{.spec.host}')/crypto-selftest"
    for _ in $(seq "$2"); do curl -s --cacert "$work/ingress-ca.pem" -o /dev/null "$url"; done
}

# ---- pipeline runs ------------------------------------------------------
# Each demo run carries a unique label so later steps read that run and no
# other. tkn `pipeline start --showlog` exits 0 when a run fails, so the
# outcome is always read from the PipelineRun status.
RUN_LABEL_KEY="clavis.patterncatalyst.io/demo-run"
new_run_id() { printf 'demo-%s-%s' "$(date +%s)" "$RANDOM$RANDOM"; }
run_label() { printf '%s=%s' "$RUN_LABEL_KEY" "$1"; }
# The enforced policy the negative run must trip (clavis-gitops stackrox/policies).
GATE_POLICY="clavis: fixable Important or Critical CVE"

# java_build <run-id> <commit>: start the Java pipeline on a commit and stream its log.
java_build() {
    tkn pipeline start clavis-java-build -n "$CLAVIS_NS" --use-param-defaults \
        --labels "$(run_label "$1")" \
        --param git-revision="$2" \
        --param central-endpoint="$CENTRAL_IN_CLUSTER" \
        --workspace name=sbom,volumeClaimTemplateFile="$JAVA/tekton/sbom-pvc.yaml" \
        --workspace name=dockerconfig,secret=clavis-registry-auth \
        --showlog || true
}

# run_name <ns> <run-id>: print the PipelineRun name for that id.
run_name() {
    local names
    names="$(oc get pipelinerun -n "$1" -l "$(run_label "$2")" -o name)" || return 2
    case "$names" in
        "") fail "no PipelineRun labelled $(run_label "$2") in $1"; return 2 ;;
        *$'\n'*) fail "more than one PipelineRun labelled $(run_label "$2") in $1"; return 2 ;;
    esac
    printf '%s' "${names#pipelinerun.tekton.dev/}"
}

# run_outcome <ns> <pipelinerun>: wait for the run to finish, then return
# 0 when Succeeded=True, 1 when Succeeded=False, 2 when it cannot be read or
# is still running after 10 minutes.
run_outcome() {
    local status="" _
    for _ in $(seq 1 120); do
        status="$(oc get pipelinerun "$2" -n "$1" \
            -o jsonpath='{.status.conditions[?(@.type=="Succeeded")].status}')" || return 2
        case "$status" in
            True) return 0 ;;
            False) return 1 ;;
        esac
        sleep 5
    done
    fail "PipelineRun $2 has not finished (Succeeded=${status:-Unknown})"
    return 2
}

# expect_run_succeeded <ns> <run-id> <what>: exit unless the run succeeded.
expect_run_succeeded() {
    local pr rc=0
    pr="$(run_name "$1" "$2")" || exit 1
    run_outcome "$1" "$pr" || rc=$?
    [ "$rc" -eq 0 ] || { fail "$3 did not succeed (PipelineRun $pr)"; exit 1; }
    ok "$3 succeeded (PipelineRun $pr)"
}

# expect_gate_failure <ns> <run-id>: exit unless the run failed because the
# scan-gate task failed on the clavis policy and emit-image never ran. Any
# other failure (an image pull, a build error, a timeout) proves nothing.
expect_gate_failure() {
    local pr rc=0 tr gate skipped logs
    pr="$(run_name "$1" "$2")" || exit 1
    run_outcome "$1" "$pr" || rc=$?
    case "$rc" in
        0) fail "the vulnerable run succeeded (PipelineRun $pr). The gate did not stop it."; exit 1 ;;
        2) exit 1 ;;
    esac
    tr="$(oc get pipelinerun "$pr" -n "$1" \
        -o jsonpath='{.status.childReferences[?(@.pipelineTaskName=="scan-gate")].name}')" || exit 1
    [ -n "$tr" ] || { fail "PipelineRun $pr failed before scan-gate ran"; exit 1; }
    gate="$(oc get taskrun "$tr" -n "$1" \
        -o jsonpath='{.status.conditions[?(@.type=="Succeeded")].status}/{.status.podName}')" || exit 1
    [ "${gate%%/*}" = "False" ] || { fail "scan-gate TaskRun $tr did not fail (${gate%%/*})"; exit 1; }
    if ! logs="$(oc logs "${gate#*/}" -n "$1" --all-containers 2>&1)"; then
        fail "cannot read scan-gate logs for TaskRun $tr (pod pruned?); the verdict is unknown"
        exit 1
    fi
    # roxctl's own verdict line, and the policy this gate exists to enforce.
    if ! grep -Eq '^ERROR:[[:space:]]+failed policies found: [0-9]+ polic' <<<"$logs"; then
        fail "scan-gate TaskRun $tr failed without a policy verdict; read: oc logs ${gate#*/} -n $1 --all-containers"
        exit 1
    fi
    if ! grep -Fq "$GATE_POLICY" <<<"$logs"; then
        fail "scan-gate TaskRun $tr failed on a policy other than '$GATE_POLICY'"
        exit 1
    fi
    skipped="$(oc get pipelinerun "$pr" -n "$1" -o jsonpath='{.status.skippedTasks[*].name}')" || exit 1
    case " $skipped " in
        *" emit-image "*) ;;
        *) fail "emit-image was not skipped in PipelineRun $pr"; exit 1 ;;
    esac
    ok "scan-gate failed on '$GATE_POLICY' and emit-image was skipped (PipelineRun $pr)"
}

# Print the status header every script shows.
status_note() {
    note "Run end to end on OpenShift Local 4.22.14, on a cluster already bootstrapped."
}

# ---- promotion commits (demos 05 and 06) ---------------------------------
# Promotions are commits in the local clavis-gitops clone. They belong on a
# branch you can throw away, never on main.
APP_FILE="argocd/applications/clavis-java.yaml"

# gitops_ready: exit unless the clone is on a throwaway branch with a clean argocd/.
gitops_ready() {
    local branch
    [ "$EXPLAIN" = "1" ] && return 0
    branch="$(git -C "$GITOPS" symbolic-ref --short -q HEAD)" || branch=""
    case "$branch" in
        main|master|"") fail "$GITOPS is on '${branch:-a detached HEAD}'; check out a throwaway branch first (git -C $GITOPS switch -c demo/run)"; exit 1 ;;
    esac
    if [ -n "$(git -C "$GITOPS" status --porcelain -- argocd/)" ]; then
        fail "$GITOPS/argocd has uncommitted changes; commit or stash them first"
        exit 1
    fi
}

# valid_digest <value>: return 1 unless the value is sha256:<64 hex>.
valid_digest() {
    [[ "$1" =~ ^sha256:[0-9a-f]{64}$ ]] || { fail "not an image digest: '$1'"; return 1; }
}

# promote_to <image-ref> <message>: point the Application at the image and commit.
promote_to() {
    local ref
    ref="$(printf '%s' "$1" | sed 's/[&|\\]/\\&/g')"   # literal in the sed replacement
    sed -i "s|- clavis-java=.*|- clavis-java=$ref|" "$GITOPS/$APP_FILE"
    if git -C "$GITOPS" diff --quiet -- "$APP_FILE"; then
        fail "$APP_FILE already names that image; nothing to promote"
        return 1
    fi
    git -C "$GITOPS" commit -qm "$2" -- "$APP_FILE"
}

# sync_failure <image-ref>: the admission message when Argo CD's latest sync
# of exactly that image failed on the Deployment; empty otherwise.
sync_failure() {
    oc get application clavis-java -n clavis-delivery -o json | jq -r --arg img "$1" '
        .status.operationState // {}
        | select(any(.syncResult.source.kustomize.images[]?; . == "clavis-java=" + $img))
        | .syncResult.resources[]? | select(.kind == "Deployment" and .status == "SyncFailed") | .message'
}
