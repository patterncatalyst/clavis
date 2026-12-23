#!/usr/bin/env bash
# ============================================================
# clavis demo: shared helpers, sourced by the step scripts.
#
# Status: nothing here has been run end to end. The cluster
# steps need OpenShift Local.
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
BOLD=$'\033[1m'
RESET=$'\033[0m'

# EXPLAIN=1 prints the narration and the commands without running them.
EXPLAIN="${CLAVIS_EXPLAIN:-0}"

# Namespace and registry names used across the steps.
CLAVIS_NS="${CLAVIS_NS:-clavis}"
CLAVIS_NS_HIGH="${CLAVIS_NS_HIGH:-clavis-highside}"
CLAVIS_REGISTRY="${CLAVIS_REGISTRY:-image-registry.openshift-image-registry.svc:5000}"
CLAVIS_ORG="${CLAVIS_ORG:-https://github.com/patterncatalyst}"
# StackRox Central as pipeline runs reach it (clavis-gitops admission requires
# this value for every clavis-* run), and as roxctl on this machine reaches it.
CLAVIS_CENTRAL_IN_CLUSTER="${CLAVIS_CENTRAL_IN_CLUSTER:-central.stackrox.svc:443}"
CLAVIS_CENTRAL="${CLAVIS_CENTRAL:-central-stackrox.apps-crc.testing:443}"
# Directory holding local clones of clavis-java, clavis-python and clavis-gitops.
CLAVIS_HOME="${CLAVIS_HOME:-$HOME/Dev}"

banner() {
    printf '\n%b\n' "${GREEN}================================================================${RESET}"
    printf '%b\n' "${GREEN}${BOLD}  $*${RESET}"
    printf '%b\n' "${GREEN}================================================================${RESET}"
}

info() { printf '%b\n' "  ${CYAN}$*${RESET}"; }
warn() { printf '%b\n' "  ${YELLOW}WARN: $*${RESET}"; }
ok()   { printf '%b\n' "  ${GREEN}OK: $*${RESET}"; }
fail() { printf '%b\n' "  ${RED}${BOLD}FAIL: $*${RESET}" >&2; }
note() { printf '%b\n' "  ${BLUE}$*${RESET}"; }

step() {
    printf '\n%b\n' "${YELLOW}${BOLD}Step $1: $2${RESET}"
}

# Wait for Enter. Skipped in explain mode or when stdin is not a terminal.
pause() {
    if [ "$EXPLAIN" = "1" ] || [ ! -t 0 ]; then
        return 0
    fi
    read -rp "$(printf '%b' "  ${YELLOW}> ${*:-Press Enter to continue}${RESET} ")" _ || true
}

# Final success line. In explain mode nothing ran, so the line says so and
# cannot be pasted as evidence of a real run.
ok_final() {
    if [ "$EXPLAIN" = "1" ]; then
        printf '%b\n' "  ${YELLOW}[EXPLAIN] $* (narration only, nothing was run)${RESET}"
    else
        ok "$*"
    fi
}

# Label what a step proves.
PROVES() {
    printf '%b\n' "  ${BOLD}Proves:${RESET} $*"
}

crc_provable() {
    printf '%b\n' "  ${GREEN}[CRC-provable]${RESET} $*"
}

needs_fips_cluster() {
    printf '%b\n' "  ${RED}[needs a FIPS cluster]${RESET} $*"
}

# Print a command, then run it unless in explain mode.
run() {
    printf '%s  $ %s%s\n' "$BOLD" "$*" "$RESET"
    if [ "$EXPLAIN" = "1" ]; then
        return 0
    fi
    "$@"
}

# apply_with_tool_images <kustomize-dir> [oc apply flags...]: apply a directory
# that names the cluster-built tool images (syft, oras, pypiserver). Git names
# them without a digest; clavis-gitops tools/with-tool-images.sh adds the
# digests tools/build-tools.sh recorded, and admission refuses any other.
apply_with_tool_images() {
    _dir=$1
    shift
    printf '%s  $ %s%s\n' "$BOLD" "clavis-gitops/tools/with-tool-images.sh $_dir | oc apply ${*:+$* }-f -" "$RESET"
    if [ "$EXPLAIN" = "1" ]; then
        return 0
    fi
    "$CLAVIS_HOME/clavis-gitops/tools/with-tool-images.sh" "$_dir" | oc apply "$@" -f -
}

