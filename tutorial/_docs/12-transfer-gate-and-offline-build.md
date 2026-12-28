---
title: "Building with no network"
description: "Carry every input of the Python build across the air gap in one signed bundle, verify it on the high side, and run the build with no network in the deny-egress namespace, through the scan gate to a Chains signature."
duration: 60 minutes
order: 12
part: "The air-gapped Python lane"
label: "Module"
kind: module
permalink: /docs/transfer-gate-and-offline-build/
---

## Why this matters

The FastAPI image in [Build the FastAPI image]({{ '/docs/fastapi-and-openssl/' | relative_url }}) read PyPI, crates.io and the Red Hat RPM repositories while it built. A high-side build can reach none of them, and it still has to prove that every file it used is the file someone meant it to use. The answer is a transfer gate. The connected low side collects every input into one bundle and signs it. The high side verifies the whole bundle before it unpacks anything, and the build reads nothing else: its RUN steps have no network at all.

{% include excalidraw.html file="airgap-transfer-gate" alt="Three bands left to right. Low side: collect every input (source, wheels, RPMs, crates, base images), then sign SHA256SUMS. Transfer gate: verify a private copy of the bundle (signature, paths, exact file set, checksums, key id, replay); a failure is rejected with nothing unpacked. High side: publish the base images by digest and an OCI source image, then a hermetic build with no network and no credentials." caption="Figure 12.1: Collect and sign on the low side, verify a private copy at the gate, build on the high side from verified inputs only." %}

## Learning objectives

- Build a signed transfer bundle and say what each part of it is for.
- Verify and unpack it on the high side, and watch a tampered copy fail.
- Publish the verified inputs to `clavis-transfer`, where the build may pull and not push.
- Run the Python pipeline in the deny-egress namespace and read its scan gate.
- Verify the signature and provenance Chains wrote for the Python image.

## Before you start

You need the cluster from [Bootstrap the platform]({{ '/docs/bootstrap-the-platform/' | relative_url }}) and `$CLAVIS_HOME` from [Start here]({{ '/docs/start-here/' | relative_url }}). Log `oc` in as a cluster admin with `oc login`: `publish.sh` pushes to `clavis-transfer` with the session token, and a client-certificate kubeconfig has none. On the workstation you need `podman`, `skopeo`, `buildah`, `uv`, `python3`, `openssl`, `jq`, `tkn` and `cosign`. The workstation plays both sides: it is the connected low side when it makes the bundle, and the high side's ingest host when it verifies and publishes.

Apply the current infrastructure, which adds the `clavis-transfer` namespace and the build's mirror configuration, and refresh the registry credential:

```bash
cd "$CLAVIS_HOME/clavis-gitops"
tools/with-tool-images.sh infrastructure/ | oc apply --server-side --force-conflicts -f -
infrastructure/registry-auth.sh
```

## What crosses the gap

`transfer/make-bundle.sh` collects one of everything the build reads:

| Bundle path | Contents | Checked on the high side by |
|---|---|---|
| `source.tar` | `git archive` of the commit | the bundle signature |
| `wheels/` | exactly the hashed files `uv.lock` and `build-inputs/*.txt` name: sdists for `cffi` and `cryptography`, CPython 3.14 x86_64 wheels for the rest | the signature, then `uv --require-hashes` |
| `rpms/` | the closure of `build-inputs/build-rpms.txt`, resolved inside the pinned build base | the signature, then `dnf` against the Red Hat release key |
| `crates.tar` | `cargo vendor --locked` of the `cryptography` sdist's `Cargo.lock` | the signature, then cargo against `Cargo.lock` |
| `images/` | each `FROM` image, every architecture, so the pinned index digest survives | the signature, then the digest pin |
| `SHA256SUMS`, `.sig` | a checksum per file and an ECDSA P-256 signature over the list | the trusted public key |

Every input is checked twice: once by the bundle signature, and once by its own ecosystem's lock or key. The lock files say what was resolved on the low side; the signature says that what arrived is what was sent.

