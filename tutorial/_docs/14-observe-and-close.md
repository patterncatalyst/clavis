---
title: "Observe and close the loop"
description: "Bring up an in-cluster OpenTelemetry collector and Grafana, then take a Critical CVE from the failed scan gate through a rebuilt, promoted and re-scanned digest, and time the loop."
duration: 45 minutes
order: 14
part: "Delivery on the cluster"
label: "Module"
kind: module
permalink: /docs/observe-and-close/
---

## Why this matters

The earlier modules each proved one control on its own. Remediation is all of them in order: a scanner finds a vulnerability, someone changes a dependency, the pipeline rebuilds and gates the image, Chains signs it, delivery promotes it, and the image that is running gets scanned again. The finding is closed only when that last scan comes back clean, and the time from finding to clean scan is the number a remediation program reports.

This module runs that loop once on your cluster. A prepared commit adds `commons-text` 1.9 to `clavis-java`, a version with CVE-2022-42889 (Critical, fixed in 1.10.0). The scan gate stops it. A second commit moves to 1.15.0, and you take that build through the canary from [Deliver with Argo CD and Rollouts]({{ '/docs/deliver-with-argo/' | relative_url }}). While the canary runs, you check in Tempo that the new pod takes traffic, before you promote it.

{% include excalidraw.html file="close-the-loop" alt="Two lanes. Top: commons-text 1.9, with CVE-2022-42889 (Critical, fixed in 1.10.0), is built with Shipwright and an SBOM; the scan gate fails on the fixable Critical CVE with exit 1, so no digest is emitted and nothing is signed or delivered. Bottom: commons-text 1.15.0 builds and passes the gate, the digest is emitted, Chains signs it, a promotion commit syncs a canary at 50% where Tempo shows traffic per pod, then promote to 100%; the pod imageID is re-scanned and comes back clean, which closes the loop and stops the clock. A note says the same path applies when a fresh vulnerability bundle finds a CVE in a running image." caption="Figure 14.1: The finding closes when the digest that is running scans clean" %}

## Learning objectives

- Bring up the OpenTelemetry collector and Grafana, and read traces through the OAuth proxy.
- Watch the scan gate stop a build with a fixable Critical CVE, and confirm nothing was signed or delivered.
- Rebuild with the fixed dependency and promote it through a paused canary.
- Use Tempo to see which pods served requests during the canary.
- Re-scan the digest that is running, and time the loop from gate failure to clean scan.

## Before you start

Finish [Deliver with Argo CD and Rollouts]({{ '/docs/deliver-with-argo/' | relative_url }}); both lanes run under Argo CD. Run from the GitOps repo, as a member of `clavis-release-admins`, in one shell for the whole module:

{% raw %}
```bash
cd "$CLAVIS_HOME/clavis-gitops"
eval "$(crc oc-env)"
oc get csv -n openshift-operators -o name | grep opentelemetry
work=$(mktemp -d "${XDG_RUNTIME_DIR:-${TMPDIR:-/tmp}}/clavis.XXXXXX")
trap 'rm -rf -- "$work"' EXIT
signed_digest() {  # <namespace>: IMAGE_DIGEST of the newest Succeeded PipelineRun
  oc get pipelinerun -n "$1" --sort-by=.metadata.creationTimestamp \
    -o jsonpath='{range .items[?(@.status.conditions[0].reason=="Succeeded")]}{.status.results[?(@.name=="IMAGE_DIGEST")].value}{"\n"}{end}' | tail -1
}
oc get secret central-tls -n stackrox -o jsonpath='{.data.ca\.pem}' | base64 -d > "$work/central-ca.pem"
central=$(oc get route central -n stackrox -o jsonpath='{.spec.host}'):443
rox() {
  ROX_API_TOKEN="$(oc get secret stackrox-roxctl-token -n clavis -o jsonpath='{.data.token}' | base64 -d)" \
    roxctl "$@" --endpoint "$central" --ca "$work/central-ca.pem"
}
```
{% endraw %}

