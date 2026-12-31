---
title: "Bootstrap the platform"
description: "Install the pinned operators, build the pipeline tool images on the cluster, apply the high-side infrastructure, create the signing key and bring up RHACS offline, in the order each guard needs."
duration: 90 minutes, most of it waiting
order: 3
part: "Platform"
label: "Module"
kind: module
permalink: /docs/bootstrap-the-platform/
---

## Why this matters

Every pipeline module after this one assumes a cluster where the controls are already in place: operators at reviewed versions, tool images built from reviewed source, a high side that cannot reach the internet, a signing key the scanner trusts, and a scanner that works with no network. Order matters because each control has to exist before the thing it controls. An admission policy applied after the object it should have refused does nothing for that object, and a digest recorded after a pod started has no say over that pod. This module applies the controls in that order and ends with the three scripts that prove they hold.

{% include excalidraw.html file="platform-bootstrap-order" alt="Eight steps in two rows. First the guards and identities: the RHACS admission policy before the RHACS operator, the pinned operators, the build strategy and the tool record, and the release admins who may write it. Then what they guard: the tool images are built and their digests recorded, the infrastructure is rendered with those digests, the signing key and registry credentials are created, and StackRox comes up offline and trusts the public key. A checkpoint runs the three verify scripts." caption="Figure 3.1: The bring-up order; each step depends on the one before it" %}

## Learning objectives

- Install the three operators from pinned versions and read why the installer refuses an install plan it did not ask for.
- Build the pipeline's tool images on the cluster and record their digests where only release admins can change them.
- Apply the high-side namespaces, mirror and admission policies through the helper that adds those digests.
- Create the Tekton Chains signing key with `openssl` and load RHACS with an offline vulnerability bundle.
- Run the checks that show the tool images, the air gap and RHACS are in force.

## Before you start

Finish [Start here]({{ '/docs/start-here/' | relative_url }}): OpenShift Local 4.22.14 running, `oc` logged in as `kubeadmin`, `roxctl` 5.0.2, `openssl` 3, `jq` and `curl` on your `PATH`, and the four repos under `$CLAVIS_HOME`. On macOS, put Homebrew's `openssl@3` ahead of the system LibreSSL on your `PATH`. Step 8 downloads a 620 MiB vulnerability bundle, so you need internet access and about 1.5 GB of free disk on your workstation. The air-gap check at the end also needs the cluster to reach `pypi.org` and `portquiz.net:6443`, as the controls that show the low side is not cut off. Run every step from the GitOps repo:

```bash
cd "$CLAVIS_HOME/clavis-gitops"
eval "$(crc oc-env)"
```

## Step 1: Guard RHACS before its operator

```bash
oc apply --server-side -f stackrox/admission-rhacs.yaml
```

Expected output:

```text
validatingadmissionpolicy.admissionregistration.k8s.io/rhacs-require-cluster-privileges serverside-applied
validatingadmissionpolicybinding.admissionregistration.k8s.io/rhacs-require-cluster-privileges serverside-applied
```

OpenShift adds every operator's API to the default `edit` and `admin` roles, so once the RHACS operator is installed anyone who can edit a namespace could create a Central there, and the operator would deploy it with its own privileges. This policy limits Central and SecuredCluster writes to identities that can already list Secrets and update Deployments across the cluster. It goes in first, before step 2 installs the operator. `stackrox/README.md` explains why the operator also runs with `IGNORE_UNSAFE_RBAC`.

## Step 2: Install the pinned operators

```bash
bootstrap/install-operators.sh
oc get csv -n openshift-operators -o custom-columns=NAME:.metadata.name,PHASE:.status.phase
```

Expected output (install plan names differ on every cluster):

