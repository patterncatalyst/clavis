---
title: "Lightwell and clavis"
description: "What Lightwell remediated dependencies are, where they enter the clavis remediation loop, and the integration design end to end: find the remediated build, move the pin in each lane, verify provenance, retest through the gates, and redeploy by digest."
duration: 45 minutes
order: 20
number: A
part: "Appendices"
label: "Appendix"
kind: concept
permalink: /docs/lightwell/
---

## Learning objectives

By the end of this appendix you can:

- Say what Lightwell supplies and which decision in the remediation loop it changes
- Choose between the Validated, Remediated and Predisclosure repositories, and read a `.rhlw` version suffix
- Describe the two Lightwell credentials, what each one reaches, and where each one lives in a clavis deployment
- Walk a remediated dependency through both lanes: find it, move the pin, check provenance, retest, redeploy
- Explain why clavis checks two independent signatures, one on the dependency and one on the image

## The Lightwell process at a glance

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
sign, admit, deliver) runs unchanged on a coordinate that previously had no fix.

This appendix is the integration design. The clavis steps it names are the
ones the earlier modules run on the cluster. The Lightwell steps follow the
Red Hat Lightwell Network documentation, and the configuration shown here has not been run against the Lightwell
repositories in this tutorial. Treat every snippet as the shape of the change,
and confirm each one in your own environment before relying on it.

## What Lightwell is

Lightwell is the Red Hat and IBM initiative
that maintains third-party application dependencies: libraries, frameworks,
build tools, and the transitive dependencies those pull in. Its output is
security-only fixes on the release lines teams already run, published as
signed artifacts with SLSA build provenance in each ecosystem's native
repository format.

Each fix ships with an advisory. The OSV record's `fixed` event names the
exact remediated version, and an OpenVEX document marks the upstream
coordinate affected and the remediated coordinate fixed, by package URL.

## Where it fits in the flow

{% include excalidraw.html file="lightwell-loop-branch" alt="A CVE is reported on a shipped package. A decision asks whether it is fixed upstream on a line you can take. Yes leads to Renovate bumping to the upstream fix; no, drawn in amber, leads to pinning the Lightwell remediated build. Both branches join the same path: build, gate, sign, deliver." caption="Figure A.2: Lightwell is the no branch of one decision; everything after it is the same path" %}

Lightwell changes one decision. When the scanner reports a CVE on a package a
lane ships, the first question is whether upstream has a fix on a line you can
take. If it has, Renovate proposes the bump and nothing about this appendix
applies. If it has not, the remediated build is the fix, and from the pin
onward the pass follows the same path as any other change.

| Loop step | Without Lightwell | With a Lightwell remediated build |
|---|---|---|
| Finding | RHACS reports the CVE on the running digest | Same |
| Choose the fix | Upstream version from Renovate | `.rhlw` version on the shipped line, confirmed by the advisory |
| Source change | Version bump in `pom.xml` or `pyproject.toml` | Explicit pin to the `.rhlw` version, plus the Lightwell repository |
| Inputs | Maven Central, the curated PyPI mirror | Same, plus the Remediated repository; the Python wheel crosses the transfer gate like any other |
| Provenance | Hashes in `uv.lock`, digest pins | Same, plus the Lightwell SLSA provenance check on the artifact |
| Build, SBOM, gate | Lane pipeline | Same pipeline; the SBOM names the `.rhlw` version |
| Sign, admit | Chains signs, RHACS admits the signer | Same |
| Deliver, observe | New digest through GitOps; re-scan the running digest | Same |

## Repositories and version suffixes

{% include excalidraw.html file="lightwell-repo-tiers" alt="Three repositories per ecosystem. Validated holds upstream versions rebuilt, for example 5.3.17. Next to it, Remediated holds backported fixes on the same line, for example 5.3.17.rhlw-00001. Predisclosure holds fixes not yet public, for example 5.3.17.rhlw-00001-n0001, and its fixes are promoted to Remediated. A later fix on the same line becomes 5.3.17.rhlw-00002." caption="Figure A.3: Three repositories per ecosystem, and the suffix that marks a remediated build" %}

A Lightwell membership gives three repositories per ecosystem:

- **Validated** serves upstream versions rebuilt by Red Hat, for dependencies
  that need verified builds but no security patch yet.
- **Remediated** serves backported security fixes for the exact versions you
  already run. This is the repository this appendix uses.
- **Predisclosure** serves fixes for vulnerabilities not yet publicly disclosed
  or accepted upstream. As fixes are disclosed they are promoted to Remediated.
  The documentation notes that this repository is not part of every membership.

