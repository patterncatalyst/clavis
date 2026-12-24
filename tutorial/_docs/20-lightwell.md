---
title: "Lightwell and clavis"
description: "What Lightwell remediated dependencies are, how the Lightwell supply-chain workshop maps onto the clavis modules, where the two differ, and where Lightwell fits in the clavis remediation loop."
duration: 25 minutes
order: 20
number: A
part: "Appendices"
label: "Appendix"
kind: concept
permalink: /docs/lightwell/
---

## Learning objectives

By the end of this appendix you can:

- Say what Lightwell supplies and which step of the remediation loop it replaces
- Map each track of the Lightwell supply-chain workshop to the clavis module that covers the same ground
- Compare the two trust models: keyless signing with a transparency log, and a long-lived key with the log off
- Decide where a Lightwell remediated dependency enters the clavis lanes, and which clavis gate it has to pass

## Diagram

{% include excalidraw.html file="lightwell-fit" alt="Lightwell backports a fix onto the release line you run and publishes a remediated build with an .rhlw suffix plus an OSV and OpenVEX advisory. clavis pulls the build through an internal repository into the lane build, then the RHACS scan gate, Chains signing and admission. An amber arrow from the advisory to the scan gate asks whether the scanner reads it." caption="Figure A.1: Lightwell supplies the fixed input; clavis builds, gates, signs and admits it" %}

## Why this matters

The clavis loop assumes a fix exists upstream. Renovate proposes the newer
version, the lane rebuilds, the scan gate passes, and the loop closes. That
breaks down when the fixed version sits on a release line you cannot move to:
a major-version jump, a framework that pins the library, or a partner who has
certified one exact build. The finding stays open because nobody publishes a
fix for the version you run.

Lightwell addresses that gap. It does not replace the clavis pipeline. It
changes where the fixed input comes from, so the rest of the loop (build, gate,
sign, admit) runs unchanged on a coordinate that previously had no fix.

## What Lightwell is

The Lightwell workshop describes Lightwell as the Red Hat and IBM initiative
that maintains third-party application dependencies: libraries, frameworks,
build tools, and the transitive dependencies those pull in. Its output is
security-only fixes on the release lines teams already run.

A remediated build keeps the upstream version and adds a suffix. The workshop's
example is `org.apache.commons:commons-lang3:3.14.0.rhlw-00001`, a backport onto
the `3.14.0` line. Two repositories serve the artifacts. The Validated
repository holds the upstream versions as published, and the Remediated
repository holds the suffixed backports. Each fix ships with an advisory: an
OSV record whose `fixed` event names the exact remediated version, and an
OpenVEX document that marks the upstream coordinate affected and the suffixed
coordinate fixed, by package URL.

Access to the Lightwell Network API is documented in the Red Hat Lightwell
Network documentation (linked under For deeper coverage). It uses an account
credential that belongs in a secret store and in cluster Secrets created from
your own shell, never in a repository or a pipeline log.

## The workshop, track by track

The Lightwell supply-chain workshop walks one Java application through seven
tracks on OpenShift. Most tracks have a clavis counterpart. The table maps each
one to the module that covers the same ground, and names what differs.

| Workshop track | What it does | clavis counterpart | What differs |
|---|---|---|---|
| 1. Verified base-image mirror | Verifies the published Hummingbird index, mirrors it with `oc-mirror`, re-verifies the internal digest | [Project Hummingbird: a smaller runtime base]({{ '/docs/hummingbird/' | relative_url }}) | clavis builds on UBI 10 and treats Hummingbird as a FIPS-conditional option |
| 2. Dependency selection | Points Maven at an in-cluster Nexus proxy and pins the `.rhlw` coordinate from the OSV record | [Check the pins]({{ '/docs/check-the-pins/' | relative_url }}) | The clavis Java lane resolves from public Maven repositories; there is no proxy |
| 3. Golden-path source | Records the base digest and library versions in a Gitea repository; merges a Renovate pull request | [Build the Quarkus image]({{ '/docs/build-the-quarkus-image/' | relative_url }}) | Both use Renovate; the workshop runs it live, clavis ships the configuration |
| 4. Hermetic build | Forbid-list for public fetches, prefetched dependencies, an egress NetworkPolicy on the build pod, a CycloneDX SBOM | [Building with no network]({{ '/docs/transfer-gate-and-offline-build/' | relative_url }}), [SBOM with Syft]({{ '/docs/generate-the-sbom/' | relative_url }}) | clavis makes only the Python lane hermetic (`--no-index --require-hashes`); its SBOMs are SPDX |
| 5. Signing and policy | Keyless signing with Trusted Artifact Signer, a Conforma policy check, then a key-based variant for disconnected verification | [Sign with Tekton Chains]({{ '/docs/sign-with-chains/' | relative_url }}), [Enforce signed-only admission]({{ '/docs/signed-only-admission/' | relative_url }}) | clavis signs with a key only, and RHACS enforces the signer at admission |
| 6. GitOps promotion | Argo CD deploys the signed digest to stage, then promotes the same digest to production | Argo CD delivery by digest | Same pattern; clavis adds Argo Rollouts |
| 7. Compliance evidence | Stores SBOMs and the OSV advisory in Trusted Profile Analyzer; reads the OpenVEX statement and ACS results | [The scan gate]({{ '/docs/scan-gate/' | relative_url }}), [The productized path: RHTAP and Konflux]({{ '/docs/productized-path/' | relative_url }}) | clavis keeps evidence as referrer tags in the registry and has no VEX step |

