---
title: "SBOM with Syft"
description: "Fetch the SPDX SBOM the pipeline stored beside the image under a tag derived from its digest, answer package questions from it without rebuilding, and confirm it describes the exact digest that was gated."
duration: 25 minutes
order: 7
part: "Supply-chain integrity"
label: "Module"
kind: module
permalink: /docs/generate-the-sbom/
---

## Why this matters

A scanner tells you what is vulnerable in an image today. An inventory tells you what is in it at all, so when the next CVE is published you can answer "which images contain this package, at which version?" from stored documents, without rebuilding or rescanning. The pipeline's `syft-sbom` task writes that inventory for the built digest and stores it in the image's own repository, so the image and its inventory cannot drift apart.

{% include excalidraw.html file="sbom-tag-by-digest" alt="Repository clavis/clavis-java in the internal registry. The image manifest has digest sha256:f4443d5a. Three tags are named after that digest: sha256-f4443d5a.sbom holds the SPDX SBOM pushed by syft-sbom, .sig the signature pushed by Chains, and .att the provenance pushed by Chains. The commit tag 538e086 also points at the manifest but moves on each rebuild." caption="Figure 7.1: The SBOM, signature and provenance are found by the image digest" %}

## Learning objectives

- Reach the internal registry from your workstation through its route, trusting the cluster's ingress CA.
- Find and fetch the SBOM for a digest with `oras`.
- Answer package questions from the SBOM with `jq`.
- Confirm the SBOM describes the digest the pipeline gated.

## Before you start

Finish [Run the Java pipeline]({{ '/docs/run-the-java-pipeline/' | relative_url }}); you need its successful run. You need `oras` and `jq` from [Start here]({{ '/docs/start-here/' | relative_url }}).

## Step 1: Open a registry session

The registry inside the cluster is reached from your workstation through its default route. Put the CA and a login in a fresh directory, so nothing is written to your global container configuration. On Linux the directory goes under `$XDG_RUNTIME_DIR`, which is memory-backed; on macOS it goes under `$TMPDIR`, on disk. Either way the `trap` removes it when the shell exits:

{% raw %}
```bash
eval "$(crc oc-env)"
reg=$(oc get route default-route -n openshift-image-registry -o jsonpath='{.spec.host}')
work=$(mktemp -d "${XDG_RUNTIME_DIR:-${TMPDIR:-/tmp}}/clavis.XXXXXX")
trap 'rm -rf -- "$work"' EXIT
oc get configmap default-ingress-cert -n openshift-config-managed \
  -o jsonpath='{.data.ca-bundle\.crt}' > "$work/ca.pem"
oc registry login --registry="$reg" --to="$work/config.json"
o=(--ca-file "$work/ca.pem" --registry-config "$work/config.json")
```
{% endraw %}

Expected output (the directory name differs):

```text
Saved credentials for default-route-openshift-image-registry.apps-crc.testing into /run/user/1000/clavis.Kq3v9xYb2F/config.json
```

`oc registry login` stores your current `oc` token in that file. Logged in as `kubeadmin`, that is a cluster-admin token valid for about a day, not a registry-only credential, which is why it goes in a directory only you can read (`mktemp -d` creates it mode 0700) and never in `~/.docker`. `$o` passes the CA and the login to every `oras` command below, and TLS stays verified against the cluster's own ingress CA. The checkpoint removes the directory; run it even if you stop early, because the next module's session replaces this `trap`.

## Step 2: Find the SBOM for the digest

Read the gated digest from the last successful run and turn it into the SBOM's tag:

{% raw %}
```bash
digest=$(oc get pipelinerun -n clavis --sort-by=.metadata.creationTimestamp \
  -o jsonpath='{range .items[?(@.status.conditions[0].reason=="Succeeded")]}{.status.results[?(@.name=="IMAGE_DIGEST")].value}{"\n"}{end}' | tail -1)
tag="sha256-${digest#sha256:}.sbom"
oras manifest fetch --pretty "${o[@]}" "$reg/clavis/clavis-java:$tag"
```
{% endraw %}