A remediated version keeps the upstream version and appends a counter:
`5.3.17.rhlw-00001` is the first Lightwell build with security patches on
`5.3.17`, and the next fix on that version is `5.3.17.rhlw-00002`. A
Predisclosure build extends the Remediated version again, as in
`5.3.17.rhlw-00001-n0001`. The example used through this appendix is
`org.apache.commons:commons-lang3:3.14.0.rhlw-00001`. Python packages follow
Python's version rules, so read the exact remediated version from the index
listing before you pin it.

## Access and credentials

{% include excalidraw.html file="lightwell-access-model" alt="Two rows. Build tools use a registry service account: a username in the form number pipe name and a token, held in a cluster Secret created from the operator's shell, sent as basic auth to the Maven and Python repositories on packages.redhat.com. Automation uses a Hybrid Console service account: a client ID and secret in a group with the Repositories viewer role, exchanged at sso.redhat.com with client_credentials for a token of about 15 minutes, sent as a bearer to the console.redhat.com Lightwell API." caption="Figure A.4: Two credentials: one for the repositories, one for the API" %}

Lightwell uses two separate credentials, and it helps to keep them apart:

- **A registry service account** authenticates build tools to the repositories
  on `packages.redhat.com`. Its username has the form `<number>|<name>`, and
  the whole string, including the number and the pipe, is the username. The
  token is the password, sent as HTTP basic auth.
- **A Hybrid Console service account** authenticates automation to the
  Lightwell API on `console.redhat.com`. It must belong to a User Access group
  with the Repositories viewer role. Its client ID and secret are exchanged at
  `sso.redhat.com` with the `client_credentials` grant for a bearer token that
  expires after about 15 minutes, so request it just before use.

The builds need only the first. The second is for finding candidates and
reading advisories in bulk, and the repository listings can stand in for it.

The Lightwell documentation configures `pip` and `uv` with a `~/.netrc` file.
clavis keeps credentials off disk instead. The values stay in a secret store,
reach the cluster as Secrets created from the operator's own shell, and reach
the build as a secret mount or environment variables. None of them belongs in
a repository, a pipeline parameter, a log, or an image layer.

Creating the Secret is where a token most often leaks. `--from-literal` puts the
value on the command line, where the process list and the shell history can
see it. Feed each value from the secret store through a file descriptor
instead, so it never appears as an argument and never touches disk:

```sh
oc create secret generic lightwell-registry -n clavis \
  --from-file=lightwell_username=<(secret-store-get lightwell username) \
  --from-file=lightwell_token=<(secret-store-get lightwell token)
```

`secret-store-get` stands for your secret store's CLI; the `<( )` process
substitution hands `oc` a pipe, so the value never touches disk. `--from-file`
stores the bytes exactly as read, so the CLI must print the value without a
trailing newline: a stray newline in the username or token breaks basic auth
on every request.

## Finding the candidate

{% include excalidraw.html file="lightwell-find-candidate" alt="Shipped versions from uv.lock and mvn dependency:list feed two lookups: the repository listing (the Python simple index and maven-metadata.xml) and the Lightwell API (package_versions, resolves_cve_id). Both lead to a candidate on the shipped line, for example 2.21.8 to 2.21.8.rhlw-00001, and the advisory confirms the CVE with its OSV fixed event and OpenVEX statement." caption="Figure A.5: Compare what the lanes ship with what the Remediated repository holds" %}

Start from the resolved versions the lanes ship:

- **Python lane:** every `[[package]]` name and version in `uv.lock`.
- **Java lane:** the resolved runtime list from
  `mvn dependency:list -DincludeScope=runtime`. Most versions come from the
  Quarkus BOM, so the list, not `pom.xml`, is the truth.

Then look each package up in the Remediated repository. Two routes work:

- **The repository listing**, with the registry credential: the per-artifact
  `maven-metadata.xml` for Maven, and the package page of the simple index
  for Python.
- **The Lightwell API**, with the console credential:
  `GET /api/content-sources/v1/lightwell/package_versions` filtered by
  `ecosystem`, `name` and `security_level=remediated`, or by
  `resolves_cve_id` to start from the CVE. `/lightwell/advisories` returns
  each advisory's `fixed_versions`.

A candidate is a remediated version that starts with the shipped version, so
`2.21.8.rhlw-00001` for a shipped `2.21.8`. Match on the whole version:
`2.21.80.rhlw-00001` is a different line. Before pinning, read the advisory and
confirm that its `fixed` event names the candidate and that the CVE is the one
RHACS reported.