{% include excalidraw.html file="hermetic-build-path" alt="Four bands left to right. Low side: make-bundle.sh produces source, wheels, RPMs, crates, base images, SHA256SUMS and a signature. Transfer gate: ingest-bundle.sh checks the signature, paths, completeness and checksums; a tampered bundle is rejected and nothing is unpacked. clavis-transfer: base images by digest and the OCI source bundle with airgap/. Build pod in clavis-highside: pull the bases through the registries.conf mirror, buildah build with no network inside unshare, push by digest, then SBOM, scan gate, emit and Chains signing." caption="Figure 12.2: The verified inputs reach the build through clavis-transfer; only the base-image pull and the push use the network." %}

## Step 1: Create the transfer key

```bash
cd "$CLAVIS_HOME/clavis-python"
transfer/transfer-key.sh "$CLAVIS_HOME/transfer-key"
```

Expected output (your path differs):

```text
private: /home/you/clavis/transfer-key/transfer-key.pem (keep on the low side)
public:  /home/you/clavis/transfer-key/transfer-key.pub.pem (install on the ingest host)
```

The script refuses to overwrite an existing key; to run the module again, reuse the key or remove the directory first. ECDSA P-256 with SHA-256 is approved under FIPS 140-3. On a real low side the private key lives in an HSM or KMS, and the public half reaches the ingest host through a channel other than the bundle.

## Step 2: Build the bundle on the low side

```bash
work=$(mktemp -d)
transfer/make-bundle.sh "$work/bundle" "$CLAVIS_HOME/transfer-key/transfer-key.pem"
```

The script refuses a working tree with uncommitted changes, because the bundle names a commit. It takes about a minute. Expected output (the commit and path differ):

```text
== source (bf1c6b314606252d5ebe4dc60d60bcf274002ce6)
== wheels and sdists
53 files
== rpms and crates (inside registry.access.redhat.com/ubi10/ubi@sha256:ed981255cbea5a1bab30f599846805f28e16c15eb56a8c3d780978cf2fa0c552)
50 rpms
== base images
ubi10-ubi
ubi10-python-314-minimal
== SHA256SUMS and signature
bundle /tmp/clavis-m12b.jwrE/bundle: 218 files, 805M
```

Three details make the bundle exact. `fetch-inputs.py` asks the PyPI JSON API for each pinned release and keeps only files whose SHA-256 is in the lock, so nothing unlocked rides along. The RPMs are resolved by `dnf` inside the same pinned image the build starts from, so the closure is what that image lacks and no more. The crates are vendored by the `cargo` from that closure, the one the build will run. Most of the 805 MB is the two base images in four architectures each; copying the whole index is what keeps the digest the Containerfile pins.

## Step 3: Verify and unpack on the high side

```bash
transfer/ingest-bundle.sh "$work/bundle" "$CLAVIS_HOME/transfer-key/transfer-key.pub.pem" "$work/ingest"
```

Expected output:

```text
Verifying signature over SHA256SUMS ...
Checking listed paths ...
Checking the bundle holds exactly the listed files ...
Verifying 218 checksums ...
Bundle verified.
context: /tmp/clavis-m12b.jwrE/ingest/context
  commit bf1c6b314606252d5ebe4dc60d60bcf274002ce6, created 2026-12-28T18:06:38Z
  50 rpms, 53 wheels and sdists, 33 crates
```

`ingest-bundle.sh` first copies the bundle into `$work/ingest/bundle`, a directory only you can write, and checks that copy. It resolves the public key's path before it looks inside the bundle, so a key file shipped in the bundle cannot stand in for yours. Every later step, including `publish.sh`, reads the copy, so a file swapped on the transfer media after the check never reaches the build.

The order of the checks matters. The signature is checked first, because an attacker who can edit `SHA256SUMS` can make any file pass its checksum. Each listed path must be a plain relative path, so a signed `../` line cannot point outside the bundle. The bundle must hold exactly the listed files, because `sha256sum --check` ignores a file nobody listed. Only then are the checksums compared, and `bundle.json` must name the key that signed it. Ingest also refuses archive members that are links, setuid files or that leave their directory, and unpacks nothing unless every check passes.

Ingest records the bundle it accepted in `~/.local/state/clavis-transfer/last-accepted`. A different bundle created earlier is refused, so an old bundle that still carries a valid signature, and pins inputs since found vulnerable, cannot be replayed. The same bundle may be ingested again.

The result is a build context: the source tree with `airgap/rpms`, `airgap/wheels` and `airgap/vendor` filled in, and `$work/ingest/.verified`, which names the accepted `SHA256SUMS`.

## Step 4: Publish the inputs to the cluster