```text
==> waiting for redhat-operators to serve openshift-gitops-operator.v1.23.1 in channel latest
==> subscribing to openshift-gitops-operator pinned at openshift-gitops-operator.v1.23.1
==> approving InstallPlan install-t7ghj for openshift-gitops-operator.v1.23.1
==> openshift-gitops-operator.v1.23.1 Succeeded
==> waiting for redhat-operators to serve opentelemetry-operator.v0.158.0-202612181007 in channel stable
==> subscribing to opentelemetry-product pinned at opentelemetry-operator.v0.158.0-202612181007
==> approving InstallPlan install-2xxbk for opentelemetry-operator.v0.158.0-202612181007
==> opentelemetry-operator.v0.158.0-202612181007 Succeeded
==> waiting for redhat-operators to serve openshift-pipelines-operator-rh.v1.25.0 in channel latest
==> subscribing to openshift-pipelines-operator-rh pinned at openshift-pipelines-operator-rh.v1.25.0
==> approving InstallPlan install-2bhmk for openshift-pipelines-operator-rh.v1.25.0
==> openshift-pipelines-operator-rh.v1.25.0 Succeeded
==> waiting for redhat-operators to serve rhacs-operator.v5.0.2 in channel stable
==> subscribing to rhacs-operator pinned at rhacs-operator.v5.0.2
==> approving InstallPlan install-rv487 for rhacs-operator.v5.0.2
==> rhacs-operator.v5.0.2 Succeeded
==> all pinned operators installed
NAME                                           PHASE
openshift-gitops-operator.v1.23.1              Succeeded
openshift-pipelines-operator-rh.v1.25.0        Succeeded
opentelemetry-operator.v0.158.0-202612181007   Succeeded
rhacs-operator.v5.0.2                          Succeeded
```

Each Subscription in `operators/` names a `startingCSV` and sets `installPlanApproval: Manual`. The script installs one operator at a time, approves only the install plan for the pinned version, and waits for it to succeed before it starts the next. The Pipelines operator also installs Tekton Chains and Shipwright, which the later steps use. The Red Hat build of OpenTelemetry runs the telemetry collector in [Observe and close the loop]({{ '/docs/observe-and-close/' | relative_url }}).

If the catalog has published a newer release of an operator you already installed, OLM can attach that upgrade to the next install plan. The script then stops instead of approving it. This run had GitOps pinned at v1.23.0 after the catalog had published v1.23.1:

```text
ERROR: refusing to approve InstallPlan install-2bhmk: it also carries unpinned CSV(s): openshift-gitops-operator.v1.23.1
Resolve the pending upgrade by hand, or pin the CSV in operators/.
```

Approving that plan would install a version nobody reviewed. Move the pin in `operators/` to the newer version through a pull request, or remove the stale Subscription, CSV and install plans and run the script again.

## Step 3: Apply the build strategy and the tool record

```bash
oc apply -f ../clavis-java/shipwright/clusterbuildstrategy-buildah.yaml
oc apply -k tools/
```

Expected output:

```text
clusterbuildstrategy.shipwright.io/clavis-buildah created
namespace/clavis-tools created
serviceaccount/tools-builder created
rolebinding.rbac.authorization.k8s.io/build-lanes-image-puller created
rolebinding.rbac.authorization.k8s.io/tools-builder-image-push created
rolebinding.rbac.authorization.k8s.io/tools-builder-scc created
configmap/clavis-tool-images created
validatingadmissionpolicy.admissionregistration.k8s.io/clavis-tools-writers created
validatingadmissionpolicybinding.admissionregistration.k8s.io/clavis-tools-writers created
```

`clavis-buildah` is the Shipwright build strategy both lanes and the tool builds use. ConfigMap `clavis-tool-images` starts empty; step 5 fills it with the digest of each tool image this cluster builds. Policy `clavis-tools-writers` lets only members of group `clavis-release-admins` change that ConfigMap or create Builds and BuildRuns in `clavis-tools`. The group does not exist yet, so right now nobody but `system:masters` can.

## Step 4: Name the release admins

```bash
oc adm groups new clavis-release-admins "$(oc whoami)"
oc patch configmap clavis-tool-images -n clavis-tools --type merge -p '{}' --dry-run=server
```

Expected output:

```text
group.user.openshift.io/clavis-release-admins created
configmap/clavis-tool-images patched (no change)
```

The second command is a server-side dry run of a write to the record. If it is refused with `only clavis-release-admins may update the tool-image record in clavis-tools`, your session does not carry the new group yet; wait a moment and repeat it until it reports `patched`. On a shared cluster, add the people who approve tool and pipeline changes with `oc adm groups add-users clavis-release-admins <user>`.

## Step 5: Build the tool images

```bash
tools/build-tools.sh "$(git rev-parse HEAD)"
```

Expected output (your digests differ):

