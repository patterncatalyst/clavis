---
title: "Building with no network"
order: 7
part: "The air-gapped Python lane"
description: "How clavis-python builds on a network with no outbound access: internal mirrors, a fully hashed uv.lock, --no-index --require-hashes, the committed build-inputs, and a stub of the verified-transfer gate."
duration: 45 minutes
---

## Learning objectives

By the end of this chapter you can:

- List every input a production build consumes and the mirror that serves each one.
- Explain how `uv.lock`, `--no-index`, and `--require-hashes` combine to reject a substituted file.
- Read the `AIRGAP` switch in the `Containerfile` and the `buildah-airgap` strategy that sets it.
- Say why `build-inputs/` is committed under that name.
- Describe the transfer gate's intended flow and state what the current stub does and does not do.

## Diagram

{% include excalidraw.html file="airgap-transfer-gate" alt="Three stages left to right. Low side: curate a mirror and a hashed lock file. Verified transfer gate: checksum and signature check on the bundle. High side: build with no index and required hashes from the internal mirror only." caption="Figure 7.1: Curate on the low side, verify at the gate, build on the high side from the mirror only." %}

## Why this matters

The FastAPI service was built with network access. A production build on the high side has none. Nothing may be fetched from PyPI, crates.io, or a public registry, and yet the build must still be able to prove that every file it used is the file the maintainers meant. The inputs are enumerated, mirrored, and hash-checked, and the same `Containerfile` runs in both modes. The new idea is that the lock file, not the network, is the source of trust.