Two pieces inside those tracks have no clavis equivalent: choosing the
remediated coordinate from the OSV record in track 2, and reading the OpenVEX
statement in track 7. Those two are where Lightwell adds something clavis
lacks.

## Two trust models

{% include excalidraw.html file="signing-trust-roots" alt="Two rows. Keyless: a Kubernetes service account identity gets a short-lived Fulcio certificate logged in Rekor, the signature and attestation go to the registry, and Conforma checks policy. Key-based: a long-lived x509 key in a Secret in openshift-pipelines, Tekton Chains signs with the transparency log off, the signature and attestation go to the registry, and RHACS checks the trusted signer at admission." caption="Figure A.2: Keyless signing in the workshop and key-based signing in clavis" %}

The workshop signs keyless by default. The build's service account identity
earns a short-lived certificate from Fulcio, the signature is recorded in the
Rekor transparency log, and Conforma (the `ec` CLI) checks the policy. Nothing
long-lived needs guarding, but the verifier must reach the certificate
authority's trust root and the log.

clavis signs with a key. The x509 key lives in a Secret the pipeline service
account cannot read, Chains signs with the transparency log disabled, and RHACS
checks the signer when a Deployment is created. That suits an air gap, where
there is no Fulcio and no Rekor, at the cost of key custody and rotation.

The workshop's track 5 also shows the key-based approach: it signs with
`cosign sign --key ... --tlog-upload=false` and verifies against a public key
alone. The workshop notes that its own cluster stayed connected during that
step, so it shows the mechanism rather than a real disconnected run. The
clavis Python lane and its transfer gate exercise the disconnected side.

## Where Lightwell fits in the clavis loop

A Lightwell remediated dependency enters clavis at the point where a version is
chosen.

- **Java lane.** The coordinate is a version change in `pom.xml`, the same edit
  Renovate makes today. The lane needs a repository that serves the Remediated
  artifacts: an internal proxy, as in the workshop, or a direct repository entry.
  The build, SBOM, gate, signing and admission steps do not change.
- **Python lane.** The remediated package has to be curated on the low side,
  hashed into the lockfile, and carried across the transfer gate with
  everything else. The high side installs it with `--no-index
  --require-hashes` like any other wheel.
- **SBOM.** The SBOM is where you confirm that the suffixed version shipped
  in place of the upstream build it replaces.

The open question is the scan gate. RHACS matches components against its own
vulnerability data. The workshop states that ACS policy evaluation is separate
from the advisory, and that loading an advisory into Trusted Profile Analyzer
does not guarantee ACS recognizes it. If Scanner V4 keys the finding on the
upstream `3.14.0` line, it can still report the CVE against `3.14.0.rhlw-00001`,
and the clavis gate breaks the build on a fixed component. Whether that happens
on this cluster, and how to record the exception if it does, is something only
a real run can settle.

## When to use which

- **Upstream has a fix on a line you can take:** Renovate and the plain clavis
  loop. No remediated build is needed.
- **The fix exists only on a line you cannot take:** a Lightwell remediated
  build, pinned like any other version and pushed through the same gates.
- **The target is connected and you want no long-lived keys:** keyless signing
  with Trusted Artifact Signer and Conforma, as the workshop does.
- **The target is air-gapped:** key-based signing with the log off, as clavis
  does, with the public key carried to the high side.

The two compose. Lightwell decides what goes into the build. clavis decides
whether the result is allowed to run.

## What you learned

- Lightwell publishes security-only backports on the release line you already
  run, with an `.rhlw` version suffix and an OSV and OpenVEX advisory.
- Every workshop track has a clavis counterpart; choosing the remediated
  coordinate and reading the VEX statement are what Lightwell adds.
- Keyless signing removes key custody and needs a reachable trust root; key-based
  signing suits an air gap and needs key rotation.
- A remediated coordinate enters clavis as a version pin, and the scan gate is
  the step to check, because the workshop notes that ACS does not consume the
  advisory.

## For deeper coverage

- The Lightwell Software Supply Chain Security workshop:
  <https://rhpds.github.io/lightwell-tssc-workshop/modules/index.html>
- Red Hat documentation, Lightwell Network API access:
  <https://docs.redhat.com/en/documentation/lightwell_network/current/get_started-lightwell_network_api_access>
- The OpenVEX specification, for the statement format the advisories use.
- The OSV schema, for how the `fixed` event names a remediated version.
- The sigstore documentation for Fulcio, Rekor, and keyless verification.