## Moving the pin: Java lane

{% include excalidraw.html file="lightwell-java-pin" alt="Left, clavis-java source: an explicit pom.xml dependencyManagement entry pins the library at its .rhlw version, the Quarkus BOM import still sets every other version, and settings.xml adds the Remediated repository with credentials from environment variables. Right, the build pod: a RUN step with a secret mount keeps credentials out of every layer, Maven resolves everything else from Maven Central and the .rhlw jar from the Lightwell Remediated repository, and mvn package produces an image carrying the remediated jar." caption="Figure A.6: One explicit version, one extra repository, credentials only at build time" %}

The Java lane gets most versions from the Quarkus BOM. An explicit entry in the
project's own `dependencyManagement` overrides the version an imported BOM
sets, so the pin moves one library and leaves the rest of the BOM alone:

```xml
<dependencyManagement>
  <dependencies>
    <dependency>                                  <!-- #A -->
      <groupId>org.apache.commons</groupId>
      <artifactId>commons-lang3</artifactId>
      <version>3.14.0.rhlw-00001</version>
    </dependency>
    <dependency>                                  <!-- #B -->
      <groupId>${quarkus.platform.group-id}</groupId>
      <artifactId>${quarkus.platform.artifact-id}</artifactId>
      <version>${quarkus.platform.version}</version>
      <type>pom</type>
      <scope>import</scope>
    </dependency>
  </dependencies>
</dependencyManagement>
```

- **#A** The remediated coordinate, the example used through this appendix. It wins over
  the BOM for this one artifact.
- **#B** The existing BOM import, unchanged.

Maven only resolves `3.14.0.rhlw-00001` if it can reach the Remediated
repository. The build's `settings.xml` adds it next to Maven Central and takes
the credential from the environment:

```xml
<settings>
  <servers>
    <server>
      <id>lightwell-remediated</id>               <!-- #A -->
      <username>${env.LIGHTWELL_USERNAME}</username>
      <password>${env.LIGHTWELL_TOKEN}</password>
    </server>
  </servers>
  <profiles>
    <profile>
      <id>lightwell-remediated</id>
      <repositories>
        <repository>
          <id>lightwell-remediated</id>           <!-- #A -->
          <url>https://packages.redhat.com/lightwell/java/remediated/</url>
          <releases><enabled>true</enabled></releases>
          <snapshots><enabled>false</enabled></snapshots>
        </repository>
      </repositories>
    </profile>
  </profiles>
  <activeProfiles>
    <activeProfile>lightwell-remediated</activeProfile>
  </activeProfiles>
</settings>
```

- **#A** The server `id` must equal the repository `id`; that is how Maven pairs
  the credential with the URL.

The clavis-java image builds inside its Containerfile, so the credential has to
reach the `mvn package` step without landing in a layer. Two changes carry it
there:

- **The build strategy.** The Shipwright `ClusterBuildStrategy` gains a
  `secret` volume backed by the `lightwell-registry` Secret, and its
  `buildah build` call gains one `--secret id=...,src=...` flag per key. The
  current clavis strategy has neither.
- **The Containerfile.** The build stage copies `settings.xml`, which holds only
  the `${env.*}` references shown above, and mounts each secret for the one
  `RUN` step that needs it:

```dockerfile
COPY --chown=185:0 settings.xml /build/settings.xml
RUN --mount=type=secret,id=lightwell_username,uid=185 \
    --mount=type=secret,id=lightwell_token,uid=185 \
    LIGHTWELL_USERNAME="$(cat /run/secrets/lightwell_username)" \
    LIGHTWELL_TOKEN="$(cat /run/secrets/lightwell_token)" \
    mvn -B -ntp -s /build/settings.xml package -DskipTests
```

- One file per value, read with `$(cat ...)`, so the `|` in the username is
  never parsed by the shell. `uid=185` makes the files readable by the build
  stage's non-root user.
- The variables exist only for the `mvn` process and its children. Any Maven
  plugin in that tree can read them, so keep the plugin set pinned and small,
  and never run this step with `mvn -X` or `set -x`, which print the
  environment into the build log.
- `-DskipTests` keeps test code out of the step that holds the credential; the
  tests move to their own pipeline step. This is a change to the build stage in
  the Quarkus image module, which runs plain `mvn -B -ntp package` today, so
  add the test step in the same change.

Without the repository the build fails on an unresolvable version. That failure
is the quickest proof that the pin is real and the credential is the only way
the jar arrives.

The Java lane is the connected lane, so this build runs on the low side, the
only place `packages.redhat.com` is reachable. The remediated jar reaches the
high side only inside the signed image, which crosses like any other image.

