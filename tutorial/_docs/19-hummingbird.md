---
title: "Project Hummingbird: a smaller runtime base"
order: 19
part: In the field and productized paths
description: "Use multi-stage builds, layer strategy, and the Hummingbird-versus-UBI decision to shrink the runtime surface, and learn the distroless gotchas and the FIPS condition that decide whether it fits."
duration: 35 minutes
---

## Learning objectives

By the end of this chapter you can:

- Explain how a multi-stage build resolves the tension between a full build toolchain and a minimal runtime
- Choose between a Hummingbird runtime and a UBI runtime for a given workload
- Apply a layer strategy that keeps rebuild and pull cost low
- Recognize the distroless failure modes and the fix for each
- State the FIPS condition a minimal runtime base must meet before it is sound for clavis

## Diagram

{% include excalidraw.html file="multistage-build" alt="Multi-stage container build: a build stage on a full UBI image compiles dependencies, then only the resulting files are copied into a minimal runtime stage, which has a smaller attack surface" caption="Figure 19.1: The multi-stage split, with a full build stage and a minimal runtime stage" %}

## Why this matters

clavis chases CVEs downstream: scan, fix, rebuild, re-scan. A base image with
fewer packages gives that loop less to chase, because every package you do not
ship is a package that cannot carry a finding. Project Hummingbird is a Red Hat effort
to provide minimal, hardened container images that are rebuilt frequently, with
the aim of keeping known CVEs close to zero. Treat that as a stated goal, not
a guarantee for any given tag. This chapter is documentation only. It adds no
code to the clavis repositories and shows no run against a cluster.

## Multi-stage builds

A multi-stage build uses one `FROM` for building and a later `FROM` for running.
Only what you `COPY --from` crosses between them. The build stage carries
compilers, headers, and a package manager. The runtime stage carries the
application and what it needs to start.

```dockerfile
FROM registry.access.redhat.com/ubi10/ubi AS build
RUN dnf install -y gcc openssl-devel python3-devel && dnf clean all
COPY requirements.lock /src/
RUN pip install --no-binary :all: --require-hashes -r /src/requirements.lock --prefix=/install

FROM <minimal-runtime-image>
COPY --from=build /install /usr/local
COPY --chown=1001:1001 src/ /app/
USER 1001
CMD ["python3", "-m", "app"]
```

The `<minimal-runtime-image>` placeholder is deliberate. Which image goes there
is the decision to make here. The shape of the file stays
the same either way.

The rules that keep this pattern working:

- **Build on the fuller image, run on the smaller one.** Hummingbird documents
  builder variants with a shell and package manager for the build stage (check
  the catalog for the current ones). Where
  no suitable builder exists, or the build needs tooling it lacks, a UBI builder
  is a normal choice. A common real shape is a UBI builder for Maven and a
  Hummingbird runtime for the JVM.
- **No `RUN` in the runtime stage.** A distroless runtime has no `/bin/sh`.
  A `RUN` line fails with `executable file '/bin/sh' not found`. Anything that
  must execute happens in the build stage and arrives by `COPY`.
- **Pin tags to a major version, and digests in production.** A floating tag
  lets a base change under you. clavis pins by digest for that reason.
- **Set `HOME` in the build stage.** The default non-root user has no home
  directory in builder images, so tools that write `~/.cache` or `~/.m2` fail
  with permission denied. One `ENV HOME=/build` near the top fixes the whole
  stage.
- **Run as a non-root user** and set ownership on each `COPY`.

This split is also how clavis already works. The Python lane compiles
`cryptography` from source against the system OpenSSL in a UBI build stage
(see [FastAPI service and air-gap crypto]({{ '/docs/06-fastapi-service-and-airgap-crypto/' | relative_url }})),
then ships a slim runtime. Swapping the runtime base changes only the second
`FROM`.

## Layer strategy

Layers decide how much a rebuild costs you and how much a pull costs a node.

- **Order layers by change rate.** Dependencies change rarely, application code
  often. Copy and install dependencies first, application source last, so a code
  edit reuses the cached dependency layer.
- **Keep the build stage's output narrow.** Copy a prefix such as `/install`,
  not the whole filesystem, so the runtime layers hold only what runs.
- **Use `zstd:chunked` where fleets pull often.** This compression format lets a
  client fetch only the changed chunks of a layer. It pays off when a small base
  is rebuilt frequently and many nodes pull each update, which is exactly the
  profile of a base that is refreshed continuously. Both ends must support it,
  and mixed fleets need a dual-format push.
- **Split layers by stability only when the pull volume justifies it.** Tools
  such as `chunkah` can re-split an image into more layers so an update
  invalidates less. For a rarely pulled image, or a single static binary, the
  extra build complexity does not pay for itself.

## Hummingbird or UBI

The two bases complement each other, and most platforms end up using both.

| Question | Points to UBI | Points to Hummingbird |
|---|---|---|
| Does the image need `dnf` or a shell at runtime? | Yes | No |
| How many native libraries does the workload pull in? | Many (scientific stacks, ML inference, image processing) | Few |
| Is a long, predictable RHEL life cycle required? | Yes | Rolling upstream cadence is acceptable |
| Is the runtime attack surface the main concern? | Less so | Yes |
| Does the program need a validated crypto module in the runtime? | Yes, and the UBI module is known | Only if the chosen image carries it |

