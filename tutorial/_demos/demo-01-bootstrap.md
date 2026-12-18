---
title: "Demo 01: Bring up the cluster"
demo_number: "01"
status: "CRC-provable"
runtime: "OpenShift Local (CRC 5) / pinned operators"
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
  <p>This step runs on OpenShift Local (CRC 5), which is not yet stood up. The script and narration are written and reviewed; the captured output lands once the cluster is up. The commands below have not been run end to end yet.</p>
</div>

## What the script does

1. `crc start` and `oc login` as the admin user. Starts the single-node cluster.
2. `oc apply -f operators/` with a pinned `startingCSV` per Subscription. Installs OpenShift Pipelines (with Shipwright), Red Hat Advanced Cluster Security (StackRox), and OpenShift GitOps with Argo Rollouts.
3. `oc new-project` for the build, delivery, and scanning namespaces.
4. `oc apply -k` for the internal registry, the package mirror, and the object store.
5. A cosign key pair generated into the Chains namespace (`openshift-pipelines`) as `signing-secrets`. Chains signs with this key.
6. `oc create secret generic stackrox-roxctl-token` with the Central API token. The scan gate reads it.
7. `roxctl scanner upload-db` to load the offline vulnerability database.

## What to watch

- Each operator's ClusterServiceVersion reaches `Succeeded` at the pinned version.
- `oc get secret signing-secrets -n openshift-pipelines` and `oc get secret stackrox-roxctl-token -n clavis` list both Secrets, and neither value appears in script output.
- Central reports a vulnerability database with a recent timestamp and no outbound fetch.

## CRC-provable vs needs a FIPS cluster

All of this step is CRC-provable.

## Reference

- [Chapter 12: CRC bootstrap and operators]({{ '/docs/12-crc-bootstrap-and-operators/' | relative_url }})
- [Demo script](https://github.com/{{ site.github_username }}/{{ site.github_repo }}/tree/main/demo)
