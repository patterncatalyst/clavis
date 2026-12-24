---
title: "Sign with Tekton Chains"
description: "Read how Tekton Chains is configured to sign with a cluster key and no transparency log, verify the signature and the SLSA provenance on the image the pipeline built, and see why a signature alone does not prove the image passed the gate."
duration: 30 minutes
order: 9
part: "Supply-chain integrity"
label: "Module"
kind: module
permalink: /docs/sign-with-chains/
---

## Why this matters

The signature is what later stages trust: admission refuses images without one, and auditors read the provenance attached to it. Two design choices decide what that signature means. Chains signs any image named by results ending in `IMAGE_URL` and `IMAGE_DIGEST`, so the pipeline produces those results only in its last task, after the scan gate. And because Chains signs from any run on the cluster, a verifier has to check the provenance as well as the signature. In this module you verify both on the image you built.

{% include excalidraw.html file="emit-after-gate-chains" alt="Task chain showing await-buildrun emitting BUILT_REPO and BUILT_SHA which Chains ignores, the scan gate, and the post-gate emit-image task emitting IMAGE_URL and IMAGE_DIGEST which Chains signs; a failed gate stops before emit-image" caption="Figure 9.1: Only the task after the gate emits results whose names Chains recognises" %}

## Learning objectives

- Read the Chains settings: an x509 signer, storage in the registry, and no transparency log.
- Confirm the private key sits where no pipeline can read it.
- Verify the image's signature and read its SLSA provenance with `cosign`.
- Run the check that tells a gated image from one that is only signed.

## Before you start

Finish [Run the Java pipeline]({{ '/docs/run-the-java-pipeline/' | relative_url }}), and the checkpoint of [The scan gate]({{ '/docs/scan-gate/' | relative_url }}) so its session directory is gone. You need `cosign`, `openssl` and `jq` from [Start here]({{ '/docs/start-here/' | relative_url }}).

## Step 1: Read the Chains settings

```bash
eval "$(crc oc-env)"
oc get tektonconfig config -o jsonpath='{.spec.chain}' |
  jq 'with_entries(select(.key | test("signer|storage|format|transparency")))'
```

Expected output:

```text
{
  "artifacts.oci.format": "simplesigning",
  "artifacts.oci.signer": "x509",
  "artifacts.oci.storage": "oci",
  "artifacts.pipelinerun.format": "in-toto",
  "artifacts.pipelinerun.signer": "x509",
  "artifacts.pipelinerun.storage": "oci",
  "artifacts.taskrun.format": "in-toto",
  "artifacts.taskrun.storage": "",
  "transparency.enabled": "false"
}
```

These come from `clavis-gitops/infrastructure/tektonconfig.yaml`, applied in module 3. Chains signs images and PipelineRun provenance with the `x509` signer, a key it reads from a Secret, and stores both in the registry next to the image. TaskRun attestations are off; the PipelineRun's provenance covers every task.

Keyless signing would swap an OIDC identity for a short-lived Fulcio certificate and record it in the Rekor transparency log. The air-gapped lane reaches neither, so both lanes use one key, and `transparency.enabled` is false so Chains never tries to upload to a log it cannot reach. The cost is key custody, and the loss of a third-party record of when each signature was made.

{% include excalidraw.html file="chains-sign-verify" alt="In openshift-pipelines, a Succeeded PipelineRun with IMAGE_URL and IMAGE_DIGEST results is signed by the Chains controller using x509.pem from Secret signing-secrets. Chains pushes a .sig signature and a .att SLSA provenance tag beside the image in the internal registry. Verifiers holding only the public key, cosign and verify-signing.sh, and RHACS admission through the clavis-chains integration, read the signature." caption="Figure 9.2: Chains signs with the private key; everything else verifies with the public half" %}

## Step 2: Find the key and who can read it

{% raw %}
```bash
oc get secret signing-secrets -n openshift-pipelines \
  -o go-template='{{range $k, $v := .data}}{{$k}}{{"\n"}}{{end}}'
for v in get list watch; do
  printf '%s ' "$v"
  oc auth can-i "$v" secrets -n openshift-pipelines --as=system:serviceaccount:clavis:pipeline
done
```
{% endraw %}

Expected output:

```text
cosign.pub
x509.pem
get no
list no
watch no
```