A useful warning sign is the accommodation list. If your Containerfile starts
copying five or more shared libraries by hand into a minimal runtime, you are
rebuilding UBI's userspace without Red Hat tracking the versions. At that point
the CVE advantage is gone, and UBI is the better runtime. Hummingbird is a good
fit for a Python service with a handful of dependencies, a static Go binary, or
a JVM application. It is a poor fit for a heavy native stack.

## The gotchas

These are the failures that show up in practice on distroless runtimes.

| Symptom | Cause | Fix |
|---|---|---|
| `executable file '/bin/sh' not found` | `RUN` or a shell-form `CMD` in the runtime stage | Move the work to the build stage; use exec-form `CMD` |
| `Permission denied` on `/.cache`, `/.m2`, `/.npm` | No home directory for the non-root user | Set `HOME` in the build stage |
| `python: command not found` | Only `python3` is present | Call `python3` explicitly |
| `ModuleNotFoundError` for an installed package | Build and runtime Python minor versions differ, or the install prefix is not on the path | Match versions exactly; copy the prefix to where the interpreter searches |
| `cannot open shared object file` for `libstdc++` and similar | A wheel links a system library the minimal image omits | Copy the library from the build stage, and count it toward the accommodation list |
| Healthcheck command not found | The `curl` or `wget` it calls is absent | Use an application endpoint probed by the platform |
| JDK ahead-of-time cache refuses to load | Training JVM and runtime JVM are different builds | Train and run on the same JVM |

### Installing OS packages

A runtime with no package manager cannot `dnf install`. Two patterns work.
Install into a staging root in the build stage with `dnf install --installroot`,
trim caches and docs, and `COPY` the result across. Or, for a single file,
extract it from the RPM with `rpm2cpio`. The second pattern leaves dependency
discovery to you and skips package scriptlets, so use `--installroot` when
either matters. Do not ship RPMs and install them on first boot, because that
needs the tools you removed.

### Debugging without a shell

The runtime has no shell to `exec` into. Read logs first. Then attach an
ephemeral debug container that shares the process namespace, or run the matching
builder image of the same language version as a debug twin. Plan this before the
first incident, not during it.

## The FIPS condition

<div class="callout">
  <p class="callout__title">A minimal base is not automatically a FIPS base</p>
  <p>clavis links its crypto against the system OpenSSL at build time and relies
  on the runtime to supply the validated OpenSSL module. A runtime stage is only
  sound for a FIPS program if that image carries the validated module the
  application links to. A smaller image that lacks it fails the requirement even
  if every other property improves.</p>
</div>

Hummingbird documents FIPS-oriented image variants. Confirm in the current
catalog which variants exist, how they are named, and what they enforce. Treat
that as the starting point for a check, not the end of one. A variant that
restricts algorithms to the FIPS set is a different claim from one that
ships a validated module, and a program needs the second. Before adopting a Hummingbird runtime in a FIPS program:

1. Identify which OpenSSL build the application links at runtime.
2. Confirm the runtime image ships that module, and look up its validation
   status for the exact version you deploy.
3. Confirm the build stage and the runtime stage agree on the library, so
   `cryptography` compiled against one OpenSSL does not run against another.
4. Verify behavior on a cluster with FIPS mode on.

If any step fails, keep the crypto-bearing runtime on UBI and use the minimal
base for services that do no regulated cryptography. The check in step 4 needs
the same FIPS-enabled cluster that
[The FIPS chapter]({{ '/docs/11-fips-provable-and-deferred/' | relative_url }}) already marks as
outside what this tutorial can demonstrate.

## What you learned

- A multi-stage build gives a full toolchain at build time and a minimal surface at run time, and the runtime `FROM` is the only line that changes when you swap bases.
- Layer order, a narrow build output, and `zstd:chunked` keep rebuilds and pulls cheap for a frequently refreshed base.
- Hummingbird fits workloads with few native dependencies. When the accommodation list grows, UBI is the sounder runtime.
- Most distroless failures come from a missing shell, a missing home directory, or a version mismatch between stages.
- Adopting a minimal runtime in a FIPS program requires that the image carry the validated OpenSSL module the application links.

The next chapter maps clavis's hand-built pipeline onto the supported Red Hat products.

## For deeper coverage

- The Project Hummingbird documentation and image catalog, for current image names, variants, and tags.
- The companion Hummingbird tutorial in this series, especially its chapters on multi-stage builds, `zstd:chunked`, `chunkah`, installing RPMs, debugging, and the distroless gotchas.
- *Container Security* by Liz Rice (O'Reilly) for the attack-surface reasoning behind minimal images.
- The Red Hat UBI documentation for the UBI image family and its life cycle.
- The OpenSSL FIPS provider documentation and the NIST CMVP listings for validated module versions.

---

*Verification status: <span class="status status--unverified">unverified</span>.
This chapter is design and documentation only and is not backed by a cluster
run. Confirm against current Hummingbird documentation the image names, the
`-fips` variants, and whether a given runtime image carries the validated
OpenSSL module you link against.*