## Moving the pin: Python lane

{% include excalidraw.html file="lightwell-python-pin" alt="Low side: pin or override the package from the Lightwell index in pyproject.toml, run uv lock to record the remediated file hashes, download the hashed files, check their PEP 740 provenance against the RELEASE3 key, and bundle them with SHA256SUMS and a detached signature. An amber arrow carries the bundle to the high side: the transfer gate checks the signature and every checksum, the internal PyPI mirror serves the files, and uv pip install runs with --no-index and --require-hashes." caption="Figure A.7: The remediated wheel is curated on the low side and crosses the gate like every other input" %}

The Python lane changes on the low side, where the network is. `uv` can pin a
single package to a named index while everything else keeps resolving from
the usual one:

```toml
[project]
dependencies = [
    "httpx==<remediated version from the index>",       # A
]

[[tool.uv.index]]
name = "lightwell-remediated"                           # B
url = "https://packages.redhat.com/lightwell/python/remediated/simple"
explicit = true

[tool.uv.sources]
httpx = { index = "lightwell-remediated" }              # C
```

- **A** The exact remediated version, read from the index listing. `httpx` is
  a direct dependency of the lane. For a transitive one, such as `starlette`
  under FastAPI, the pin goes in `[tool.uv] override-dependencies` instead;
  confirm with `uv lock` that the resolved file comes from the Lightwell index
  before relying on the source entry for an override.
- **B** `explicit = true` stops `uv` from looking in this index for any package
  that does not name it.
- **C** Only this package resolves from Lightwell.

`uv` reads the index credential from `UV_INDEX_LIGHTWELL_REMEDIATED_USERNAME`
and `UV_INDEX_LIGHTWELL_REMEDIATED_PASSWORD`, so no `.netrc` is needed.
`uv lock` then records the remediated file's hash, and the curation step,
which already runs on the low side with network access, downloads exactly the
hashed files `uv.lock` names, using the same variables. From there the remediated
wheel is an ordinary input: it goes into the bundle with `SHA256SUMS` and a
detached signature, the transfer gate checks the signature and every checksum,
and the high side installs it from the verified bundle with `--no-index
--require-hashes`. The Python high side never talks to Lightwell and never
holds the credential.

The lock is the control. `uv.lock` records the index URL and hash of every
file, and CI should run `uv lock --check` so a refreshed lock cannot quietly
resolve a same-named package from PyPI. That check resolves against the
Lightwell index, so it runs on the low side with the `UV_INDEX_*` credentials,
in the same place the lock was made. On the Maven side the control is the
exact `.rhlw` version, and it covers only that coordinate. Maven consults every
declared repository for every artifact, so any other dependency whose exact
version exists in both repositories can resolve from either. Maven's remote
repository filtering (the resolver's groupId and prefix filters, available
since Maven 3.9) can restrict which artifacts that repository may supply.

## Checking provenance

{% include excalidraw.html file="lightwell-provenance" alt="Two rows. Java: the artifact jar and its provenance.sigstore.json bundle are checked against the PNC Provenance Signing Key 1 public key with cosign verify-blob-attestation, which confirms the SLSA provenance and the subject digest. Python: the wheel and its PEP 740 provenance from the Pulp Integrity API are mapped to a DSSE envelope and checked against the Red Hat RELEASE3 key with cosign verify-blob-attestation, which confirms the SLSA provenance and the wheel digest." caption="Figure A.8: Every remediated artifact carries SLSA provenance that cosign can check offline" %}

Hashes prove the file did not change after you locked it. Provenance proves who
built it. Lightwell publishes SLSA provenance for both ecosystems, and cosign
checks it against a public key. Once the files and the key are local, the
cosign step needs no network:

- **Java.** Download the jar and the matching
  `<artifactId>-<version>.provenance.sigstore.json` bundle from the same Maven
  coordinate directory, then check them against the PNC Provenance Signing
  Key 1 public key that the documentation publishes:

  ```sh
  cosign verify-blob-attestation --type https://slsa.dev/provenance/v1 \
    --key pnc-provenance-signing-key-1.pub \
    --bundle commons-lang3-3.14.0.rhlw-00001.provenance.sigstore.json \
    commons-lang3-3.14.0.rhlw-00001.jar
  ```

- **Python.** Fetch the wheel's PEP 740 provenance from the Pulp Integrity API,
  map its envelope to a DSSE document, and check it against the Red Hat
  RELEASE3 key with `cosign verify-blob-attestation --insecure-ignore-tlog`.
  The Lightwell documentation gives the full sequence.

