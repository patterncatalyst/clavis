---
title: "Start here"
description: "Install OpenShift Local and the command-line tools, start a single-node cluster sized for the workshop, and clone the four repos."
duration: "45 minutes"
order: 0
part: "Orientation"
label: "Module"
kind: module
permalink: /docs/start-here/
---

## Why this matters

Every hands-on module runs commands against your own cluster and compares what you see with the output on the page. That only works if your tools and cluster match the ones the output came from. This module gets you there: OpenShift Local running OpenShift 4.22.14 with enough room for the build engine, the scanner and Argo CD at once, the command-line tools on your `PATH`, and the four clavis repos side by side. It ends with one script that checks all of it.

{% include excalidraw.html file="workstation-and-cluster" alt="Your workstation holds the command-line tools, the four cloned repos, the check-prereqs script and the pull secret. The pull secret is passed to crc start, which runs a single-node OpenShift 4.22 VM holding the operators, the internal registry and PyPI mirror, Argo CD and Rollouts, and the two lane namespaces clavis and clavis-highside." caption="Figure 0.1: What runs on your workstation and what runs in the OpenShift Local VM" %}

## Learning objectives

- Install OpenShift Local and pin it to the OpenShift 4.22.14 bundle the workshop output comes from.
- Size the VM for the full supply chain and start it.
- Put `oc`, `tkn`, `cosign`, `oras`, `roxctl` and the other tools on your `PATH`.
- Clone the four repos and point `CLAVIS_HOME` at them.
- Run `check-prereqs.sh` and read its report.

## Before you start

The commands below are for Linux on x86_64; on macOS, install OpenShift Local with the `.pkg` installer from the same page and download the macOS `roxctl`. You need a workstation with at least 16 CPU threads and 48 GB of RAM, so that 12 vCPUs and 32 GB can go to the VM, and 150 GB of free disk. You also need a free Red Hat Developer account, which is what entitles you to the OpenShift Local download and its pull secret.

