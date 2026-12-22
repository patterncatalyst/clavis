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