In clavis the Python check belongs in the low-side curation step, before the
bundle is signed, so a wheel without valid provenance never reaches the gate;
fetching the provenance from the Pulp Integrity API needs the network and the
credential, which only the low side has. The Java check can run as a pipeline
step after dependency resolution.

Be exact about what the check proves. cosign confirms that the provenance was
signed by the key you supplied and that its subject digest matches the
artifact. It does not judge the builder or source the provenance names; that
needs a policy check on the statement's contents. The public keys are the trust
root, so:

- Record each key's fingerprint from two independent Red Hat sources before
  first use.
- Keep the keys in the repository that runs the checks, behind required review
  for any change.
- `--insecure-ignore-tlog` skips the transparency log, so the check carries no
  revocation or timestamp evidence. A key rotation or revocation reaches you
  only through Red Hat's announcements, so watch them.

## Retest

{% include excalidraw.html file="lightwell-retest" alt="The lane pipeline, unchanged: unit and contract tests, build by commit, an SBOM that shows the .rhlw version, the RHACS scan gate, then emit-image and Chains signing on pass. A failed test stops the run so the pin is fixed and the run repeated. A gate failure, drawn in amber, leads to the question whether the finding is still flagged on the upstream line, answered by an exception with an approver, an expiry and an advisory reference, after which the gate is run again." caption="Figure A.9: The pin goes through the same pipeline; the only new branch is a scanner that still keys on the upstream line" %}

The pin change is a commit like any other, so it runs the lane pipeline
unchanged:

1. **Tests.** A backport is scoped to the security fix, but the tests still
   prove that the application behaves the same on the remediated build.
2. **Build and SBOM.** The SBOM is where you confirm that the suffixed version
   shipped in place of the upstream build it replaces.
3. **Scan gate.** RHACS evaluates the image as usual.
4. **Sign.** Only a run that reaches emit-image is signed by Chains.

The open question is the scan gate. RHACS matches components against its own
vulnerability data. Red Hat's Lightwell workshop states that ACS policy
evaluation is separate from the advisory, and that loading an advisory into Trusted Profile Analyzer
does not guarantee ACS recognizes it. If Scanner V4 keys the finding on the
upstream `3.14.0` line, it can still report the CVE against `3.14.0.rhlw-00001`,
and the clavis gate breaks the build on a fixed component. Whether Scanner V4
behaves that way is unconfirmed; check it on your own deployment.

If it does, record an exception and leave the gate as strict as it is. RHACS
vulnerability exception management records a deferral or false-positive
request with a scope, an expiry and an approver. Scope it to the one CVE on the
one component in the one image; an exception for every image that carries the
component would hide a later, real vulnerability. Cite the Lightwell advisory
in the request, and confirm that the build-stage gate honours an approved
exception before you rely on it.

## Redeploy

{% include excalidraw.html file="lightwell-redeploy" alt="The signed digest from the lane run goes into a pull request to clavis-gitops with the new digest, passes admission against the trusted signer, and Argo CD syncs it with a Rollouts canary. On promote, the running digest is re-scanned and the finding is gone, which closes the loop for this CVE with the SBOM, scan, signature and commit as evidence. If the canary fails analysis, drawn in amber, Rollouts aborts and the old digest stays." caption="Figure A.10: Delivery does not know the fix came from Lightwell; it moves a digest" %}

Delivery is unchanged. It moves image digests and never looks at dependency
versions:

1. The signed digest from the lane run goes into a pull request against
   `clavis-gitops`.
2. Admission checks the trusted signer, exactly as for any other image.
3. Argo CD syncs the change and Argo Rollouts runs the canary, which pauses
   for a decision. An abort leaves the previous digest serving, and reverting
   the commit returns git to it.
4. After promotion, RHACS re-scans the running digest. The loop closes for this
   CVE when the finding is gone from the running image, with the SBOM, the scan
   result, the signature and the commit as evidence.

[Deliver with Argo CD and Rollouts]({{ '/docs/deliver-with-argo/' | relative_url }})
walks steps 1 to 3 on the cluster; the re-scan in step 4 is still being written.

## Keeping the pin current

{% include excalidraw.html file="lightwell-renovate" alt="A pin at 5.3.39.rhlw-00001. Renovate sees 5.3.39.rhlw-00002 and opens a pull request that runs the same lane pipeline, gate and delivery. When an upstream line you can now take ships the fix, the pin moves off the suffix in a reviewed change, never to a lower upstream version." caption="Figure A.11: A remediated pin is a version like any other, with two rules" %}

