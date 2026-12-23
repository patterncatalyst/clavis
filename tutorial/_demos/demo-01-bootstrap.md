---
title: "Demo 01: Bring up the cluster"
demo_number: "01"
status: "CRC-provable"
runtime: "OpenShift Local / pinned operators"
time: "~25 min"
demo_script: "demo-01-bootstrap.sh"
run_command: "./demo-01-bootstrap.sh"
cluster_required: true
next_url: "/demos/demo-02-build-sign-java/"
next_title: "Demo 02: Build and sign, Java lane"
---

Every later step needs the same base: a running cluster, pinned operators, a registry, and the two Secrets the pipeline reads. This step builds that base on one CRC node.

<div class="callout">
  <p class="callout__title">Not yet run, needs a live cluster</p>
  <p>This step runs on OpenShift Local. The script and narration are written and reviewed, but the commands below have not been run end to end yet; the captured output lands once they have.</p>
</div>

## What the script does

1. `crc start` and `oc login` as the admin user. Starts the single-node cluster.
2. `oc apply -f operators/` with a pinned `startingCSV` per Subscription. Installs OpenShift Pipelines (with Shipwright), Red Hat Advanced Cluster Security (StackRox), and OpenShift GitOps with Argo Rollouts.
3. The build strategy and `clavis-gitops/tools/`, then `oc adm groups new clavis-release-admins`, because only that group may record tool images or change a gated pipeline, then `tools/build-tools.sh`. Builds the syft, oras and pypiserver images on the cluster from UBI and records their digests.
4. `tools/with-tool-images.sh infrastructure/ | oc apply -f -`. Creates the namespaces, the package mirror and the admission policies, with the recorded tool digests.
5. `infrastructure/signing-key.sh`. Generates an ECDSA key with openssl straight into `signing-secrets` in the Chains namespace (`openshift-pipelines`). Chains signs with this key.
6. `oc create secret generic stackrox-roxctl-token` with the Central API token. The scan gate reads it.
7. `roxctl scanner upload-db` to load the offline vulnerability database.

## What to watch

- Each operator's ClusterServiceVersion reaches `Succeeded` at the pinned version.
- `oc get secret signing-secrets -n openshift-pipelines` and `oc get secret stackrox-roxctl-token -n clavis` list both Secrets, and neither value appears in script output.
- Central reports a vulnerability database with a recent timestamp and no outbound fetch.

## CRC-provable vs needs a FIPS cluster

All of this step is CRC-provable.

## Reference

- [Bootstrap the platform]({{ '/docs/bootstrap-the-platform/' | relative_url }})
- [Demo script](https://github.com/{{ site.github_username }}/{{ site.github_repo }}/tree/main/demo)