```bash
transfer/publish.sh "$work/ingest" "$CLAVIS_HOME/transfer-key/transfer-key.pub.pem"
```

Expected output:

```text
== base images
image-registry.openshift-image-registry.svc:5000/clavis-transfer/ubi10-ubi@sha256:ed981255cbea5a1bab30f599846805f28e16c15eb56a8c3d780978cf2fa0c552  (from registry.access.redhat.com/ubi10/ubi@sha256:ed981255cbea5a1bab30f599846805f28e16c15eb56a8c3d780978cf2fa0c552)
image-registry.openshift-image-registry.svc:5000/clavis-transfer/ubi10-python-314-minimal@sha256:8503e24454194aafb23003a8f6898b8a93cca93f9bcb4fb5324d47918057f3f3  (from registry.access.redhat.com/ubi10/python-314-minimal@sha256:8503e24454194aafb23003a8f6898b8a93cca93f9bcb4fb5324d47918057f3f3)
== source bundle
image-registry.openshift-image-registry.svc:5000/clavis-transfer/clavis-python-source@sha256:49b8b35878b5dee7dce2245d2612891149facf191701a71330552e811696ca2d  (commit bf1c6b314606252d5ebe4dc60d60bcf274002ce6, tagged ingested)
== PyPI mirror
53 files in the mirror
```

`publish.sh` verifies the copy again, refuses to run unless it is the bundle ingest accepted last, and unpacks the context afresh from it, so nothing edited in `$work/ingest` after ingest reaches the image. It also checks that each image directory holds the digest `bundle.json` claims. The mirrored digests equal the public ones: `skopeo copy --all --preserve-digests` keeps every manifest byte. The context becomes an OCI image tagged `ingested`, which the `Build` names as its source. The wheels also go to the PyPI mirror, a browsable index for high-side developers; the build does not use it.

`clavis-transfer` is a separate namespace for a reason. The build identity, `clavis-builder`, pushes its output to `clavis-highside`, so inputs kept there could be overwritten by a build. In `clavis-transfer` it may only pull. `infrastructure/verify-airgap.sh` checks both halves:

```text
PASS  builder SA may pull from clavis-transfer         (yes)
PASS  builder SA may not push to clavis-transfer       (no)
```

## Step 5: Apply the build and the pipeline

```bash
oc apply --server-side --force-conflicts \
  -f shipwright/clusterbuildstrategy-buildah-airgap.yaml -f shipwright/build.yaml
"$CLAVIS_HOME/clavis-gitops/tools/with-tool-images.sh" tekton/ |
  oc apply --server-side --force-conflicts -n clavis-highside -f -
```

The strategy runs three steps that share one buildah storage volume: `pull` and `push` hold the registry credential, and `build` does not. Four parts of it carry the air gap.

**The base-image pull goes to the mirror.** The pull runs inside the build pod, so the node's mirror settings do not apply. The strategy mounts a `registries.conf` from clavis-gitops `infrastructure/buildah-airgap.yaml`, with one digest-only entry per approved image:

```toml
[[registry]]
prefix = "registry.access.redhat.com/ubi10/python-314-minimal"
location = "registry.access.redhat.com/ubi10/python-314-minimal"
[[registry.mirror]]
location = "image-registry.openshift-image-registry.svc:5000/clavis-transfer/ubi10-python-314-minimal"
pull-from-mirror = "digest-only"
```

The base-image gate is unchanged: it pulls only the `Build`'s `approved-base-images`, then builds with `--pull=never` and a policy that rejects every transport.

**RUN steps have no network.** buildah's chroot isolation shares the pod's network and refuses `--network=none`, so the build step runs buildah inside new user, network and mount namespaces:

```bash
unshare --user --net --mount --map-users=0:0:65536 --map-groups=0:0:65536 -- \
  bash -euo pipefail -c '
    for d in $CLAVIS_HIDE /workspace/shp-*; do
      if [[ -d $d ]]; then mount -t tmpfs -o size=64k,mode=0700 clavis-hidden "$d"; fi
    done
    exec buildah --storage-driver="$STORAGE_DRIVER" build --pull=never \
      --signature-policy "$1" --format oci --file "$CONTAINERFILE" \
      --build-arg "AIRGAP=$AIRGAP" --build-arg "UV_FIND_LINKS=$UV_FIND_LINKS" \
      --tag "$OUTPUT_TAG" "$CONTEXT"
  ' build "$policy_dir/clavis-build-policy.json"
```