The `grep` prints `clusterserviceversion.operators.coreos.com/opentelemetry-operator.v0.158.0-202612181007`. If it prints nothing, your cluster was bootstrapped before the Red Hat build of OpenTelemetry joined the operator list: run `bootstrap/install-operators.sh` again, which installs only what is missing. `signed_digest` is the helper from module 13, and `rox` is the `roxctl` session from [Gate on the scan]({{ '/docs/scan-gate/' | relative_url }}).

## Step 1: Bring up observability

Both lanes have exported traces, metrics and logs over OTLP since they first ran; their `deploy/` manifests send it to `otel-collector.clavis-observability.svc:4318`, where nothing listened until now. Apply the TektonConfig first, so the Pipelines operator does not give its `pipeline` ServiceAccount `edit` in the new namespace, then the directory:

```bash
oc apply --server-side --force-conflicts -f infrastructure/tektonconfig.yaml
oc apply -k observability/
observability/grafana-proxy-session.sh
oc wait deployment/lgtm deployment/grafana-proxy -n clavis-observability --for=condition=Available --timeout=300s
```

Expected output (abridged):

```text
tektonconfig.operator.tekton.dev/config serverside-applied
namespace/clavis-observability created
serviceaccount/grafana-proxy created
serviceaccount/lgtm created
...
validatingadmissionpolicy.admissionregistration.k8s.io/clavis-otel-resources created
opentelemetrycollector.opentelemetry.io/otel created
route.route.openshift.io/grafana created
secret/grafana-proxy-session serverside-applied
deployment.apps/lgtm condition met
deployment.apps/grafana-proxy condition met
```

`oc apply -k` creates 21 objects. The OpenTelemetry operator turns the `OpenTelemetryCollector` named `otel` into a Deployment and the Service `otel-collector`. The collector forwards everything to `grafana/otel-lgtm`, a single pod with Grafana, Tempo, Loki and Prometheus, which keeps its data in an `emptyDir` and loses it on restart. Grafana has no Route of its own: the Route `grafana` points at the OpenShift oauth-proxy, which lets in only users who may `get` Services in `clavis-observability`. The session script generates the proxy's cookie secret on the cluster, so the value never appears on a command line or on disk.

`otel-lgtm` runs as UID 0 under `anyuid` because it owns its data directories as root. The rest of its setup limits what that buys: the namespace's admission policy and NetworkPolicies confine the pod, and Grafana's settings confine its users. The verify script checks both:

```bash
observability/verify-observability.sh
```

Expected output (abridged):

```text
PASS  operator at opentelemetry-operator.v0.158.0-202612181007, Manual approval (Succeeded)
PASS  collector ready                                            (1/1)
...
PASS  from outside clavis-apps: collector, backend, proxy ports  (blocked)
PASS  pipeline ServiceAccount creates a collector in clavis      (denied)
PASS  /api/health: no credentials, no access, your token         (403 403 200)
PASS  Viewer writes: folder, Loki push, Prom write, Prom admin   (403 403 403 403)
PASS  default admin/admin through the login API                  (refused)
PASS  Tempo: traces from clavis-java                             (found)
PASS  Tempo: traces from clavis-python                           (found)
...
```

All 22 lines start with `PASS`. The last five need telemetry from the lanes; if they fail on a fresh install, send a few requests (step 2) and run the script again. Two of the checks guard against defaults that are unsafe here. The operator creates its own NetworkPolicy that admits OTLP from every namespace, so `collector.yaml` turns it off. `otel-lgtm` makes every anonymous visitor a Grafana Admin and creates `admin/admin`, so `lgtm.yaml` turns both off and leaves every visitor a Viewer, who can query but not change anything.

## Step 2: Open Grafana and query Tempo

Print the URL and open it in a browser:

{% raw %}
```bash
grafana=https://$(oc get route grafana -n clavis-observability -o jsonpath='{.spec.host}')
echo "$grafana"
```
{% endraw %}

Sign in as `kubeadmin` and approve the two scopes the proxy asks for: `user:info` and `user:check-access`, which lets it ask the API server whether you may read Services in the namespace. In Grafana, **Explore** with the **Tempo** data source lists traces from both lanes. A browser session lasts 15 minutes, because the proxy does not re-check your access during a session; after that, signing in again is a redirect with no prompt.