Expected output (digests differ):

```text
{
  "schemaVersion": 2,
  "mediaType": "application/vnd.oci.image.manifest.v1+json",
  "artifactType": "application/spdx+json",
  "config": {
    "mediaType": "application/vnd.oci.empty.v1+json",
    "digest": "sha256:44136fa355b3678a1146ad16f7e8649e94fb4fc21fe77e8310c060f61caaff8a",
    "size": 2,
    "data": "e30="
  },
  "layers": [
    {
      "mediaType": "application/spdx+json",
      "digest": "sha256:d390e96925c1a150e4d6d917df3cef935d6a0519f8cbc3e4b60487aaf116a022",
      "size": 2384388,
      "annotations": {
        "org.opencontainers.image.title": "sbom.spdx.json"
      }
    }
  ],
  "annotations": {
    "dev.clavis.sbom.subject": "image-registry.openshift-image-registry.svc:5000/clavis/clavis-java@sha256:f4443d5aa5651c622a33de54c87d9ced331737716998a23f05bc60d3f0b6a630",
    "org.opencontainers.image.created": "2026-12-23T21:49:20Z"
  }
}
```

The SBOM is an OCI artifact of type `application/spdx+json` with one layer, the document itself, and an annotation naming the image it describes. OCI registries can link an artifact to an image through a `subject` field and the referrers API, but the OpenShift registry does not serve that API. The task follows cosign's convention instead and names the tag after the digest: `sha256-<hex>.sbom`. Anyone who knows the digest can find the SBOM.

## Step 3: Pull the SBOM and read its header

```bash
oras pull "${o[@]}" -o "$work/sbom" "$reg/clavis/clavis-java:$tag"
f="$work/sbom/sbom.spdx.json"
jq -r '.spdxVersion, .creationInfo.creators[], (.packages | length)' "$f"
```

Expected output:

```text
Downloading d390e96925c1 sbom.spdx.json
Downloaded  d390e96925c1 sbom.spdx.json
Pulled [registry] default-route-openshift-image-registry.apps-crc.testing/clavis/clavis-java:sha256-f4443d5aa5651c622a33de54c87d9ced331737716998a23f05bc60d3f0b6a630.sbom
Digest: sha256:a1be479c6bff9a7344b5705054a32a813635e79b1ad0ef75e895465d1bfdc444
SPDX-2.3
Organization: Anchore, Inc
Tool: syft-1.58.0
300
```

An SPDX 2.3 document written by Syft 1.58.0, listing 300 packages. Syft scanned the image from the registry by digest, read the RPM database of the UBI base and the Java archives of the Quarkus application, and wrote what it found.

## Step 4: Answer package questions

Count the packages by type, then look up three by name:

{% raw %}
```bash
jq -r '[.packages[].externalRefs[]? | select(.referenceType=="purl") | .referenceLocator
        | capture("^pkg:(?<t>[a-z]+)/").t] | group_by(.) | map("\(.[0]) \(length)") | .[]' "$f"
jq -r '.packages[] | select(.name=="openssl-libs" or .name=="quarkus-core" or .name=="log4j-core")
       | [.name, .versionInfo] | @tsv' "$f"
```
{% endraw %}

Expected output:

```text
maven 180
oci 1
rpm 119
openssl-libs	1:3.5.10-1.el10_3
quarkus-core	3.40.2.1
```

Each package carries a package URL (purl): 119 RPMs from the base image, 180 Maven artifacts from the application, and one entry for the image itself. The second query asked for three names and got two: Syft found no `log4j-core`. That is a strong first answer to a Log4j advisory, and it came from a stored file without rebuilding anything. It is not proof of absence: Syft can miss a library copied into another jar under a different package name, and the SBOM is only as trustworthy as push access to the repository, so confirm a finding that matters with `roxctl image scan` ([The scan gate]({{ '/docs/scan-gate/' | relative_url }}) uses it).

