---
title: "Check the pins"
description: "Find every base image and tool image pin in the two build repos, compare a pin with where its tag points today, and run the checks that reject an unpinned image."
duration: 25 minutes
order: 4
part: "Platform"
label: "Module"
kind: module
permalink: /docs/check-the-pins/
---

## Why this matters

The remediation loop only works if the image the scanner checked and the image the cluster runs are the same bytes. That property starts before any build: every base image and every pipeline tool image is named by its digest, the SHA-256 of its manifest. A tag is a pointer the registry owner can move. In this module you find those pins, watch a tag drift away from one, and run the check that fails the build when a pin is missing.

{% include excalidraw.html file="tag-and-digest" alt="Red Hat publishes a new manifest of the openjdk-25 image on every rebuild, each with its own digest. The Containerfile pin points at the build of 2026-12-20 by digest and stays there. The tag 1.24 moved to the build of 2026-12-22." caption="Figure 4.1: The pin names one build; the tag follows the newest one" %}

## Learning objectives

- Find the base image pins in both Containerfiles and the tool image pins in the Tekton tasks.
- Resolve a tag to its current digest with `skopeo` and compare it with the pin.
- Run the Containerfile check and watch it reject a tag-only `FROM`.
- Confirm that every Python dependency in the lock carries a hash.

## Before you start

You need the four repos under `$CLAVIS_HOME` and `skopeo` on your `PATH`, both from [Start here]({{ '/docs/start-here/' | relative_url }}). The images live on `registry.access.redhat.com`, which serves them without a login. No cluster is needed for this module.

## Step 1: Read the base image pins

```bash
cd "$CLAVIS_HOME"
grep -H '^FROM' clavis-java/Containerfile clavis-python/Containerfile | cut -c1-110
```

Expected output:

```text
clavis-java/Containerfile:FROM registry.access.redhat.com/ubi10/openjdk-25:1.24@sha256:9b2952a5c28173a7017aeeb
clavis-java/Containerfile:FROM registry.access.redhat.com/ubi10/openjdk-25-runtime:1.24@sha256:21c2251e4f3a405
clavis-python/Containerfile:FROM registry.access.redhat.com/ubi10/ubi@sha256:7494c76b006644073236523ae5c1f5fb4
clavis-python/Containerfile:FROM registry.access.redhat.com/ubi10/python-314-minimal@sha256:a855d75519bd86810b
```

Each lane builds in a fuller image and runs in a smaller one: Java builds on `openjdk-25` and runs on `openjdk-25-runtime`; Python builds on `ubi` and runs on `python-314-minimal`. Every line ends in `@sha256:`, so the registry resolves the digest and ignores the tag. The Java lines keep the tag `1.24` in front of the digest as a hint: it tells a reader, and the Renovate configuration in `clavis-java/renovate.json`, which release stream the pin follows. The Python lines have no tag, so Renovate's regex does not match them and their pins are bumped by hand for now. Each repo's `docs/SURVEY.md` records the same pins with their full digests.

## Step 2: Ask the registry where the tag points now

{% raw %}
```bash
skopeo inspect --format '{{.Digest}}' docker://registry.access.redhat.com/ubi10/openjdk-25:1.24
```
{% endraw %}

Output on 2026-12-22:

```text
sha256:3ba803c810095f169ed5bc854e5e875f5cde5676f53b897a9aff66d450e3a682
```

That is not the pinned `9b2952a5...`. Red Hat rebuilds its images as errata ship and moves the tag to each new build, so your output is probably a third digest. A Containerfile that said `FROM ...openjdk-25:1.24` would have built on different bytes on 2026-12-20 and 2026-12-22, with no commit to show it.

## Step 3: See what changed between the two

Read the pinned digest from the Containerfile and compare its build labels with the tag's:

{% raw %}
```bash
pin=$(grep -oE 'openjdk-25:1.24@sha256:[0-9a-f]{64}' clavis-java/Containerfile | cut -d@ -f2)
for ref in "openjdk-25@${pin}" openjdk-25:1.24; do
  skopeo inspect --format '{{index .Labels "build-date"}}  {{index .Labels "release"}}' \
    "docker://registry.access.redhat.com/ubi10/${ref}"
done
```
{% endraw %}

Expected output (the second line is whatever the tag points at when you run it):

```text
2026-12-20T22:30:15Z  1797496997
2026-12-22T23:22:33Z  1797938795
```

Same version, `1.24`, two builds two days apart. If the pin has been bumped since this page was written, both lines may show the same build; if Red Hat has since removed the old manifest from the registry, the first line is a `manifest unknown` error instead. Moving the pin to the newer build is a one-line change to the digest that goes through the same review and pipeline as a code change. `clavis-java/renovate.json` is written to raise that change for the Java lane, but Renovate does not run against these repositories yet, so today the bump is made by hand. The runtime stage also runs `microdnf upgrade` so packages Red Hat fixed after the pinned build still reach the image; the SBOM in [SBOM with Syft]({{ '/docs/generate-the-sbom/' | relative_url }}) records exactly which ones.

## Step 4: Run the Containerfile check

```bash
"$CLAVIS_HOME/clavis-java/scripts/verify-image.sh"
```

Expected output:

```text
OK
```

The script requires that every `FROM` is a `registry.access.redhat.com/ubi10/` image with a 64-character digest, that the build is multi-stage, and that the TLS named-group setting from [Build the Quarkus image]({{ '/docs/build-the-quarkus-image/' | relative_url }}) is present without an ML-KEM group. CI runs it on every pull request to `clavis-java`.