The same queries work from the terminal with your OpenShift token, which the proxy checks the same way. The `tempo` function runs a TraceQL metrics query over the last 10 minutes and passes the token through a file descriptor, so it never appears in the process list:

{% raw %}
```bash
oc get configmap default-ingress-cert -n openshift-config-managed \
  -o jsonpath='{.data.ca-bundle\.crt}' > "$work/ingress-ca.crt"
tempo() {
  curl -sS --cacert "$work/ingress-ca.crt" -H @<(printf 'Authorization: Bearer %s\n' "$(oc whoami -t)") \
    -G "$grafana/api/datasources/proxy/uid/tempo/api/metrics/query" --data-urlencode "q=$1" \
    --data-urlencode "start=$(( $(date +%s) - 600 ))" --data-urlencode "end=$(date +%s)"
}
for lane in clavis-java clavis-python; do
  url=https://$(oc get route "$lane" -n clavis-apps -o jsonpath='{.spec.host}')/crypto-selftest
  for i in 1 2 3 4 5; do curl -s --cacert "$work/ingress-ca.crt" -o /dev/null "$url"; done
done
sleep 20
tempo '{name="GET /crypto-selftest"} | count_over_time() by (resource.service.name)' |
  jq -r '.series[] | "\(.labels[0].value.stringValue) \(.value)"'
```
{% endraw %}

Expected output (counts include earlier requests and differ):

```text
clavis-java 6
clavis-python 6
```

Each request to `/crypto-selftest` is one trace, with a root span named after the route. The query counts root spans per `service.name`, which each lane's OpenTelemetry SDK sets. The `sleep` gives the collector's batch and Tempo's ingest a moment to catch up.

## Step 3: Build a commit with a Critical CVE

The `clavis-java` repository has a branch, `reference/cve-loop`, with two commits for this exercise. It is never merged:

```bash
git -C ../clavis-java fetch -q origin reference/cve-loop
git -C ../clavis-java log --oneline main..origin/reference/cve-loop
bad=$(git -C ../clavis-java rev-parse origin/reference/cve-loop~1)
fixed=$(git -C ../clavis-java rev-parse origin/reference/cve-loop)
git -C ../clavis-java diff "$bad~1" "$bad" -- pom.xml | grep -E '^\+ .*(artifactId|version)'
```

Expected output:

```text
9d4e59f fix(cve-loop): bump commons-text to 1.15.0
018bd89 chore(cve-loop): add commons-text 1.9 (CVE-2022-42889)
+      <artifactId>commons-text</artifactId>
+      <version>1.9</version>
```

The first commit adds `commons-text` 1.9, the version behind CVE-2022-42889, where string interpolation could run code from untrusted input. The second moves it to 1.15.0. Build the first one, as in [Run the Java pipeline]({{ '/docs/run-the-java-pipeline/' | relative_url }}). The pipeline clones `clavis-java` from GitHub at the revision you pass, so nothing needs checking out:

```bash
(cd ../clavis-java && tkn pipeline start clavis-java-build -n clavis --use-param-defaults \
  --param git-revision="$bad" \
  --param central-endpoint=central.stackrox.svc:443 \
  --workspace name=sbom,volumeClaimTemplateFile=tekton/sbom-pvc.yaml \
  --workspace name=dockerconfig,secret=clavis-registry-auth \
  --showlog > "$work/bad.log" 2>&1)
bad_run=$(sed -n 's/^PipelineRun started: //p' "$work/bad.log")
echo "$bad_run"
grep -oE "Fixable CVE-[0-9-]+ \(CVSS [0-9.]+\) \(severity [A-Za-z]+\) found in component '[^']+' \(version [^)]+\), resolved by version [0-9.]+" "$work/bad.log" | sort -u
grep -E 'ERROR:\s+Policy' "$work/bad.log" | cut -c1-120
```

Expected output, after about two minutes (run names differ):