A remediated pin needs the same maintenance as any other version:

- **Newer fixes on the same line.** Lightwell publishes `rhlw-00002` after
  `rhlw-00001`. Renovate can detect the newer suffixed version and open a pull
  request, which runs the same pipeline and delivery. The Lightwell
  documentation covers the Renovate configuration.
- **Leaving the suffix.** When an upstream release you can take ships the fix,
  move to it in a reviewed pull request. A rule should stop automation
  from replacing the suffixed build with an upstream version on the same line
  that does not contain the fix.

Both rules are still to be written for clavis; the `renovate.json` in each lane
repository has neither yet, so until they exist, review every Renovate pull
request that touches a suffixed version by hand. Renovate needs the registry
credential to see the Remediated repository. Give it through a `hostRules`
entry on a low-side Renovate run only, never in the repository's
`renovate.json`.

## Do you need Nexus or Artifactory?

No. The Lightwell documentation covers putting Nexus or Artifactory in front
of the repositories, but the build tools also talk to the repositories directly. Maven reads from more than
one repository natively, and the Python lane already carries its own inputs:
the signed transfer bundle, which holds every hashed wheel the lock names. A repository manager helps in
production, where it holds the credential in one place, caches artifacts and
gives every build one endpoint. The documentation recommends one for
JavaScript applications that mix Lightwell and npm packages, to merge their
metadata; clavis has no JavaScript lane.

## Two signatures, two trust models

{% include excalidraw.html file="signing-trust-roots" alt="Two rows. Keyless: a Kubernetes service account identity gets a short-lived Fulcio certificate logged in Rekor, the signature and attestation go to the registry, and Conforma checks policy. Key-based: a long-lived x509 key in a Secret in openshift-pipelines, Tekton Chains signs with the transparency log off, the signature and attestation go to the registry, and RHACS checks the trusted signer at admission." caption="Figure A.12: Keyless signing for a connected target and key-based signing in clavis" %}

A remediated build arrives with Red Hat's signature on its provenance, and the
image clavis builds from it carries the clavis Chains signature. The two are
independent. Lightwell's provenance signature covers the dependency Red Hat
built; the Chains signature covers the image the lane built from it. A
remediated dependency is checked against the first, and the image that carries
it is admitted on the second.

clavis signs with a key. The x509 key lives in a Secret the pipeline service
account cannot read, Chains signs with the transparency log disabled, and RHACS
checks the signer when a Deployment is created. That suits an air gap, where
there is no certificate authority or transparency log to reach, at the cost of
key custody and rotation.

A connected target can sign keyless instead. The build's service account
identity earns a short-lived certificate from Fulcio, the signature is recorded
in the Rekor transparency log, and Conforma (the `ec` CLI) checks the policy.
Nothing long-lived needs guarding, but the verifier must reach the certificate
authority's trust root and the log.

## Implementation checklist

Before the first remediated pin lands, the deployment needs:

- **Membership and tier.** A Lightwell Network membership that covers the
  Remediated repository for Maven and Python.
- **Credentials.** A registry service account for the builds, and optionally a
  Hybrid Console service account in a group with the Repositories viewer role
  for the API. Both stored in the secret store.
- **Secrets on the cluster.** Created from the operator's own shell, without
  `--from-literal`, in the low-side build namespace only; never in
  `clavis-gitops`, never on the high side.
- **Egress.** Low-side build pods allowed to reach `packages.redhat.com`; the
  high side unchanged.
- **Build changes.** The Java build strategy gains a secret volume and
  `--secret` flags, and the Containerfile mounts them for the `mvn` step only;
  the Python curation step sets the `uv` index variables; CI runs
  `uv lock --check`.
- **Provenance keys.** The PNC Provenance Signing Key 1 and the Red Hat
  RELEASE3 public key, fingerprints confirmed from two sources, kept behind
  required review in the repository that runs the checks.
- **Scanner policy.** A documented exception path in RHACS for a finding that
  still keys on the upstream line: one CVE, one component, one image, with an
  approver, an expiry and the advisory reference.
- **Renovate.** Rules for newer suffixed versions and for leaving the suffix,
  and the credential in a low-side `hostRules` entry only.

## When to use which

- **Upstream has a fix on a line you can take:** Renovate and the plain clavis
  loop. No remediated build is needed.
- **The fix exists only on a line you cannot take:** a Lightwell remediated
  build, pinned like any other version and pushed through the same gates.
- **The target is connected and you want no long-lived keys:** keyless signing
  with Trusted Artifact Signer and Conforma.