The first command prints key names only, never values. `x509.pem` is the ECDSA P-256 private key [Bootstrap the platform]({{ '/docs/bootstrap-the-platform/' | relative_url }}) generated, unencrypted because that is the form the Chains x509 signer reads; `cosign.pub` is its public half. The Secret sits in the Chains controller's namespace, and the `pipeline` ServiceAccount that runs every build can neither get, list nor watch Secrets there; step 5 checks the high-side identities too. Anyone who can read Secrets in `openshift-pipelines`, or read etcd, holds the key and can sign any image so that admission accepts it; in production, encrypt etcd or use a KMS-backed signer. To rotate, run `infrastructure/signing-key.sh --replace` and then `stackrox/bootstrap.sh` again, which points the `clavis-chains` integration at the new public key. From then on admission trusts only the new key, so images signed with the old one must be rebuilt before they are deployed again. With no transparency log, nothing records when an old signature was made, which is why rotation replaces trust in the old key outright.

## Step 3: Verify the signature

Open a registry session as in [SBOM with Syft]({{ '/docs/generate-the-sbom/' | relative_url }}). `cosign` reads the CA from `SSL_CERT_FILE` and the login from `DOCKER_CONFIG`; the `cos` function sets both for each `cosign` command only, so the rest of your shell keeps its own settings:

{% raw %}
```bash
reg=$(oc get route default-route -n openshift-image-registry -o jsonpath='{.spec.host}')
work=$(mktemp -d "${XDG_RUNTIME_DIR:-${TMPDIR:-/tmp}}/clavis.XXXXXX")
trap 'rm -rf -- "$work"' EXIT
oc get configmap default-ingress-cert -n openshift-config-managed \
  -o jsonpath='{.data.ca-bundle\.crt}' > "$work/ca.pem"
oc registry login --registry="$reg" --to="$work/config.json"
cos() { SSL_CERT_FILE="$work/ca.pem" DOCKER_CONFIG="$work" cosign "$@"; }
digest=$(oc get pipelinerun -n clavis --sort-by=.metadata.creationTimestamp \
  -o jsonpath='{range .items[?(@.status.conditions[0].reason=="Succeeded")]}{.status.results[?(@.name=="IMAGE_DIGEST")].value}{"\n"}{end}' | tail -1)
img="$reg/clavis/clavis-java@$digest"
cos verify --key k8s://openshift-pipelines/signing-secrets --insecure-ignore-tlog "$img" | jq '.[0].critical'
```
{% endraw %}

Expected output (digests differ):

```text
Saved credentials for default-route-openshift-image-registry.apps-crc.testing into /run/user/1000/clavis.Hn2Qe8wLzT/config.json
WARNING: Skipping tlog verification is an insecure practice that lacks transparency and auditability verification for the signature.

Verification for default-route-openshift-image-registry.apps-crc.testing/clavis/clavis-java@sha256:f4443d5aa5651c622a33de54c87d9ced331737716998a23f05bc60d3f0b6a630 --
The following checks were performed on each of these signatures:
  - The cosign claims were validated
  - The signatures were verified against the specified public key
{
  "identity": {
    "docker-reference": "image-registry.openshift-image-registry.svc:5000/clavis/clavis-java"
  },
  "image": {
    "docker-manifest-digest": "sha256:f4443d5aa5651c622a33de54c87d9ced331737716998a23f05bc60d3f0b6a630"
  },
  "type": "cosign container image signature"
}
```

`k8s://openshift-pipelines/signing-secrets` tells cosign to read `cosign.pub` from that Secret with your `oc` login. The signed claim names the digest, so the signature covers exactly those bytes. `--insecure-ignore-tlog` skips only the transparency-log lookup, which this design turned off; TLS and the signature are still checked. On macOS, Go ignores `SSL_CERT_FILE`, so add `$work/ca.pem` to the keychain or run this step on Linux.

## Step 4: Read the provenance

```bash
cos verify-attestation --key k8s://openshift-pipelines/signing-secrets --insecure-ignore-tlog \
  --type slsaprovenance "$img" 2>"$work/att.err" |
  jq -r '.payload | @base64d | fromjson | .predicate | select(.buildType | endswith("/PipelineRun")) |
    "pipeline: \(.invocation.environment.labels["tekton.dev/pipeline"])",
    "revision: \(.invocation.parameters["git-revision"])",
    (.buildConfig.tasks[] | "task: \(.name) \(.status)")'
```