The modules run against your clones of the four repositories. To have Renovate open update pull requests on your own forks, follow [Renovate on your own forks](https://github.com/patterncatalyst/clavis/blob/main/docs/RENOVATE.md); it walks through forking, the fine-grained token Renovate needs, and storing it as a repository secret. It is optional for the workshop.

## Step 1: Install OpenShift Local

Sign in at [developers.redhat.com/products/openshift-local](https://developers.redhat.com/products/openshift-local/overview), download the archive for your platform, and download your pull secret from the same page. Keep the pull secret out of any repository.

Unpack the archive under `~/.local/share` and put the binary on your `PATH`:

```bash
mkdir -p ~/.local/share ~/.local/bin
tar -xJf ~/Downloads/crc-linux-amd64.tar.xz -C ~/.local/share
cp ~/.local/share/crc-linux-*-amd64/crc ~/.local/bin/
crc version
```

Expected output:

```text
CRC version: 2.65.0+e202c0
OpenShift version: 5.0.0
MicroShift version: 5.0.0
```

The OpenShift version printed here is the bundle this release of OpenShift Local starts by default. The next step overrides it.

## Step 2: Pin the bundle and size the VM

Download the 4.22.14 bundle from the public mirror and tell OpenShift Local to use it, so your cluster runs the same OpenShift version as the output in every module. Then `crc setup` prepares the host once (virtualization, networking and the cache) for that bundle instead of fetching the default one:

```bash
mkdir -p ~/.crc/cache
curl --fail -L -o ~/.crc/cache/crc_libvirt_4.22.14_amd64.crcbundle \
  https://mirror.openshift.com/pub/openshift-v4/clients/crc/bundles/openshift/4.22.14/crc_libvirt_4.22.14_amd64.crcbundle
crc config set bundle ~/.crc/cache/crc_libvirt_4.22.14_amd64.crcbundle
crc config set cpus 12
crc config set memory 32768
crc config set disk-size 100
crc setup
crc config view
```

Expected output (the lines this step set; your home directory appears in place of `/home/you`):

```text
- bundle                                : /home/you/.crc/cache/crc_libvirt_4.22.14_amd64.crcbundle
- cpus                                  : 12
- disk-size                             : 100
- memory                                : 32768
```

The defaults (4 vCPUs, about 11 GB) start OpenShift but not the workshop: RHACS Central and its scanner, Tekton, Shipwright builds and Argo CD run side by side from [Bootstrap the platform]({{ '/docs/bootstrap-the-platform/' | relative_url }}) on.

## Step 3: Start the cluster

```bash
crc start --pull-secret-file ~/Downloads/pull-secret.txt
crc status
```

The first start unpacks the bundle and takes 15 to 30 minutes. When it finishes, `crc status` reports the VM and OpenShift running:

```text
CRC VM:          Running
OpenShift:       Running (v4.22.14)
RAM Usage:       21.23GB of 33.64GB
Disk Usage:      69.85GB of 106.8GB (Inside the CRC VM)
```

These usage figures come from a cluster with the whole workshop installed. A fresh cluster shows far less.

## Step 4: Point oc at the cluster

OpenShift Local ships an `oc` that matches its cluster. Put it first on your `PATH` in every shell you use for the workshop:

```bash
eval "$(crc oc-env)"
oc whoami
oc get clusterversion
```

Expected output:

```text
kubeadmin
NAME      VERSION   AVAILABLE   PROGRESSING   SINCE   STATUS
version   4.22.14   True        False         98d     Cluster version is 4.22.14
```

`crc start` logs you in as `kubeadmin`, the cluster administrator, which [Bootstrap the platform]({{ '/docs/bootstrap-the-platform/' | relative_url }}) needs.

## Step 5: Install the command-line tools

Install each tool below and make sure it is on your `PATH`. The version column is what produced the output in this workshop; a newer release of the same tool works unless the row says otherwise.

| Tool | Version used | Where to get it |
|---|---|---|
| `tkn` | 0.31.1 | Tekton CLI release on GitHub (tektoncd/cli) |
| `cosign` | 3.0.6 | Sigstore release on GitHub (sigstore/cosign) |
| `oras` | 1.2.0 | ORAS release on GitHub (oras-project/oras) |
| `roxctl` | 5.0.2, exactly | `https://mirror.openshift.com/pub/rhacs/assets/5.0.2/bin/Linux/roxctl` (`Darwin` in place of `Linux` on macOS); it must match RHACS Central |
| `argocd` | 3.6.7 | Argo CD release on GitHub (argoproj/argo-cd) |
| `kubectl-argo-rollouts` | 1.11.0 | Argo Rollouts release on GitHub (argoproj/argo-rollouts); `oc argo rollouts` finds it on your `PATH` |
| `skopeo`, `podman`, `jq`, `git` | distribution packages | `sudo dnf install skopeo podman jq git` on Fedora or RHEL |
| `uv` | 0.13.1 | Your package manager, or the installer at astral.sh/uv |

Downloaded binaries go in `~/.local/bin`, like `crc` in step 1. `roxctl` is the one tool where a newer version is wrong: a client that does not match Central can misread policy results, which is why the pipeline's own scan gate checks its `roxctl` version before every check.

## Step 6: Clone the four repos

Clone all four into one directory and export its path; the scripts in later modules find each other through `CLAVIS_HOME`:

```bash
mkdir -p ~/clavis-workshop && cd ~/clavis-workshop
for r in clavis clavis-java clavis-python clavis-gitops; do
  git clone https://github.com/patterncatalyst/$r
done
export CLAVIS_HOME=~/clavis-workshop
ls "$CLAVIS_HOME"
```

Expected output:

```text
clavis  clavis-gitops  clavis-java  clavis-python
```

Add the `export` line to your shell profile, or run it again in each new shell along with `eval "$(crc oc-env)"`.

## Checkpoint

Run the prerequisite check from the umbrella repo:

```bash
"$CLAVIS_HOME/clavis/demo/check-prereqs.sh"
```

Every tool reports `OK`, the OpenShift Local settings match step 2, and the cluster section shows you logged in to 4.22.14. The exit status is 0; any `MISSING` line makes it 1.

```text
== tools
crc                   OK       CRC version: 2.65.0+e202c0
oc                    OK       Client Version: 4.22.14
tkn                   OK       Client version: 0.31.1
cosign                OK       GitVersion:    v3.0.6
oras                  OK       Version:        1.2.0
roxctl                OK       5.0.2
argocd                OK       argocd: v3.6.7+unknown
kubectl-argo-rollouts OK       kubectl-argo-rollouts: v1.11.0+4087e5c
skopeo                OK       skopeo version 1.25.1 commit: 849f8f0f9443e56435f4302f81ccadcf6a56da21
podman                OK       podman version 6.2.1
uv                    OK       uv 0.13.1 (x86_64-unknown-linux-gnu)
jq                    OK       jq-1.8.2
git                   OK       git version 2.56.1
== host
cpus                           22
== OpenShift Local settings
cpus                           12
memory                         32768
disk-size                      100
bundle                         crc_libvirt_4.22.14_amd64.crcbundle
== cluster
user                  OK       kubeadmin
version               OK       4.22.14
```

The `oc` line reads 4.22.14 because `crc oc-env` put the cluster's own client first on your `PATH`. Your `cpus` under host is your workstation's thread count.

Next, [The remediation loop]({{ '/docs/the-remediation-loop/' | relative_url }}) shows the whole supply chain you are about to build.

## For deeper coverage

- Red Hat, *OpenShift Local Getting Started Guide*, for presets, networking modes and troubleshooting `crc start`.
- The Tekton CLI, cosign and ORAS documentation for the commands later modules use.