```text
building syft oras pypiserver from https://github.com/patterncatalyst/clavis-gitops at 6fe28041b08c9c203ae2245d1ece231e9f2c13cf
buildrun/syft-tk8ns (syft)
buildrun/oras-ntwv6 (oras)
buildrun/pypiserver-bzjsm (pypiserver)
OK    syft        image-registry.openshift-image-registry.svc:5000/clavis-tools/syft@sha256:5463289fcd8f181acc8247221ed26e4dded2dd70ff68f36548b9334ba97e8bdc
OK    oras        image-registry.openshift-image-registry.svc:5000/clavis-tools/oras@sha256:668261697954acc1b7017a21a611be0f66af5d5a61386081527ca1bcfd005e12
OK    pypiserver  image-registry.openshift-image-registry.svc:5000/clavis-tools/pypiserver@sha256:1038a592cb76594a0c582085932d4c45806dd03840ac3aeef35b7a8518888233
recorded in configmap/clavis-tool-images: syft oras pypiserver
```

Syft writes the SBOM, ORAS pushes it next to the image, and pypiserver runs the high side's package mirror. Each image starts from a pinned UBI base and adds one upstream release whose checksum is in its Containerfile. The script builds from `github.com/patterncatalyst/clavis-gitops` at the commit you pass and stops if that is not the commit checked out, so what you reviewed is what gets built. Run it from an unmodified clone of that repository: a commit that exists only on your machine or a fork cannot be fetched by the build, and the helper in step 6 trusts only builds from that URL. Each build applies the RPM errata of the day, so your digests are not the ones above, and a digest from another cluster would not exist on yours.

## Step 6: Apply the infrastructure

```bash
oc apply --server-side --force-conflicts -f infrastructure/tektonconfig.yaml
tools/with-tool-images.sh infrastructure/ | oc apply --server-side --force-conflicts -f -
oc rollout status deploy/pypi-mirror -n clavis-highside --timeout=300s
oc get pods -n clavis-highside
oc patch configs.imageregistry.operator.openshift.io/cluster --type=merge -p '{"spec":{"defaultRoute":true}}'
```

Expected output (the second apply lists 41 objects; the middle is cut here, and your pod name and age differ):

```text
tektonconfig.operator.tekton.dev/config serverside-applied
namespace/clavis serverside-applied
namespace/clavis-apps serverside-applied
namespace/clavis-delivery serverside-applied
namespace/clavis-highside serverside-applied
serviceaccount/clavis-builder serverside-applied
...
deployment.apps/pypi-mirror serverside-applied
validatingadmissionpolicy.admissionregistration.k8s.io/clavis-build-definitions serverside-applied
...
validatingadmissionpolicy.admissionregistration.k8s.io/clavis-tool-images-recorded serverside-applied
...
networkpolicy.networking.k8s.io/deny-egress-except-internal serverside-applied
networkpolicy.networking.k8s.io/deny-ingress-except-internal serverside-applied
tektonconfig.operator.tekton.dev/config serverside-applied
route.route.openshift.io/pypi-mirror serverside-applied
deployment "pypi-mirror" successfully rolled out
NAME                          READY   STATUS    RESTARTS   AGE
pypi-mirror-9d6f9c87d-ghrqh   1/1     Running   0          56m
config.imageregistry.operator.openshift.io/cluster patched (no change)
```

This creates the namespaces `clavis`, `clavis-highside`, `clavis-apps` and `clavis-delivery`, the high-side build identity, the PyPI mirror, the NetworkPolicies that cut `clavis-highside` off from the internet, the admission policies that hold the pipelines to their reviewed definitions and guard the two delivery namespaces, and the Tekton Chains settings. The TektonConfig goes first on its own: besides the Chains settings, it tells the Pipelines operator to leave `clavis-apps` and `clavis-delivery` alone, and that has to be in place before those namespaces exist, or the operator gives its `pipeline` ServiceAccount `edit` in them. [Deliver with Argo CD and Rollouts]({{ '/docs/deliver-with-argo/' | relative_url }}) explains why that matters. The manifests in git name `clavis-tools/pypiserver` without a digest. `with-tool-images.sh` adds the digest from step 5, after checking that a Succeeded BuildRun built it from this repository at the recorded commit, and refuses to render an image it has no digest for. Policy `clavis-tool-images-recorded` then refuses any pod in the lane namespaces that runs a `clavis-tools` image by a digest that is not in the record. The last command turns on the internal registry's default route, which the SBOM, signing and admission modules use to read images from your workstation. OpenShift Local already has it on, so it reports no change; on another cluster it exposes the registry on the cluster's ingress.

## Step 7: Create the signing key and registry credentials

```bash
infrastructure/signing-key.sh
infrastructure/registry-auth.sh
```

Expected output (your public key differs):