## Step 5: See what else is named by the digest

```bash
oras repo tags "${o[@]}" "$reg/clavis/clavis-java" | grep "${digest#sha256:}"
```

Expected output:

```text
sha256-f4443d5aa5651c622a33de54c87d9ced331737716998a23f05bc60d3f0b6a630.att
sha256-f4443d5aa5651c622a33de54c87d9ced331737716998a23f05bc60d3f0b6a630.sbom
sha256-f4443d5aa5651c622a33de54c87d9ced331737716998a23f05bc60d3f0b6a630.sig
```

Three artifacts hang off the one digest: the SBOM from `syft-sbom`, and the signature (`.sig`) and provenance attestation (`.att`) that Tekton Chains pushed after the run. [Sign with Tekton Chains]({{ '/docs/sign-with-chains/' | relative_url }}) verifies those two. The registry does not link the tag to the image; it is only a name. Anyone with push access to the repository could overwrite `sha256-<hex>.sbom`, so the SBOM is only as trustworthy as push access to `clavis/clavis-java`.

## Try it: build the same commit twice

Run [Run the Java pipeline]({{ '/docs/run-the-java-pipeline/' | relative_url }}) step 3 again on the same commit. When it finishes, fetch the new SBOM and compare the two package lists:

{% raw %}
```bash
digests=$(oc get pipelinerun -n clavis --sort-by=.metadata.creationTimestamp \
  -o jsonpath='{range .items[?(@.status.conditions[0].reason=="Succeeded")]}{.status.results[?(@.name=="IMAGE_DIGEST")].value}{"\n"}{end}' | tail -2)
echo "$digests"
printf '%s\n' "$digests" | while read -r d; do
  oras pull "${o[@]}" -o "$work/${d#sha256:}" "$reg/clavis/clavis-java:sha256-${d#sha256:}.sbom" >/dev/null
done
set -- $(printf '%s\n' "$digests" | sed 's/^sha256://')
q='[.packages[] | select(.primaryPackagePurpose != "CONTAINER") | "\(.name) \(.versionInfo)"] | sort | .[]'
diff <(jq -r "$q" "$work/$1/sbom.spdx.json") <(jq -r "$q" "$work/$2/sbom.spdx.json") && echo "same packages"
```
{% endraw %}

Expected output (digests differ):

```text
sha256:9657d268529bbd414b65745e1bdcbbdcacdca6500b732883041fff48a7e31ee6
sha256:f4443d5aa5651c622a33de54c87d9ced331737716998a23f05bc60d3f0b6a630
same packages
```

The two builds hold the same packages at the same versions and still have different digests, because the build is not bit-for-bit reproducible. (If Red Hat ships errata between the two runs, the `microdnf upgrade` in the Containerfile also changes package versions, and `diff` lists them.) That is why the SBOM, the scan and the signature are each tied to a digest and never to the commit or a tag: the commit tag in Figure 7.1 now points at the newer build.

## Checkpoint

The SBOM's entry for the image carries the gated digest:

{% raw %}
```bash
jq -r '.packages[] | select(.primaryPackagePurpose=="CONTAINER") | .versionInfo' "$f"
echo "$digest"
rm -rf -- "$work"
```
{% endraw %}

Expected output: the same `sha256:` digest twice. The last command removes the CA, the registry login and the downloaded SBOMs; if you close the shell first, the `trap` does it. Next, [The scan gate]({{ '/docs/scan-gate/' | relative_url }}) decides whether an image with these packages may continue.

## For deeper coverage

- The SPDX 2.3 specification (spdx.dev), for the document model behind `spdx-json`.
- The OCI Image and Distribution specifications, for artifact manifests, the `subject` field and the referrers API.
- The Syft documentation (github.com/anchore/syft), for supported sources and catalogers.
- The ORAS documentation (oras.land), for `push`, `pull` and `manifest fetch`.
- The package URL specification (github.com/package-url/purl-spec).