The identity map keeps root as root and every file owner's ID unchanged. The new network namespace holds only a loopback device, so a RUN step cannot reach the mirror, the registry or DNS. `tests/test_base_gate.sh` includes a RUN step that fails if it can connect out; removing the `unshare` makes that case fail.

**RUN steps hold no secret.** The build runs `cryptography`'s and `cffi`'s build scripts and every crate's `build.rs` as root. The build step has no registry credential, and inside its mount namespace an empty tmpfs covers each path where the pod holds one (`CLAVIS_HIDE` and `/workspace/shp-*`: the service account token, Tekton's copied credentials, any secret Shipwright mounts). buildah also drops `CAP_SYS_PTRACE` for RUN steps, so they cannot read another process's root or environment; the cover is for a step that escapes its chroot. The run below shows the split:

```text
step-source-default: auth=false env=0
step-pull: auth=true env=1
step-build: auth=false env=0
step-push: auth=true env=1
```

**The Containerfile reads `airgap/`.** With `AIRGAP=1`, each step that needs inputs bind-mounts `airgap/` from the context, so nothing from it lands in a layer:

```dockerfile
RUN --mount=type=bind,source=airgap,target=/airgap \
    set -eu; \
    if [ "$AIRGAP" = 1 ]; then \
        rpm --import /etc/pki/rpm-gpg/RPM-GPG-KEY-redhat-release; \
        dnf install -y --disablerepo='*' --setopt=install_weak_deps=False \
            --setopt=localpkg_gpgcheck=1 /airgap/rpms/*.rpm; \
```

The wheel installs keep `--no-index --find-links /airgap/wheels --require-hashes`, and `build-inputs/cargo-config.airgap.toml` points cargo at `/airgap/vendor` with `offline = true`.

## Step 6: Run the pipeline

```bash
pr=$(oc create -n clavis-highside -f tekton/pipelinerun.yaml -o jsonpath='{.metadata.name}')
tkn pipelinerun logs -f "$pr" -n clavis-highside >/dev/null 2>&1 || true
tkn pipelinerun describe "$pr" -n clavis-highside | sed -n '/^Results/,/^Workspaces/p;/^Taskruns/,$p'
```

The run takes about two minutes. Expected output (names and digest differ):

```text
Results

 NAME           VALUE
 IMAGE_URL      image-registry.openshift-image-registry.svc:5000/clavis-highside/clavis-python
 IMAGE_DIGEST   sha256:84ea24ae4c56ae16f03d143432e5364e623aee0e6ebf74fe340c630aaa1a737d

Workspaces
Taskruns

 NAME                                  TASK NAME         STARTED          DURATION   STATUS
 clavis-python-qhxzs-emit-image        emit-image        5 seconds ago    5s         Succeeded
 clavis-python-qhxzs-scan-gate         scan-gate         15 seconds ago   10s        Succeeded
 clavis-python-qhxzs-syft-sbom         syft-sbom         25 seconds ago   10s        Succeeded
 clavis-python-qhxzs-await-buildrun    await-buildrun    2 minutes ago    1m48s      Succeeded
 clavis-python-qhxzs-create-buildrun   create-buildrun   2 minutes ago    6s         Succeeded
```

The build log shows the offline path: `dnf` ends with `Complete!` from the bundled RPMs, cargo compiles 40 crates from the vendored tree, and `cryptography` builds from its sdist into `cryptography-51.0.1-cp314-abi3-linux_x86_64.whl`. The build TaskRun records which source bundle it built:

```bash
oc get taskrun -n clavis-highside -l "buildrun.shipwright.io/name=$(oc get buildrun -n clavis-highside \
  --sort-by=.metadata.creationTimestamp -o name | tail -1 | cut -d/ -f2)" \
  -o jsonpath='{.items[0].status.results[?(@.name=="shp-source-default-image-digest")].value}{"\n"}'
```

```text
sha256:49b8b35878b5dee7dce2245d2612891149facf191701a71330552e811696ca2d
```

That is the digest `publish.sh` printed in Step 4.

### The gate works on the high side too

When this module was first run, the pipeline used an earlier `python-314-minimal` pin, and the scan gate failed it:

```text
| clavis: fixable Important or Critical CVE |   HIGH   |      X       | ... | - Fixable CVE-2026-154739 (CVSS 7.8) (severity Important) found in component 'sqlite-libs' (version 3.46.1-7.el10_3), resolved by version 0:3.46.1-8.el10_3 |
ERROR:	failed policies found: 2 policies violated that are failing the check
```

`emit-image` was skipped, so Chains signed nothing. The fix was the loop this tutorial is about, run by hand: a newer `python-314-minimal` carried `sqlite-libs-3.46.1-8`. The new digest went into the `Containerfile`, the `Build`'s approved list and `docs/SURVEY.md`. Then came a new bundle, the gate, a publish and a passing run. A base-image fix crosses the air gap the same way a source change does. The Central side matches against the vulnerability database uploaded offline in [Bootstrap the platform]({{ '/docs/bootstrap-the-platform/' | relative_url }}), so a result is as current as that upload.

## Step 7: Verify the signature and provenance

```bash
digest=$(oc get pipelinerun "$pr" -n clavis-highside -o jsonpath='{.status.results[?(@.name=="IMAGE_DIGEST")].value}')
PIPELINE=clavis-python "$CLAVIS_HOME/clavis-gitops/infrastructure/verify-signing.sh" \
  "clavis-highside/clavis-python@$digest" | tail -3
```

Expected output:

```text
PASS  cosign verify --key                                      (verified)
PASS  provenance from a gated clavis-python run                (gated)
PASS  a different key is rejected                              (mismatch)
```

The same key that signs the Java image signs this one, and the provenance names a `clavis-python` run in which the SBOM, the scan gate and `emit-image` succeeded. The SBOM sits beside the image as `clavis-python:sha256-<hex>.sbom`, in CycloneDX.

## Try it: tamper with a bundle

Copy the bundle, change one byte of one wheel, and ingest the copy:

```bash
cp -r "$work/bundle" "$work/tampered"
printf 'x' >> "$work/tampered/wheels/$(ls "$work/tampered/wheels" | grep '^fastapi')"
transfer/ingest-bundle.sh "$work/tampered" "$CLAVIS_HOME/transfer-key/transfer-key.pub.pem" "$work/tampered-out"
ls "$work/tampered-out"
```

Expected output (paths differ):

```text
Verifying signature over SHA256SUMS ...
Checking listed paths ...
Checking the bundle holds exactly the listed files ...
Verifying 218 checksums ...
wheels/fastapi-0.168.1-py3-none-any.whl: FAILED
sha256sum: WARNING: 1 computed checksum did NOT match
REJECTED: checksum mismatch
ls: cannot access '/tmp/.../tampered-out': No such file or directory
```

The signature still verifies, because `SHA256SUMS` is untouched; the checksum catches the change, and nothing is unpacked. Add an unlisted file instead, or re-sign `SHA256SUMS` with a key of your own, and the gate rejects the bundle at the completeness or the signature check. `tests/test_transfer.sh` runs these cases and more on every CI run.

## Checkpoint

```bash
oc get pipelinerun -n clavis-highside \
  -o 'custom-columns=NAME:.metadata.name,REASON:.status.conditions[0].reason,SIGNED:.metadata.annotations.chains\.tekton\.dev/signed'
```

Expected output: one line per run, with `Succeeded` for yours (names differ):

```text
NAME                  REASON      SIGNED
clavis-python-qhxzs   Succeeded   true
```

`SIGNED` is Chains' annotation on the PipelineRun: it records that Chains wrote the run's provenance, which it does for failed runs too. The image signature is a separate matter. Only a run that passed the gate produces `IMAGE_URL` and `IMAGE_DIGEST`, so only its image is signed; in the author's history the gate-stopped run from the section above shows `Failed` here and has no signed image. Delivery takes the signed digests from both lanes into `clavis-apps` next.

## For deeper coverage

- The uv documentation on `uv export`, `uv pip install` and hash-checking with `--require-hashes`.
- The Cargo documentation on source replacement and `cargo vendor`.
- The containers-registries.conf(5) man page, on mirrors and `pull-from-mirror`.
- The buildah documentation, on chroot isolation and `--network`.
- The Shipwright documentation (shipwright.io), on OCI artifact sources.
- unshare(1) and user_namespaces(7), on identity maps in a new user namespace.