```text
wrote x509.pem and cosign.pub to openshift-pipelines/signing-secrets
Chains controller tekton-chains-controller-6d99f79c68-4dqkx has the key
-----BEGIN PUBLIC KEY-----
MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAED7EdHy2DTsYQ06DlcVMibRWG3ezn
vrM/r6Ft0FSfpmfrO8iCXvVDBIeqdL1QZhThQGypo+vAVG5GrlVBZUm3AQ==
-----END PUBLIC KEY-----
Next: stackrox/bootstrap.sh <scanner bundle> so StackRox trusts this public key.
secret/clavis-registry-auth in clavis (clavis-registry, expires 2026-12-30T19:40:54Z)
secret/clavis-registry-auth in clavis-highside (clavis-builder, expires 2026-12-30T19:40:54Z)
```

`signing-key.sh` generates an ECDSA P-256 key with `openssl genpkey` in your shell's memory and writes it, unencrypted, as `x509.pem` into Secret `signing-secrets` in `openshift-pipelines`, where Chains reads it. The public half goes beside it as `cosign.pub`. The private key never touches your disk or appears in the output. The script then replaces the Chains controller pod and waits until the new pod has the key mounted, because the Pipelines operator undoes a plain rollout restart. It refuses to overwrite an existing key; `--replace` rotates one. [Sign with Tekton Chains]({{ '/docs/sign-with-chains/' | relative_url }}) explains the signing itself.

`registry-auth.sh` gives each build namespace a short-lived token for the internal registry, which the SBOM step uses to read the image and push the SBOM. The tokens expire after seven days; run the script again to renew them.

## Step 8: Bring up RHACS offline

Central runs with egress set to `Offline`, so it never downloads vulnerability data itself. You fetch the bundle on the connected side, record its checksum, and load both:

```bash
mkdir -p "$CLAVIS_HOME/bundle" && cd "$CLAVIS_HOME/bundle"
roxctl scanner download-db --version 5.0.2 --skip-central --scanner-db-file scanner-vuln-updates-5.0.2.zip
sha256sum scanner-vuln-updates-5.0.2.zip > scanner-vuln-updates-5.0.2.zip.sha256
cd "$CLAVIS_HOME/clavis-gitops"
oc apply --server-side -k stackrox/
stackrox/bootstrap.sh "$CLAVIS_HOME/bundle/scanner-vuln-updates-5.0.2.zip"
```

On macOS, use `shasum -a 256` in place of `sha256sum`. Expected output (abridged; IDs, names and dates differ):

```text
Successfully downloaded "scanner-vuln-updates-5.0.2.zip"
...
central.platform.stackrox.io/stackrox-central-services serverside-applied
roxctl 5.0.2 matches Central
== offline vulnerability data
checksum ok: ac43cf497da072d299abd4f4663157371eef10d0b0c5d0c0b24451dd8ac9be6b
Successfully stored scanner vulnerability definitions
== cluster registration
INFO:	Successfully generated new CRS
...
securedcluster.platform.stackrox.io/stackrox-secured-cluster-services serverside-applied
sensor and admission control are available
== delegated scanning for the internal registry
delegating image-registry.openshift-image-registry.svc:5000 to 60a10d4f-aff0-418e-a064-e9b0319651e1
== Central CA for the scan gate
configmap/stackrox-central-ca in clavis
configmap/stackrox-central-ca in clavis-highside
== scan-gate API tokens (one per build namespace)
secret/stackrox-roxctl-token in clavis (clavis-scan-gate.clavis.20261223180452, expires 2027-03-23T18:04:52Z)
secret/stackrox-roxctl-token in clavis-highside (clavis-scan-gate.clavis-highside.20261223180452, expires 2027-03-23T18:04:52Z)
== signature integration
created clavis-chains (io.stackrox.signatureintegration.6c4bc560-ffca-4b84-bf9b-4de458bf42e8)
== trusted-signer policy
clavis-trusted-signer accepted (integration io.stackrox.signatureintegration.6c4bc560-ffca-4b84-bf9b-4de458bf42e8)
```

`bootstrap.sh` waits for the operator to create Central and for Central to become available, checks the bundle against its checksum before loading it, registers this cluster with a registration secret good for one cluster and one hour, and hands scans of the internal registry to the cluster's own Sensor. It gives each build namespace Central's CA and a 90-day API token for the scan gate. Last, it registers the public key from step 7 as signature integration `clavis-chains` and applies the policy that refuses unsigned images in `clavis-apps`. That last part is why step 7 comes first: run without the key, the script stops with `no cosign.pub in openshift-pipelines/signing-secrets`. Each part is skipped when its result already exists, so the script is safe to run again. If it stops with `could not read Central's version from /v1/metadata`, Central's API was not answering yet; run it again. If it stops with `roxctl ... does not match Central ...`, install the `roxctl` release that matches Central first.