```text
clavis-java-build-run-7tk4h
Fixable CVE-2022-42889 (CVSS 9.8) (severity Critical) found in component 'org.apache.commons:commons-text' (version 1.9), resolved by version 1.10.0
[scan-gate : image-check] ERROR:	Policy "Fixable Severity at least Important" - Possible remediation: "Use your packa
[scan-gate : image-check] ERROR:	Policy "clavis: fixable Important or Critical CVE" - Possible remediation: "Rebuild
```

Shipwright built the image and pushed it to the internal registry, and Syft wrote its SBOM. Then `roxctl image check` found the Critical CVE in the Java dependency and failed the `scan-gate` task, on the same two policies as the old UBI image in module 8. The finding names the version that fixes it.

## Step 4: Confirm nothing shipped

{% raw %}
```bash
oc get pipelinerun "$bad_run" -n clavis \
  -o jsonpath='{.status.conditions[0].reason} digest="{.status.results[?(@.name=="IMAGE_DIGEST")].value}"{"\n"}'
tkn pipelinerun describe "$bad_run" -n clavis | sed -n '/Taskruns/,$p'
```
{% endraw %}

Expected output:

```text
Failed digest=""
Taskruns

 NAME                                          TASK NAME         STARTED          DURATION   STATUS
 clavis-java-build-run-7tk4h-scan-gate         scan-gate         23 seconds ago   9s         Failed(StepFailed)
 clavis-java-build-run-7tk4h-syft-sbom         syft-sbom         34 seconds ago   11s        Succeeded
 clavis-java-build-run-7tk4h-await-buildrun    await-buildrun    2 minutes ago    1m37s      Succeeded
 clavis-java-build-run-7tk4h-create-buildrun   create-buildrun   2 minutes ago    6s         Succeeded

Skipped Tasks

 NAME
 emit-image
```

The image exists in the registry, but the run has no `IMAGE_DIGEST` result because `emit-image` never ran. Chains signs only the image a run reports, so this one has no signature, `signed_digest` still returns the digest that is running, and the admission policy from module 10 would refuse the image if anyone tried to deploy it by hand.

## Step 5: Build the fix

```bash
(cd ../clavis-java && tkn pipeline start clavis-java-build -n clavis --use-param-defaults \
  --param git-revision="$fixed" \
  --param central-endpoint=central.stackrox.svc:443 \
  --workspace name=sbom,volumeClaimTemplateFile=tekton/sbom-pvc.yaml \
  --workspace name=dockerconfig,secret=clavis-registry-auth \
  --showlog > "$work/fixed.log" 2>&1)
fixed_run=$(sed -n 's/^PipelineRun started: //p' "$work/fixed.log")
echo "$fixed_run"
grep -E 'TOTAL:|emitted' "$work/fixed.log"
```

Expected output, after about four minutes (names and digests differ):

```text
clavis-java-build-run-ml2gl
[scan-gate : image-check] (TOTAL: 1, LOW: 1, MEDIUM: 0, HIGH: 0, CRITICAL: 0)
[emit-image : emit] emitted image-registry.openshift-image-registry.svc:5000/clavis/clavis-java@sha256:2e8676eff820bb5318e9829028137a7333d13cac236a5d1e22a3ed4f866f96bd
```

The gate reports only the low-severity "Red Hat Package Manager in Image" policy, which does not break the build. `emit-image` reported the digest, and Chains signs it a few seconds after the run ends.

## Step 6: Promote it through the canary

{% raw %}
```bash
sleep 15
digest=$(signed_digest clavis)
[ -n "$digest" ] || echo "no signed digest: check the run from step 5"
[ -n "$digest" ] && sed -i "s|clavis/clavis-java@sha256:[0-9a-f]\{64\}|clavis/clavis-java@$digest|" argocd/applications/clavis-java.yaml
git commit -qam "promote clavis-java ${digest:7:12} (commons-text fix)"
oc apply -k argocd/
sleep 60
oc argo rollouts get rollout clavis-java -n clavis-apps | sed -n '1,12p'
```
{% endraw %}

Expected output (abridged; digests differ):