- **The target is air-gapped:** key-based signing with the log off, as clavis
  does, with the public key carried to the high side.

The two compose. Lightwell decides what goes into the build. clavis decides
whether the result is allowed to run.

## What you learned

- Lightwell publishes security-only backports on the release line you already
  run, with an `.rhlw` version suffix and an OSV and OpenVEX advisory.
- It changes one decision in the loop; from the pin onward the pass follows
  the same build, gate, sign and deliver path.
- The builds need only the registry credential; the API credential is for
  finding candidates, and neither belongs on disk or in a repository.
- The Java pin is one explicit `dependencyManagement` entry plus a repository;
  the Python pin is one index-pinned package that crosses the transfer gate.
- Lightwell's SLSA provenance is checked with cosign against published keys,
  and the scan gate is the step to watch, because RHACS may not recognize the
  Lightwell advisory, and that is unconfirmed.

## Comparing clavis with the Lightwell workshop

You do not need the Lightwell workshop to follow this appendix. If you have
run Red Hat's public Lightwell supply-chain workshop, this section maps it onto
clavis. The workshop walks one Java application through seven tracks on
OpenShift. Most tracks have a clavis counterpart; the table names the module
that covers the same ground and what differs.

| Workshop track | What it does | clavis counterpart | What differs |
|---|---|---|---|
| 1. Verified base-image mirror | Verifies the published Hummingbird index, mirrors it with `oc-mirror`, re-verifies the internal digest | [Project Hummingbird: a smaller runtime base]({{ '/docs/hummingbird/' | relative_url }}) | clavis builds on UBI 10 and treats Hummingbird as a FIPS-conditional option |
| 2. Dependency selection | Points Maven at an in-cluster Nexus proxy and pins the `.rhlw` coordinate from the OSV record | [Check the pins]({{ '/docs/check-the-pins/' | relative_url }}) | The clavis Java lane resolves from public Maven repositories; there is no proxy |
| 3. Golden-path source | Records the base digest and library versions in a Gitea repository; merges a Renovate pull request | [Build the Quarkus image]({{ '/docs/build-the-quarkus-image/' | relative_url }}) | Both use Renovate; the workshop runs it live, clavis ships the configuration |
| 4. Hermetic build | Forbid-list for public fetches, prefetched dependencies, an egress NetworkPolicy on the build pod, a CycloneDX SBOM | [Building with no network]({{ '/docs/transfer-gate-and-offline-build/' | relative_url }}), [SBOM with Syft]({{ '/docs/generate-the-sbom/' | relative_url }}) | clavis makes only the Python lane hermetic: every input arrives in a signed bundle and RUN steps have no network. The Java lane writes SPDX SBOMs and the Python lane CycloneDX |
| 5. Signing and policy | Keyless signing with Trusted Artifact Signer, a Conforma policy check, then a key-based variant for disconnected verification | [Sign with Tekton Chains]({{ '/docs/sign-with-chains/' | relative_url }}), [Enforce signed-only admission]({{ '/docs/signed-only-admission/' | relative_url }}) | clavis signs with a key only, and RHACS enforces the signer at admission |
| 6. GitOps promotion | Argo CD deploys the signed digest to stage, then promotes the same digest to production, with the signature verified at admission | Argo CD delivery by digest | Same pattern; clavis adds Argo Rollouts |
| 7. Compliance evidence | Stores SBOMs and the OSV advisory in Trusted Profile Analyzer; reads the OpenVEX statement and ACS results | [The scan gate]({{ '/docs/scan-gate/' | relative_url }}), [The productized path: RHTAP and Konflux]({{ '/docs/productized-path/' | relative_url }}) | clavis keeps evidence as referrer tags in the registry and has no VEX step |

Two pieces inside those tracks matter most for Lightwell, and clavis has
neither yet: choosing the remediated coordinate from the OSV record in track 2,
and reading the OpenVEX statement in track 7. The first is the step this
appendix designs.

The workshop signs keyless by default, and its track 5 also shows the
key-based approach with `cosign sign --key ... --tlog-upload=false`, verified
against a public key alone. Its cluster stays connected during that step, so
it shows the mechanism rather than a disconnected run; the clavis Python lane
and its transfer gate exercise the disconnected side.

### Where clavis goes further