The files are in [clavis-python](https://github.com/patterncatalyst/clavis-python): `docs/AIR-GAP.md`, `Containerfile`, `uv.lock`, `build-inputs/*`, `transfer/README.md`, `transfer/verify-bundle.sh`, `shipwright/*`, and `scripts/build-airgap.sh`. Raw URLs follow `https://raw.githubusercontent.com/patterncatalyst/clavis-python/main/<path>`.

## The inputs

`docs/AIR-GAP.md` lists what a production build consumes. There are four classes:

| Input | Source on the high side | Mechanism |
|---|---|---|
| Base images, by digest | internal registry | `registries.conf` mirror for `registry.access.redhat.com`; images carried with `oc mirror` v2 |
| Python wheels and sdists | internal flat PyPI mirror | `uv pip install --no-index --find-links $UV_FIND_LINKS --require-hashes` |
| Build tools (maturin, setuptools, hatchling, uv) | same mirror | hash-pinned in `build-inputs/*.txt` |
| Rust crates for `cryptography` | internal crate mirror | `build-inputs/cargo-config.airgap.toml` |

Base images need no change to the `Containerfile`. Digest references are location-independent, so a `registries.conf` mirror entry redirects pulls of `registry.access.redhat.com/...@sha256:...` to the internal registry, and the digest still has to match. The registry can lie about where an image comes from, but not about what it contains. The node's mirror settings cover the images the cluster runs. The build strategy pulls its base images from inside the build pod, so the step needs its own `registries.conf` with the same mirror entry; no build has run on a cluster yet.

## How the code works

### The lock file is the allow-list

`uv.lock` is committed and fully hashed. It names each package at one version and lists the SHA-256 of every acceptable file (wheel or sdist). The `Containerfile` converts it into a requirements file in the build:

```dockerfile
RUN /opt/uv/bin/uv export --frozen --no-dev --no-emit-project --format requirements-txt \
        -o requirements.txt
```

`--frozen` means use the lock as written and do not re-resolve, so no network lookup is possible. `--no-dev` leaves out pytest and ruff. `--no-emit-project` leaves out the app itself, which is installed separately from the checked-out source. The output has one block per package, each with `--hash=sha256:...` lines.

In the lock itself, each `[[package]]` entry records the sdist and every wheel with its hash:

```toml
[[package]]
name = "annotated-doc"
version = "0.0.7"
source = { registry = "https://pypi.org/simple" }
sdist = { url = "https://files.pythonhosted.org/.../annotated_doc-0.0.7.tar.gz", hash = "sha256:0a30...c2b5", size = 10764, ... }
wheels = [
    { url = "https://files.pythonhosted.org/.../annotated_doc-0.0.7-py3-none-any.whl", hash = "sha256:6bc3...9dc6", size = 5286, ... },
]
```

Recording the sdist alongside the wheels is what lets `--no-binary cryptography` work: the source archive is in the allow-list too.

### The three flags

The install step in air-gap mode is:

```bash
FLAGS="--no-index --find-links $UV_FIND_LINKS"
UVI="/opt/uv/bin/uv pip install --python $VENV_PY $FLAGS --require-hashes"
```

Each flag closes a different gap:

- `--no-index` removes PyPI as a candidate source. If a file is not in the mirror, the install fails, and it does not fall back to the public internet.
- `--find-links $UV_FIND_LINKS` points at the internal flat directory of wheels and sdists, served over HTTPS.
- `--require-hashes` makes uv refuse any requirement without a hash and any file whose digest is not in the list. A mirror operator, a man in the middle, or a compromised upload cannot substitute a different `cryptography` without the install failing.

The lock is generated on the low side, where resolution is possible. The hash check on the high side is the guarantee that what arrived is what was resolved.

### The `AIRGAP` switch

The same `Containerfile` serves online verification and the air-gapped build:

```dockerfile
ARG AIRGAP=0
ARG UV_DEFAULT_INDEX=
ARG UV_FIND_LINKS=
```

With `AIRGAP=0`, `UV_DEFAULT_INDEX` may point at a public or private index, or be empty for PyPI. With `AIRGAP=1`, the build uses `--no-index --find-links`. The same split applies to the bootstrap of `uv` itself: in air-gap mode `pip install --no-index --find-links ... --require-hashes -r build/uv-bootstrap.txt` installs it from the mirror, with every acceptable file hash listed. There is no step that downloads a tool without a hash.

Rust needs its own handling. `cryptography`'s sdist does not vendor its crates, so compiling it pulls them from a registry. When `AIRGAP=1`, the build copies `build/cargo-config.airgap.toml` to `$HOME/.cargo/config.toml`:

```toml
[source.crates-io]
replace-with = "internal-mirror"

[source.internal-mirror]
registry = "sparse+https://crates.mirror.internal.example/index/"

[net]
offline = false

[registries.internal-mirror]
index = "sparse+https://crates.mirror.internal.example/index/"
```

`replace-with` redirects every crates.io lookup to the internal mirror. The URL is a placeholder to edit. Cargo verifies each crate against the checksums in the sdist's `Cargo.lock`, so the crate mirror is checked too, by a different mechanism than the Python files. `docs/AIR-GAP.md` flags this as a known gap: curating the crate bundle is part of the transfer gate, and local online builds fetch crates from crates.io.

### `build-inputs/` and its name

The directory holds `uv-bootstrap.txt`, `build-requirements.txt`, `cargo-config.airgap.toml`, and `select-requirements.py`. The `Containerfile` copies it into the image as `./build/`. The odd naming has a reason documented in the file: the bare name `build/` is gitignored for build output, so committing inputs there would silently drop them on a fresh clone. Naming the source directory `build-inputs/` keeps it tracked while the in-image name stays short.

`select-requirements.py` is a standard-library-only filter. It reads a hashed requirements file, treats any line starting in column 0 as a new package block, keeps indented `--hash` continuation lines with their block, and prints only the named packages. The `Containerfile` uses it to pull the `cffi` block into its own file so `cffi` can be built before `cryptography`. It is run with `python3.14 -I`, which isolates the interpreter from the current directory and user site, so a planted module cannot be imported by accident.

### The Shipwright side

`shipwright/clusterbuildstrategy-buildah-airgap.yaml` defines the strategy `buildah-airgap`. It is similar to the Java strategy from the Java lane, with the air-gap switches added as parameters: `airgap` (default `"1"`) and `uv-find-links` (no default, so a build that omits it fails instead of guessing). The parameters reach the script as environment variables, never spliced into the script text, and the build itself is the last line of the base-image gate:

```bash
b build --pull=never --signature-policy "$policy_dir/clavis-build-policy.json" \
  --format oci --file "$CONTAINERFILE" \
  --build-arg "AIRGAP=$AIRGAP" --build-arg "UV_FIND_LINKS=$UV_FIND_LINKS" \
  --tag "$OUTPUT_TAG" "$CONTEXT"
```

`b` wraps `buildah --storage-driver=...`. The build args only switch the `Containerfile` into air-gap mode; `--no-index` and `--require-hashes` are enforced by the `Containerfile`'s own `RUN` lines. A contributor who removes them can still reach only the internal mirror, because the namespace's egress policy blocks everything else.

This strategy lets Shipwright manage the push. It pushes to `oci:$(params.shp-output-directory)`, an OCI layout directory, and Shipwright then pushes that layout and reports the digest in `.status.output.digest`. The `Build` in `shipwright/build.yaml` uses internal placeholder hosts for the Git source, registry output, and `uv-find-links` value; replace them with real internal names. The strategy's own buildah image is pinned by digest and carries a comment to mirror it internally, since the strategy image is itself an input.

The strategy also decides which base images a build may use, and it lets buildah enforce that rather than parsing the `Containerfile` itself. The `Build` lists `approved-base-images`: registry references pinned by digest. The step checks that its storage starts empty, pulls exactly those images, then runs `buildah build --pull=never` with a signature policy that rejects every transport. buildah resolves `FROM`, `COPY --from`, `RUN --mount from=` and stage names with its own parser and finds only the approved images in storage. A `FROM` naming anything else fails as "image not known", a `COPY --from` or mount source fails as "no stage or image found", and a base read from a file in the source tree (`oci-archive:`, `dir:`) is "rejected by policy". An earlier version parsed the `Containerfile` in shell to find image references, and review found several inputs that it and buildah read differently, such as a comment line ending in a backslash, so the check moved into buildah. `tests/test_base_gate.sh` runs the same block in the strategy's pinned buildah image against approved and rejected `Containerfile` shapes.

The list is trusted because the build cannot change it. The build never applies its own `Build`: `shipwright/build.yaml` takes effect when someone with rights in the high-side namespace applies it, so review of that file is the control. A `BuildRun` can normally override a `Build`'s parameters, env, source and output, which would let anyone allowed to start a build approve their own base. Admission policies in the GitOps repository deny those overrides in the high-side namespace and require high-side `Build`s to use this strategy. The Java lane's strategy has no such gate; it builds on the connected side.

The Tekton pipeline in `tekton/` has the same five-task shape as the Java lane. Its README notes one air-gap addition: the scan gate runs against Scanner V4's vulnerability database as uploaded offline, so a result is only as current as the last upload, and the upload date should be recorded next to each gate result.

To build the way the high side does outside a cluster, `scripts/build-airgap.sh <uv-find-links-url> [tag]` runs `podman build` with `AIRGAP=1`. It must run on a host whose `registries.conf` mirrors the Red Hat registry to the internal one.

## The transfer gate (a stub)

Everything above assumes the mirror's contents are right. Getting them there is the job of the verified-transfer gate, and in the current repository that gate is a stub. This is the part of the chapter to read with that limit in mind.

The design, from `transfer/README.md`, is four steps. On the low side, resolve `uv.lock`, download exactly the hashed files it names (sdists for `cryptography` and `cffi`, wheels for the rest), `cargo vendor` the crates, and `skopeo copy` the pinned images. Bundle them with a `SHA256SUMS` manifest and a detached signature made on the low side. On ingest, verify the signature against a pre-trusted public key and then every checksum; any mismatch rejects the whole bundle. Finally, load the internal PyPI mirror, the crate mirror, and the registry.

What exists today is `transfer/verify-bundle.sh`, a skeleton of the ingest check:

```bash
openssl dgst -sha256 -verify "$PUBKEY" -signature "$BUNDLE/SHA256SUMS.sig" "$BUNDLE/SHA256SUMS"
(cd "$BUNDLE" && sha256sum --check --strict SHA256SUMS)
```

The signature is checked before any checksum is trusted, because an attacker who can edit `SHA256SUMS` can make bad files pass. `--strict` makes `sha256sum` fail on malformed lines instead of skipping them. A `--dry-run` flag prints the plan without running it.

What the stub does not do:

- There is no curate-and-bundle tool on the low side. The bundle format is described, not produced.
- There is no automated loading of the mirrors, and no test suite for the gate.
- The crate bundle is not curated, which is the known gap above.
- Key distribution for the trusted public key is out of scope.

The full tooling is planned for a later iteration. Until then, the `--require-hashes` check at build time is the control that does exist, and it protects the Python files only. It is a real control, but it cannot tell you that the lock itself was the one a maintainer intended. That is what the signed bundle is for.

## Build, run, observe

With no internal mirror, you can still observe the mechanics. Verify a bundle you assemble by hand:

```bash
mkdir bundle && cd bundle
printf 'example' > file.txt && sha256sum file.txt > SHA256SUMS
openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out low.key
openssl pkey -in low.key -pubout -out low.pub
openssl dgst -sha256 -sign low.key -out SHA256SUMS.sig SHA256SUMS
cd .. && transfer/verify-bundle.sh bundle bundle/low.pub
```

Change a byte in `file.txt` and run the script again; it must fail at the checksum step. Edit `SHA256SUMS` instead and it must fail at the signature step. Both failures are the behavior the real gate needs.

For the build itself, `scripts/build-airgap.sh https://pypi.internal.example/flat/` on a host with the mirror configured runs the production path.

## What you learned

- A production build is defined by its inputs: images by digest, wheels and sdists by hash, crates by cargo checksum, all from internal mirrors.
- `--no-index` removes the public source and `--require-hashes` rejects any substitute, so the lock file becomes the allow-list.
- One `Containerfile` serves both modes through the `AIRGAP` argument; `build-inputs/` is named to survive gitignore.
- The transfer gate is a stub: the design is written down and an ingest-verification skeleton exists, but the tooling that builds and loads bundles does not.

The next part moves to the supply-chain controls themselves, starting with the SBOM.

## For deeper coverage

- uv documentation on lock files, `uv export`, and `uv pip install` options.
- pip documentation on hash-checking mode, which defines `--require-hashes`.
- Cargo documentation on source replacement and `cargo vendor`.
- Red Hat documentation on `oc mirror` v2 and on `registries.conf` mirror entries.

---

*Verification status: <span class="status status--unverified">unverified</span>.
The `AIRGAP=0` path builds online and the YAML manifests parse. The `AIRGAP=1` path has not been exercised against a real internal mirror, the crate mirror is a placeholder, the Shipwright resources have not been validated against a live cluster, and the transfer gate is a stub. Treat the hash-checking behavior as documented tool behavior until an offline build run confirms it.*