## Step 5: Check the pipeline tool images

The Tekton tasks pull tool images for the BuildRun steps, the SBOM and the scan gate. Red Hat publishes most of them, and those are pinned in git. Count any Red Hat reference without a digest, list the pinned ones, then list the images your cluster builds:

```bash
grep -hE '^[[:space:]]*(image|default):.*registry' \
  clavis-java/tekton/tasks/*.yaml clavis-python/tekton/*.yaml | grep -v 'clavis-tools/' | grep -vc '@sha256:'
grep -hoE 'registry[^ ]*@sha256:' \
  clavis-java/tekton/tasks/*.yaml clavis-python/tekton/*.yaml | sort | uniq -c
grep -hoE 'clavis-tools/[^ ]*' \
  clavis-java/tekton/tasks/*.yaml clavis-python/tekton/*.yaml | sort | uniq -c
```

Expected output:

```text
0
      2 registry.access.redhat.com/ubi10/ubi-minimal:10.3@sha256:
      2 registry.redhat.io/advanced-cluster-security/rhacs-roxctl-rhel9@sha256:
      4 registry.redhat.io/openshift4/ose-cli-rhel9@sha256:
      1 clavis-tools/oras
      2 clavis-tools/syft
```

Zero unpinned Red Hat references. `ose-cli` runs the BuildRun steps, `rhacs-roxctl` runs the scan gate, and `ubi-minimal` runs the emit step. A tool image pulled by tag could change what scans or signs the application without a commit saying so, which is the same risk as a moving base image.

Syft and ORAS have no digest in git because your cluster builds them on UBI from `clavis-gitops/tools/` during [Bootstrap the platform]({{ '/docs/bootstrap-the-platform/' | relative_url }}). The builds are not byte-identical from one cluster to the next, so a digest from one cluster would not exist on yours. The build records each digest in a ConfigMap, and the tasks are applied through `clavis-gitops/tools/with-tool-images.sh`, which adds those digests and refuses to render a tool image it has no digest for.

## Step 6: Check the Python lock

The air-gapped lane installs from `uv.lock`, and every file it downloads must match a hash in that lock:

```bash
cd "$CLAVIS_HOME/clavis-python"
grep -c '^\[\[package\]\]' uv.lock
grep -c 'hash = "sha256:' uv.lock
uv export --frozen --no-dev --no-emit-project --format requirements-txt | grep -A3 '^cryptography=='
```

Expected output:

```text
48
406
cryptography==51.0.1 \
    --hash=sha256:0555f595f0c11827b2560d7f426cb8e7f149647fea4c51c459145864aca46d4c \
    --hash=sha256:0cef2293d42372bff229bf460f4f54901f57bc5cfdd3ad22db5eae905e28fd1b \
    --hash=sha256:17805e0fa1d90997b0841d4091e7f96b333af9ad5807f6dfee3ea2e630f5ed54 \
```

48 packages carry 406 hashes, one per published file (the source archive and each platform's wheel). `uv export` is the command the Containerfile runs to produce the requirements file that `uv pip install --require-hashes` reads; a file whose hash is not in the list is refused. [Build the FastAPI image]({{ '/docs/fastapi-and-openssl/' | relative_url }}) uses this file, and [Building with no network]({{ '/docs/transfer-gate-and-offline-build/' | relative_url }}) depends on it.

## Try it: remove a pin

Copy the Containerfile and its check into a scratch directory, strip the digest from the runtime `FROM`, and run the check against the copy:

```bash
t=$(mktemp -d)
cp -r "$CLAVIS_HOME/clavis-java/Containerfile" "$CLAVIS_HOME/clavis-java/scripts" "$t"/
sed -i 's#^\(FROM registry.access.redhat.com/ubi10/openjdk-25-runtime:1.24\)@sha256:[0-9a-f]*#\1#' "$t/Containerfile"
"$t/scripts/verify-image.sh"; echo "exit=$?"
rm -rf "$t"
```

Expected output:

```text
FAIL: FROM not UBI10-by-digest: FROM registry.access.redhat.com/ubi10/openjdk-25-runtime:1.24
exit=1
```

On macOS, use `sed -i ''` in place of `sed -i`. The check names the line and fails, which is what stops the pull request in CI.

## Checkpoint

Back in `$CLAVIS_HOME`, steps 4 and 5 both pass:

```bash
cd "$CLAVIS_HOME"
clavis-java/scripts/verify-image.sh && \
  grep -hE '^[[:space:]]*(image|default):.*registry' clavis-java/tekton/tasks/*.yaml clavis-python/tekton/*.yaml | grep -v 'clavis-tools/' | grep -vc '@sha256:'
```

The output is `OK` followed by `0`. Next, [Build the Quarkus image]({{ '/docs/build-the-quarkus-image/' | relative_url }}) builds the Java service on these pins.

## For deeper coverage

- The OCI Image Specification (github.com/opencontainers/image-spec), the sections on manifests, image indexes and digests.
- The `skopeo inspect` manual page, for reading manifests and labels without pulling an image.
- The uv documentation (docs.astral.sh/uv) on `uv export` and hash-checking installs.
- Cassie Crossley, *Software Supply Chain Security*, O'Reilly, on pinning dependencies as a supply-chain control.