```text
application.argoproj.io/clavis-java configured
Name:            clavis-java
Namespace:       clavis-apps
Status:          ॥ Paused
Message:         CanaryPauseStep
Strategy:        Canary
  Step:          1/2
  SetWeight:     50
  ActualWeight:  50
Images:          image-registry.openshift-image-registry.svc:5000/clavis/clavis-java@sha256:2e8676eff820bb5318e9829028137a7333d13cac236a5d1e22a3ed4f866f96bd (canary)
                 image-registry.openshift-image-registry.svc:5000/clavis/clavis-java@sha256:68e54047b2d7e3f440b127309bb661f1ef076b5cc897070057624af154bc4103 (stable)
Replicas:
```

The promotion is the same commit as in module 13: the new digest in the Application, applied to the clavis Argo CD. The Rollout stopped at the pause with one pod on each digest. Send traffic, then ask Tempo which pods served it. The OpenTelemetry SDK sets the resource attribute `host.name` to the pod name:

```bash
url=https://$(oc get route clavis-java -n clavis-apps -o jsonpath='{.spec.host}')/crypto-selftest
for i in $(seq 20); do curl -s --cacert "$work/ingress-ca.crt" -o /dev/null "$url"; done
sleep 20
tempo '{resource.service.name="clavis-java" && name="GET /crypto-selftest"} | count_over_time() by (resource.host.name)' |
  jq -r '.series[] | "\(.labels[0].value.stringValue) \(.value)"'
oc get rollout clavis-java -n clavis-apps -o jsonpath='canary hash {.status.currentPodHash}{"\n"}'
```

Expected output (names and counts differ):

```text
clavis-java-7db6bd6c94-xb4qb 8
clavis-java-846847b685-h598g 12
canary hash 846847b685
```