{% include excalidraw.html file="lightwell-beyond-workshop" alt="Three columns. Workshop only: keyless signing with Trusted Artifact Signer and Rekor, a Conforma policy check, Trusted Profile Analyzer evidence, a verified base-image mirror, and a hermetic Java build. Both: pinned dependencies, an SBOM per image, a signed image by digest, Renovate configuration, and Argo CD by digest. clavis adds: an air-gapped Python lane behind a signed transfer gate, FIPS constraints, a scan gate that fails the build, RHACS at admission with a guarded break-glass, offline vulnerability data, and a loop designed to close on the running digest." caption="Figure A.13: What the workshop covers, what both cover, and what clavis adds" %}

The workshop proves the supply chain on one connected cluster. clavis carries
the same ideas into the environments that make remediation hard: a FIPS
cluster and an air gap.

- **An air-gapped second lane.** The Python lane builds on the high side with
  no network. Every input is collected on the low side into one signed bundle,
  the transfer gate verifies the whole bundle before anything is unpacked, and
  the build's RUN steps run with no network at all. See
  [Building with no network]({{ '/docs/transfer-gate-and-offline-build/' | relative_url }}).
- **FIPS constraints in the build.** Images build from UBI, crypto wheels
  compile against the system OpenSSL, application code avoids non-approved
  hashing for security, and the Java runtime drops the TLS group that breaks a
  FIPS handshake. The site separates what OpenShift Local proves from what
  needs a FIPS cluster. See
  [FIPS: provable and deferred]({{ '/docs/fips-provable-and-deferred/' | relative_url }}).
- **A scan gate that stops the build.** `roxctl image check` runs in the
  pipeline before signing, and a failing image is never signed. See
  [The scan gate]({{ '/docs/scan-gate/' | relative_url }}).
- **RHACS at admission, with a guarded break-glass.** Both projects check the
  signature at admission. clavis does it with RHACS against its own key-based
  signer, and a ValidatingAdmissionPolicy limits the break-glass annotation to
  release administrators. See
  [Enforce signed-only admission]({{ '/docs/signed-only-admission/' | relative_url }}).
- **Vulnerability data without a network.** The RHACS scanner database is
  downloaded as a bundle, checked against its checksum and loaded into
  Central, with `roxctl` matching the Central version. See
  [Bootstrap the platform]({{ '/docs/bootstrap-the-platform/' | relative_url }}).
- **A loop that closes on what runs.** In the clavis design, a finding closes
  when the running digest is re-scanned clean. The post-delivery re-scan is
  still being built. See [The remediation loop]({{ '/docs/the-remediation-loop/' | relative_url }}).

### How the two differ

| | Lightwell workshop | clavis |
|---|---|---|
| Goal | Teach the Red Hat supply-chain products end to end | A reference loop for FIPS and air-gapped clusters |
| Applications | One Java application | A Java lane and an air-gapped Python lane |
| Network | Connected cluster | Connected low side, disconnected high side |
| Signing | Keyless by default, key-based shown | Key-based only, transparency log off |
| Policy | Conforma in the pipeline; signature checked at admission | RHACS scan gate in the pipeline; RHACS checks the key-based signer at admission |
| Evidence | Trusted Profile Analyzer, with OSV and OpenVEX | SBOM and signatures as referrer tags in the registry |
| SBOM format | CycloneDX | SPDX in the Java lane, CycloneDX in the Python lane |
| Dependencies | In-cluster Nexus proxy | Maven reads repositories directly; Python reads the signed transfer bundle |

The workshop covers ground clavis leaves out, among it keyless signing,
Conforma policy, Trusted Profile Analyzer with a VEX step, a verified
base-image mirror, and a hermetic Java build. Where you need those,
follow the workshop, or see
[The productized path: RHTAP and Konflux]({{ '/docs/productized-path/' | relative_url }}).

## For deeper coverage

- The Lightwell Software Supply Chain Security workshop:
  <https://rhpds.github.io/lightwell-tssc-workshop/modules/index.html>
- Red Hat Lightwell Network documentation, API access:
  <https://docs.redhat.com/en/documentation/lightwell_network/current/get_started-lightwell_network_api_access>
- Red Hat Lightwell Network documentation, repositories and version suffixes:
  <https://docs.redhat.com/en/documentation/lightwell_network/current/discover-lightwell_network_repositories>
- Red Hat Lightwell Network documentation, provenance for Java artifacts and
  Python wheels:
  <https://docs.redhat.com/en/documentation/lightwell_network/current/configure-verify_provenance_in_the_lightwell_network>
- The `uv` documentation on package indexes and index authentication.
- The Apache Maven documentation on dependency management, BOM imports and
  `settings.xml`.
- The OpenVEX specification, the OSV schema, and the SLSA provenance
  specification.
- The sigstore documentation for Fulcio, Rekor, and keyless verification.