The checksum detects accidental damage. Someone able to swap the bundle could swap a checksum carried beside it, so on a real air gap the checksum crosses the transfer gate separately.

## Try it: run an unrecorded tool image

Ask the API server to start a pod in `clavis` that runs `syft` by tag, as a manifest applied without the helper would:

```bash
oc run probe -n clavis --dry-run=server \
  --image=image-registry.openshift-image-registry.svc:5000/clavis-tools/syft:latest
```

Expected output (wrapped here):

```text
The pods "probe" is invalid: : ValidatingAdmissionPolicy 'clavis-tool-images-recorded' with binding
'clavis-tool-images-recorded' denied request: clavis-tools images must be a digest recorded in
clavis-tools/clavis-tool-images (apply through tools/with-tool-images.sh); not recorded:
image-registry.openshift-image-registry.svc:5000/clavis-tools/syft:latest
```

Replace `:latest` with the syft digest from step 5 and the same dry run reports `pod/probe created (server dry run)`.

## Checkpoint

Run the three platform checks:

```bash
tools/verify-tool-images.sh
infrastructure/verify-airgap.sh
stackrox/verify-stackrox.sh
```

Every result line from the first two scripts starts with `PASS`: 23 lines and 15. The third prints 19 `PASS` lines and two `SKIP` lines; the skipped checks need the delivery controllers and a running workload, which later modules add. The end of the StackRox output:

```text
PASS  image check: old UBI image with fixable CVEs               (fails)
PASS  clavis-apps: image not signed by the Chains key            (denied)
PASS  clavis-apps: break-glass from outside clavis-release-admins (denied,denied)
PASS  clavis-apps: unsigned via clavis-delivery Argo CD          (rhacs)
PASS  clavis-apps: unsigned via clavis-delivery Rollouts         (rhacs)
PASS  clavis-apps: unsigned via openshift-gitops Argo CD         (vap)
PASS  clavis-delivery: who can read Secrets, exec, proxy or mint tokens (expected)
PASS  clavis-delivery: applied, not requested as a project       (applied)
SKIP  clavis-delivery: pod as argo-rollouts from outside release admins (argocd/ not applied yet)
SKIP  clavis-apps: ephemeral container from outside release admins (no running pod in clavis-apps)
```

`verify-tool-images.sh` makes 23 server-side dry runs: unrecorded tool images are refused in pods, Deployments, Tasks and StepActions, recorded digests are admitted, and only release admins can change the record. `verify-airgap.sh` starts probe pods to show that the high side reaches its mirror and the Kubernetes API but not `pypi.org` or anything outside the cluster, while the low side still can. The blocked probes print `curl: (28) Connection timed out` and `terminated (Error)` between the results; those are the expected outcome of a blocked connection. `verify-stackrox.sh` checks Central is offline and healthy, both policies are enforced, the scan-gate wiring is current in both build namespaces, an old UBI image with fixable CVEs fails the gate, and admission in the delivery namespaces holds for the controllers that will deliver into them.

After a bundle upload, Scanner V4 reloads its whole vulnerability store before it answers. On one OpenShift Local node that takes about half an hour, and until then the image check fails with `the matcher is not initialized`. Wait and run `verify-stackrox.sh` again. Any other failing check prints `FAIL` with its name and the result it got, and a script that cannot start prints an `ERROR:` line saying why; fix that step and run the check again.

Next, [Check the pins]({{ '/docs/check-the-pins/' | relative_url }}) finds every digest the two build repos depend on.

## For deeper coverage

- Red Hat, *Red Hat OpenShift Container Platform: Operators*, on Subscriptions, install plans and manual approval in Operator Lifecycle Manager.
- The Kubernetes documentation on ValidatingAdmissionPolicy, for the CEL policies this module applies.
- Red Hat, *Red Hat Advanced Cluster Security for Kubernetes: Configuring*, the sections on offline mode and updating vulnerability data without internet access.
- The Tekton Chains documentation (tekton.dev/docs/chains), on signing keys and the x509 signer.
- Cassie Crossley, *Software Supply Chain Security*, O'Reilly, on protecting the build platform itself.