The canary pod, the one whose name carries the canary hash, served about half the requests, and every one produced a trace (the counts can include step 2's requests, inside the same 10-minute window), so it is up and answering on the new digest. Tempo counts them only if the request reached the pod and the span was exported, which makes this a check of the whole path. Errors would show up as spans with `status = error`; add `&& status = error` to the query to count them. In Grafana, the same query in Explore draws the split as a graph.

## Step 7: Promote and re-scan what is running

Promote, wait until the old pod is gone, and scan the one digest the pods now run:

{% raw %}
```bash
old=$(oc get rollout clavis-java -n clavis-apps -o jsonpath='{.status.stableRS}')
oc argo rollouts promote clavis-java -n clavis-apps
oc argo rollouts status clavis-java -n clavis-apps --timeout 180s
oc wait pod -n clavis-apps -l rollouts-pod-template-hash="$old" --for=delete --timeout=120s
running=$(oc get pods -n clavis-apps -l app.kubernetes.io/name=clavis-java --field-selector=status.phase=Running \
  -o jsonpath='{range .items[*]}{.status.containerStatuses[0].imageID}{"\n"}{end}' | sort -u)
echo "$running"
if [ -z "$running" ]; then
  echo "no clavis-java pod is running"
elif [ "$(printf '%s\n' "$running" | wc -l)" -ne 1 ]; then
  echo "more than one digest running: wait for the old pod to terminate"
else
  rox image scan --image "$running" --namespace clavis --output json > "$work/scan.json"
  echo "fixable Important or Critical: $(jq '[.result.vulnerabilities[] | select(.cveSeverity == "CRITICAL" or .cveSeverity == "IMPORTANT") | select(.componentFixedVersion != "")] | length' "$work/scan.json")"
  echo "CVE-2022-42889 findings: $(jq '[.result.vulnerabilities[] | select(.cveId == "CVE-2022-42889")] | length' "$work/scan.json")"
  rox image check --image "$running" --namespace clavis --send-notifications=false > "$work/check.txt" 2>&1 &&
    clean=$(date +%s) && echo "image check passed"
fi
```
{% endraw %}

Expected output (digests differ):

```text
rollout 'clavis-java' promoted
Progressing - old replicas are pending termination
Healthy
pod/clavis-java-7db6bd6c94-xb4qb condition met
image-registry.openshift-image-registry.svc:5000/clavis/clavis-java@sha256:2e8676eff820bb5318e9829028137a7333d13cac236a5d1e22a3ed4f866f96bd
fixable Important or Critical: 0
CVE-2022-42889 findings: 0
image check passed
```

`status` reports `Healthy` as soon as the new pods are ready, while the old pod may still be terminating and still in the pod list. Scanning then could pick up the old digest and report the wrong image as clean, so `oc wait` holds until the pods of the old stable ReplicaSet are deleted, and the script refuses to scan if more than one digest is running.

The scan reads the image ID from the pods, which is the digest the kubelet pulled. It matches the digest in git only if the sync went through, so git alone cannot close the finding. RHACS rescanned the image with the current vulnerability data and found no fixable Important or Critical vulnerabilities and no CVE-2022-42889, and `roxctl image check` passes.

## Step 8: Time the loop

{% raw %}
```bash
if [ -z "${clean:-}" ]; then
  echo "no clean time: run step 7 again until it prints 'image check passed'"
else
  failed=$(oc get pipelinerun "$bad_run" -n clavis -o jsonpath='{.status.completionTime}')
  started=$(oc get pipelinerun "$fixed_run" -n clavis -o jsonpath='{.metadata.creationTimestamp}')
  span() { s=$(( clean - $(date -d "$1" +%s) )); echo "$((s / 60))m$((s % 60))s"; }
  echo "gate failed           $failed"
  echo "fix build started     $started"
  echo "running digest clean  $(date -u -d @"$clean" +%FT%TZ)"
  echo "fix build to clean    $(span "$started")"
  echo "failure to clean      $(span "$failed")"
fi
```
{% endraw %}

Expected output (your times differ):

```text
gate failed           2026-12-31T16:18:36Z
fix build started     2026-12-31T16:18:50Z
running digest clean  2026-12-31T16:25:59Z
fix build to clean    7m9s
failure to clean      7m23s
```

From the fix build to the clean scan took seven minutes: four for the build, the rest for the canary, promotion and re-scan. The failure-to-clean figure adds however long you took between steps 4 and 5; this run started the fix build 14 seconds after the gate failed, because the fix was already written. In a real team that gap is where most of the time goes, from noticing the failure to a reviewed change that bumps the version. Renovate would shorten it by opening that change itself.

The same path applies when the finding comes later. RHACS re-evaluates running images against its vulnerability data on a schedule and whenever that data changes, which on this disconnected cluster means loading a newer offline bundle. A new CVE in an image that passed the gate last month then shows up in Central against the deployment. From there the fix is the same: change the dependency or rebuild on the patched base, gate, sign, promote, re-scan the running digest. The clock then starts at the RHACS finding instead of a failed build.

## Checkpoint

```bash
rm -rf -- "$work"
observability/verify-observability.sh | grep -c '^PASS'
oc argo rollouts list rollouts -n clavis-apps
```

Expected output:

```text
22
NAME           STRATEGY   STATUS        STEP  SET-WEIGHT  READY  DESIRED  UP-TO-DATE  AVAILABLE
clavis-java    Canary     Healthy       2/2   100         2/2    2        2           2
clavis-python  Canary     Healthy       2/2   100         2/2    2        2           2
```

All 22 observability checks pass, both Rollouts are healthy at 100%, and `clavis-java` runs the fixed, signed digest. The promotion commit is in your `clavis-gitops` clone; reverting it would roll back to the digest from module 13.

## For deeper coverage

- Red Hat, *Red Hat build of OpenTelemetry*, on the `OpenTelemetryCollector` resource, its receivers and exporters, and the operator's network policies.
- The Grafana Tempo documentation (grafana.com/docs/tempo), on TraceQL and TraceQL metrics queries.
- The OpenShift oauth-proxy repository (github.com/openshift/oauth-proxy), on `--openshift-sar`, `--openshift-delegate-urls` and ServiceAccounts as OAuth clients.
- Red Hat, *Red Hat Advanced Cluster Security for Kubernetes: Operating*, the chapters on vulnerability management and rescanning deployed images.
- The Apache Commons Text security page (commons.apache.org/proper/commons-text/security.html), on CVE-2022-42889.