Expected output:

```text
pipeline: clavis-java-build
revision: 538e086d91d7a75665d6fd043c25d73b0f1603d6
task: create-buildrun Succeeded
task: await-buildrun Succeeded
task: syft-sbom Succeeded
task: scan-gate Succeeded
task: emit-image Succeeded
```

The attestation is a SLSA provenance document Chains wrote for the PipelineRun and signed with the same key. It records the pipeline, the commit and the outcome of every task. This is what tells a gated image apart from one that is only signed: Chains signs the image named by any run's results, so running the `clavis-emit-image` task on its own with an unscanned digest would produce a signature that `cosign verify` accepts. Only the provenance shows that the `scan-gate` task ran and succeeded for this digest. That task blocks only what Central enforces: with no enforced build-stage policy it succeeds for every image, so the provenance says "gated" only as truly as [The scan gate]({{ '/docs/scan-gate/' | relative_url }}) step 1 holds. The provenance records the pipeline's name but not its namespace. The admission policies from module 3 stop the `pipeline` ServiceAccount from creating Tasks or changing the pipeline in `clavis` and `clavis-highside`, and refuse a Pipeline named `clavis-java-build` in any other namespace, so the name can be trusted as far as those policies hold; release admins and cluster administrators can still change them. If the command prints nothing, `cat "$work/att.err"` shows why cosign refused.

## Step 5: Run the full signing check

```bash
"$CLAVIS_HOME/clavis-gitops/infrastructure/verify-signing.sh" "clavis/clavis-java@$digest"
```

Expected output:

```text
PASS  signers: image, PipelineRun provenance                   (x509,x509)
PASS  storage: image, PipelineRun provenance                   (oci,oci)
PASS  TaskRun attestations off                                 ()
PASS  transparency log off                                     (false)
PASS  signing-secrets holds the key pair                       (cosign.pub,x509.pem)
PASS  clavis:pipeline cannot get/list/watch the key            (no,no,no)
PASS  clavis-highside:pipeline cannot get/list/watch the key   (no,no,no)
PASS  clavis-highside:clavis-builder cannot get/list/watch the key (no,no,no)
PASS  cosign verify --key                                      (verified)
PASS  provenance from a gated clavis-java-build run            (gated)
PASS  a different key is rejected                              (mismatch)
```

The script repeats steps 1 to 4 and adds what a careful verifier checks: no build identity can read the key, the provenance's subject is this digest, and `syft-sbom`, `scan-gate` and `emit-image` all succeeded in a `clavis-java-build` run. It reads the image through the same route, with its own temporary login and CA.

## Try it: verify with a different key

Generate a throwaway public key and verify against it:

```bash
openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 | openssl pkey -pubout > "$work/other.pub"
cos verify --key "$work/other.pub" --insecure-ignore-tlog "$img" >/dev/null
echo "exit=$?"
```

Expected output:

```text
WARNING: Skipping tlog verification is an insecure practice that lacks transparency and auditability verification for the signature.
Error: no matching signatures: invalid signature when validating ASN.1 encoded signature
error during command execution: no matching signatures: invalid signature when validating ASN.1 encoded signature
exit=12
```

The signature is valid, but not for this key. A verifier that trusts the clavis key accepts the image, and one that trusts any other key refuses it, which is what RHACS does at admission in the next module.

## Checkpoint

```bash
rm -rf -- "$work"
"$CLAVIS_HOME/clavis-gitops/infrastructure/verify-signing.sh" "clavis/clavis-java@$digest"
```

The first command ends your registry session; the script opens its own. All 11 result lines start with `PASS`, as in step 5; a `FAIL` line names the check and what it found. Next, [Enforce signed-only admission]({{ '/docs/signed-only-admission/' | relative_url }}) makes the cluster refuse images this key did not sign.

## For deeper coverage

- The Tekton Chains documentation (tekton.dev/docs/chains), on signers, storage backends and type hinting.
- The Sigstore cosign documentation (docs.sigstore.dev), on key-based verification and `verify-attestation`.
- The SLSA provenance specification (slsa.dev), version 0.2, the format Chains writes.
- Cassie Crossley, *Software Supply Chain Security*, O'Reilly, on build provenance and signing.
