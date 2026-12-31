#!/usr/bin/env bash
# Check the workstation and cluster for the clavis walkthrough demo.
# Prints one line per tool (OK with its version, or MISSING), then the
# OpenShift Local settings and cluster state. Exits 1 when anything required
# is missing. Reads nothing secret and changes nothing.
# No -e: every check runs and the exit status reports whether any failed.
set -uo pipefail

missing=0
row() { printf '%-21s %-8s %s\n' "$1" "$2" "$3"; }
need() {  # <tool> <command that prints its version>
    local tool=$1; shift
    if ! command -v "$tool" >/dev/null 2>&1; then
        row "$tool" MISSING ""
        missing=1
        return
    fi
    row "$tool" OK "$("$@" 2>/dev/null | head -1)"
}

echo "== tools"
need crc     crc version
need oc      oc version --client
need tkn     tkn version
need cosign  sh -c 'cosign version 2>&1 | grep GitVersion'
need oras    oras version
need roxctl  roxctl version
need kubectl-argo-rollouts kubectl-argo-rollouts version --short
need skopeo  skopeo --version
need buildah buildah --version
need podman  podman --version
need uv      uv --version
need jq      jq --version
need git     git --version
need openssl openssl version
need curl    curl --version
need python3 python3 --version

echo "== host"
row cpus "" "$(getconf _NPROCESSORS_ONLN 2>/dev/null || sysctl -n hw.ncpu)"

if command -v crc >/dev/null 2>&1; then
    echo "== OpenShift Local settings"
    for key in cpus memory disk-size; do
        row "$key" "" "$(crc config get "$key" 2>/dev/null | awk -F': ' '{print $NF}')"
    done
    row bundle "" "$(crc config get bundle 2>/dev/null | awk -F/ '{print $NF}')"
fi

echo "== cluster"
if oc whoami >/dev/null 2>&1; then
    row user OK "$(oc whoami)"
    row version OK "$(oc get clusterversion version -o jsonpath='{.status.desired.version}' 2>/dev/null)"
else
    row cluster MISSING "not logged in: crc start, then eval \"\$(crc oc-env)\""
    missing=1
fi

exit "$missing"