# Each demo run of `tkn pipeline start` carries a unique label so later steps
# read that run and no other: pass --labels "$(run_label "$id")" and look the
# run up with run_name. tkn 0.31 `pipeline start --showlog` exits 0 when a run
# fails, so the outcome is always read from the PipelineRun status.
RUN_LABEL_KEY="clavis.patterncatalyst.io/demo-run"
new_run_id() { printf 'demo-%s-%s-%s' "$$" "$(date +%s)" "$RANDOM$RANDOM"; }
# The enforced policy the negative run must trip (clavis-gitops stackrox/policies).
GATE_POLICY="${CLAVIS_GATE_POLICY:-clavis: fixable Important or Critical CVE}"
run_label() { printf '%s=%s' "$RUN_LABEL_KEY" "$1"; }

# run_name <ns> <run-id>: print the PipelineRun name for that id.
run_name() {
    if [ "$EXPLAIN" = "1" ]; then
        printf '<pipelinerun>'
        return 0
    fi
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
# is still running after 5 minutes. Callers treat 2 as an error every time.
run_outcome() {
    local status="" _
    for _ in $(seq 1 60); do
        status="$(oc get pipelinerun "$2" -n "$1" \
            -o jsonpath='{.status.conditions[?(@.type=="Succeeded")].status}')" || return 2
        case "$status" in
            True) info "PipelineRun $2: Succeeded=True"; return 0 ;;
            False) info "PipelineRun $2: Succeeded=False"; return 1 ;;
        esac
        sleep 5
    done
    fail "PipelineRun $2 has not finished (Succeeded=${status:-Unknown})"
    return 2
}

# expect_run_succeeded <ns> <run-id> <what>: exit unless the run succeeded.
expect_run_succeeded() {
    if [ "$EXPLAIN" = "1" ]; then
        return 0
    fi
    local pr rc=0
    pr="$(run_name "$1" "$2")" || exit 1
    run_outcome "$1" "$pr" || rc=$?
    [ "$rc" -eq 0 ] || { fail "$3 did not succeed (PipelineRun $pr)"; exit 1; }
}

# expect_gate_failure <ns> <run-id>: exit unless the run failed because the
# scan-gate task failed and emit-image never ran. Any other failure (an image
# pull, a build error, a timeout) is not evidence that the gate works.
expect_gate_failure() {
    if [ "$EXPLAIN" = "1" ]; then
        return 0
    fi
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
    # A gate decision is roxctl reporting violated enforced policies. An image
    # pull failure, a timeout, a roxctl version mismatch or an unreachable
    # Central also fail the task, but none of them prints this line.
    gate="$(oc get taskrun "$tr" -n "$1" \
        -o jsonpath='{.status.conditions[?(@.type=="Succeeded")].status}/{.status.podName}')" || exit 1
    [ "${gate%%/*}" = "False" ] || { fail "scan-gate TaskRun $tr did not fail (${gate%%/*})"; exit 1; }
    if ! logs="$(oc logs "${gate#*/}" -n "$1" --all-containers 2>&1)"; then
        fail "cannot read scan-gate logs for TaskRun $tr (pod pruned?); the verdict is unknown"
        exit 1
    fi
    # Match roxctl's own error line, not the echoed command line (which carries
    # the image reference), and the policy this gate exists to enforce.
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
    ok "scan-gate failed and emit-image was skipped (PipelineRun $pr)"
}

# Print a command that is shown for the reader but never executed
# (for example, an expected failure that would abort under set -e).
show() {
    printf '%s  $ %s%s\n' "$BOLD" "$*" "$RESET"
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

# Stop early with a clear message when no CRC cluster is reachable.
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
        if ! command -v crc >/dev/null 2>&1; then
            fail "No cluster reachable and crc is not installed. This step needs OpenShift Local."
        else
            fail "No cluster reachable. This step needs OpenShift Local; run demo-01-bootstrap.sh first."
        fi
        info "Read the walkthrough without a cluster: $0 --explain"
        exit 1
    fi
    ok "Cluster reachable as $(oc whoami)"
}

# Print the honest-status header every script shows.
status_note() {
    warn "Run piecewise on OpenShift Local 4.22.14; not yet end to end as one walkthrough."
}
