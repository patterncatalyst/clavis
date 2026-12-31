#!/usr/bin/env bash
# ── clavis walkthrough driver ─────────────────────────────────────────────────
# Runs the six demo-control scripts in order with section banners and
# Enter-to-continue waits.
#
# Run end to end on OpenShift Local 4.22.14, on a cluster already
# bootstrapped (step 1 also brings one up). Use --explain to read the whole
# walkthrough without a cluster.
#
# Usage:
#   ./run-all.sh              # run all steps in order
#   ./run-all.sh --from 3     # resume from step 3
#   ./run-all.sh --only 4     # run just step 4
#   ./run-all.sh --list       # list steps and exit
#   ./run-all.sh --explain    # print narration and commands, run nothing
# ──────────────────────────────────────────────────────────────────────────────
set -uo pipefail

DEMO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
. "$DEMO_DIR/lib.sh"

FROM=1
ONLY=""
LIST=0
EXPLAIN_FLAG=""

while [ $# -gt 0 ]; do
    case "$1" in
        --from)
            [ $# -ge 2 ] || { echo "--from needs a value" >&2; exit 1; }
            FROM="$2"; shift 2 ;;
        --only)
            [ $# -ge 2 ] || { echo "--only needs a value" >&2; exit 1; }
            ONLY="$2"; shift 2 ;;
        --list)    LIST=1; shift ;;
        --explain) EXPLAIN_FLAG="--explain"; export EXPLAIN=1 CLAVIS_EXPLAIN=1; shift ;;
        -h|--help) grep -E '^#( |$)' "$0" | grep -v '─' | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "unknown arg: $1" >&2; exit 1 ;;
    esac
done

# Accept only an integer from 1 to 6.
valid_step() {
    case "$1" in ''|*[!0-9]*) return 1 ;; esac
    [ "$1" -ge 1 ] && [ "$1" -le 6 ]
}
valid_step "$FROM" || { echo "--from needs an integer from 1 to 6 (got '$FROM')" >&2; exit 1; }
if [ -n "$ONLY" ]; then
    valid_step "$ONLY" || { echo "--only needs an integer from 1 to 6 (got '$ONLY')" >&2; exit 1; }
fi

# Registry: "num|script|title|proof"
DEMOS=(
  "1|demo-01-bootstrap.sh|Bring up and check the platform|CRC-provable"
  "2|demo-02-build-sign-java.sh|Build, scan, sign the Java image|CRC-provable"
  "3|demo-03-airgap-python.sh|Air-gapped Python build|CRC-provable (gap simulated)"
  "4|demo-04-scan-gate.sh|Scan gate and admission|CRC-provable"
  "5|demo-05-deliver-canary.sh|Argo CD delivery, canary, rollback|CRC-provable"
  "6|demo-06-observe-close.sh|Observe, close the loop, FIPS checks|CRC-provable + needs FIPS cluster"
)

if [ "$LIST" = "1" ]; then
    printf '%sSteps:%s\n' "$BOLD" "$RESET"
    for d in "${DEMOS[@]}"; do
        IFS='|' read -r n _ title proof <<< "$d"
        printf "  %-3s %-45s %s\n" "$n" "$title" "$proof"
    done
    exit 0
fi

banner "clavis walkthrough"
status_note
if [ -n "$EXPLAIN_FLAG" ]; then
    info "Explain mode: nothing is executed."
fi

for d in "${DEMOS[@]}"; do
    IFS='|' read -r n script title _ <<< "$d"
    if [ -n "$ONLY" ] && [ "$n" != "$ONLY" ]; then continue; fi
    if [ -z "$ONLY" ] && [ "$n" -lt "$FROM" ]; then continue; fi

    banner "STEP $n: $title"
    t0=$(date +%s)
    if [ -n "$EXPLAIN_FLAG" ]; then
        "$DEMO_DIR/$script" "$EXPLAIN_FLAG"
    else
        "$DEMO_DIR/$script"
    fi
    rc=$?
    t=$(( $(date +%s) - t0 ))
    [ -n "$EXPLAIN_FLAG" ] || note "Step $n took $((t / 60))m$((t % 60))s (time at its prompts included)"
    if [ "$rc" -ne 0 ]; then
        fail "Step $n exited with status $rc. Fix it, then resume with: ./run-all.sh --from $n"
        exit "$rc"
    fi
    pause "Step $n done. Press Enter for the next step"
done

if [ -n "$EXPLAIN_FLAG" ]; then
    banner "[EXPLAIN] Walkthrough narrated (nothing was run)"
else
    banner "Walkthrough finished"
fi
