---
title: "Build the FastAPI image"
description: "Build the clavis-python image with cryptography and cffi compiled against the system OpenSSL, prove at runtime which libcrypto the process loaded, and compare it with a prebuilt wheel."
duration: 45 minutes
order: 11
part: "The air-gapped Python lane"
label: "Module"
kind: module
permalink: /docs/fastapi-and-openssl/
---

## Why this matters

The Java lane gets its crypto from the JDK. Python's common crypto library, `cryptography`, ships prebuilt (manylinux) wheels that carry their own copy of OpenSSL. That copy is not the RHEL OpenSSL module that holds the FIPS 140-3 validation, so crypto done through it sits outside the validated boundary even on a FIPS host. The air-gapped service in `clavis-python` builds `cryptography` and `cffi` from source against the system OpenSSL instead, and exposes an endpoint that shows which OpenSSL `cryptography` is linked to. In this module you build it, read that evidence, and compare it with what a prebuilt wheel would have given you.

{% include excalidraw.html file="openssl-boundary" alt="Left: pip install of the manylinux wheel puts cryptography's _rust.abi3.so in site-packages with OpenSSL linked inside it, outside the validated boundary. Right: --no-binary cryptography compiles the same extension against openssl-devel, and it links dynamically to /usr/lib64/libcrypto.so.3 from the openssl-libs RPM, inside the RHEL OpenSSL validated module." caption="Figure 11.1: A wheel carries its own OpenSSL; a source build links the system one" %}

## Learning objectives

- Build the image and find the lines in the log that prove `cryptography` and `cffi` were compiled.
- Confirm the runtime image carries no compiler, no build tools and no `grpcio`.
- Read `/crypto-selftest` and say which of its three pieces of evidence tells a source build from a wheel.
- Cross-check that evidence with `ldd`, `rpm` and `sha256sum`.
- Install the prebuilt wheel in a scratch environment and see the bundled OpenSSL.

## Before you start

You need `podman`, `curl` and `jq`, and `$CLAVIS_HOME` from [Start here]({{ '/docs/start-here/' | relative_url }}). Port 8080 must be free. This local build reads the public PyPI index and the Red Hat repositories; [Building with no network]({{ '/docs/transfer-gate-and-offline-build/' | relative_url }}) runs the same Containerfile with no network, from a verified transfer bundle. [Check the pins]({{ '/docs/check-the-pins/' | relative_url }}) showed that every package in `uv.lock` carries hashes, which this build enforces.

## Step 1: Build the image and keep the log

```bash
cd "$CLAVIS_HOME/clavis-python"
log=$(mktemp)
podman build --no-cache -f Containerfile -t clavis-python:dev . >"$log" 2>&1 && tail -1 "$log"
grep -oE 'Built (cffi|cryptography)==[0-9.]+|Compiling (openssl-sys|cryptography-rust) v[0-9.]+' "$log"
```

The build takes one to three minutes, most of it compiling Rust. It prints nothing until it finishes; if it fails, `tail "$log"` shows why. Expected output (the image ID differs):

```text
88c56c3ecf8555491ec612b4e9108be7c96f407156efbebd00b7366fdb171431
Built cffi==2.1.1
Compiling cryptography-rust v0.51.1
Compiling openssl-sys v0.9.118
Built cryptography==51.0.1
```

`openssl-sys` is the Rust binding that links OpenSSL. Seeing it compile means the extension was built here, against the `openssl-devel` headers installed in the build stage, and not unpacked from a wheel. The build stage installs Python 3.14, `gcc`, `cargo`, `libffi-devel` and `openssl-devel` on `ubi10/ubi`; none of it reaches the runtime image.

The install runs in a fixed order inside one `RUN`:

```bash
UVI="/opt/uv/bin/uv pip install --python $VENV_PY $FLAGS --require-hashes"
$UVI -r build/build-requirements.txt
python3.14 -I build/select-requirements.py requirements.txt cffi > cffi.txt
$UVI --no-deps --no-build-isolation --no-binary cffi -v -r cffi.txt
$UVI --no-build-isolation --no-binary cryptography -v -r requirements.txt
```

1. The build backends (`maturin`, `setuptools`, `hatchling`) install first, from a hashed list in `build-inputs/`.
2. `cffi` builds next, from source against the system `libffi`, because `cryptography`'s build needs it.
3. Everything else installs from the hashed `requirements.txt` that `uv export` produced from `uv.lock`, with `cryptography` forced to the source distribution.

`--no-build-isolation` keeps each build using the backends from step 1. Without it, the backend would create a temporary environment and fetch its own requirements, which are not hashed and are not reachable in an air gap. `--require-hashes` applies to every line, including the `cffi` block, which `select-requirements.py` copies with its `--hash` lines. A last step uninstalls the build backends so they do not ship.

## Step 2: Check what shipped

{% raw %}
```bash
podman image inspect clavis-python:dev --format 'user={{.Config.User}} entrypoint={{.Config.Entrypoint}}'
podman run --rm --entrypoint sh clavis-python:dev -c 'command -v gcc cargo || echo "no gcc, no cargo"'
podman run --rm --entrypoint python clavis-python:dev -c '
import importlib.metadata as m
names = {d.metadata["Name"].lower() for d in m.distributions()}
watch = {"grpcio", "maturin", "setuptools", "hatchling", "cryptography", "cffi", "opentelemetry-exporter-otlp-proto-http"}
print(len(names), "packages;", sorted(names & watch))'
```
{% endraw %}

Expected output:

```text
user=1001 entrypoint=[opentelemetry-instrument uvicorn clavis_python.main:app --host 0.0.0.0 --port 8080]
no gcc, no cargo
42 packages; ['cffi', 'cryptography', 'opentelemetry-exporter-otlp-proto-http']
```

The runtime stage is `ubi10/python-314-minimal` with only the virtual environment copied in, running as UID 1001. The build backends are gone. So is `grpcio`: the service exports telemetry with the OTLP HTTP exporter because `grpcio` bundles its own TLS library (BoringSSL), which would be a second crypto implementation outside the system OpenSSL. The HTTP exporter goes through the standard `ssl` module, which uses the system `libssl`. `opentelemetry-instrument` wraps the app with zero-code tracing; the collector address comes from `OTEL_EXPORTER_OTLP_ENDPOINT` at run time, and no address is baked into the image.

## Step 3: Start the service

```bash
podman run -d --rm --name clavis-python -p 8080:8080 \
  -e OTEL_TRACES_EXPORTER=none -e OTEL_METRICS_EXPORTER=none -e OTEL_LOGS_EXPORTER=none \
  clavis-python:dev
for _ in $(seq 60); do curl -sf 127.0.0.1:8080/health >/dev/null && break; sleep 1; done
curl -s 127.0.0.1:8080/health
```

Expected output, after the container ID and about ten seconds (the loop gives up after a minute and prints the container log instead):

```text
{"status":"ok"}
```

The three `OTEL_*_EXPORTER=none` settings turn telemetry export off for this local run. There is no collector on your workstation, and without them the exporter retries on shutdown long enough that `podman stop` gives up and kills the container. On the cluster, `OTEL_EXPORTER_OTLP_ENDPOINT` points at the collector instead.

Use `127.0.0.1`, not `localhost`. Uvicorn listens on IPv4 only, and on many systems `localhost` resolves to the IPv6 address first, which `podman` forwards to a port nothing is listening on, so `curl` sees the connection reset.

## Step 4: Ask which libcrypto the process loaded

```bash
curl -s 127.0.0.1:8080/crypto-selftest | jq .
```

Expected output:

```json
{
  "cryptography_openssl": "OpenSSL 3.5.10 1 Dec 2026",
  "ssl_module_openssl": "OpenSSL 3.5.10 1 Dec 2026",
  "libcrypto_loaded_from": [
    "/usr/lib64/libcrypto.so.3.5.10",
    "/usr/lib64/libssl.so.3.5.10"
  ],
  "cryptography_links": [
    "libcrypto.so.3",
    "libssl.so.3"
  ],
  "uses_system_openssl": true,
  "rsa_key_bits": 3072,
  "rsa_pkcs1v15_sha256_signature_bytes": 384,
  "sha256_usedforsecurity_true": "bac2f6523c6f5141efd27f27d0d8dd9dac561de664cc2e9961f1d81e88ae8c4b",
  "non_security_fingerprint_sha1_usedforsecurity_false": "4e7804e69bfa",
  "openssl_fips_mode_observed": false
}
```

The endpoint first generates a 3072-bit RSA key, signs the bytes `clavis` and hashes them, so OpenSSL is loaded and in use. Then it gathers three pieces of evidence, and `uses_system_openssl` is true only when all three hold:

- **The versions agree.** `cryptography_openssl` comes from `cryptography`'s own backend and `ssl_module_openssl` from Python's standard `ssl` module, which always uses the system library. A wheel's bundled OpenSSL reports its own version.
- **The extension links the system library.** `cryptography_links` lists the `libcrypto` and `libssl` entries the compiled extension declares as dynamic dependencies (`DT_NEEDED`), read from its ELF header. A wheel with OpenSSL linked inside declares none.
- **The mapped libraries are the system's.** `libcrypto_loaded_from` comes from `/proc/self/maps`, the kernel's list of files mapped into the process, and every entry must live under `/usr/lib` or `/lib`.

The third piece alone proves nothing about `cryptography`: the `ssl` module maps the system `libcrypto` into every Python process, whatever `cryptography` was built from. The first two are what tell a source build from a wheel, as the Try it section shows.

The last two hashes show the project's hashing rule. Hashes used for security are SHA-2 with `usedforsecurity=True`. A hash used only as a label passes `usedforsecurity=False`, which FIPS-mode OpenSSL allows even for SHA-1:

```python
def non_security_fingerprint(data: bytes) -> str:
    return hashlib.sha1(data, usedforsecurity=False).hexdigest()[:12]
```

`openssl_fips_mode_observed` is `false` on a workstation, which is expected; the field reports state and asserts nothing.

## Step 5: Cross-check from outside the service

```bash
podman run --rm --entrypoint sh clavis-python:dev -c '
ldd /app/.venv/lib/python3.14/site-packages/cryptography/hazmat/bindings/_rust.abi3.so | grep -E "libcrypto|libssl"
rpm -qf /usr/lib64/libcrypto.so.3'
printf clavis | sha256sum
printf clavis | sha1sum | cut -c1-12
```

Expected output (the `ldd` load addresses differ):

```text
	libssl.so.3 => /lib64/libssl.so.3 (0x00007f85fdaa4000)
	libcrypto.so.3 => /lib64/libcrypto.so.3 (0x00007f85fd55a000)
openssl-libs-3.5.10-1.el10_3.x86_64
bac2f6523c6f5141efd27f27d0d8dd9dac561de664cc2e9961f1d81e88ae8c4b  -
4e7804e69bfa
```

`ldd` resolves the compiled extension's dynamic dependencies, the same list `cryptography_links` reports, and `rpm` names the package that owns the library: `openssl-libs` from the UBI repositories (`/lib64` is a link to `/usr/lib64`). The tools agree with the endpoint, and both hashes match.

## Step 6: Check TLS

```bash
curl -s 127.0.0.1:8080/tls-selftest | jq .
podman stop clavis-python
```

Expected output:

```json
{
  "target": "loopback",
  "negotiated_protocol": "TLSv1.3",
  "cipher": "TLS_AES_256_GCM_SHA384",
  "cipher_protocol": "TLSv1.3",
  "cipher_bits": 256,
  "openssl": "OpenSSL 3.5.10 1 Dec 2026"
}
```

With no target configured, the test starts a TLS server inside the process on `127.0.0.1` with a throwaway ECDSA P-256 certificate, writes the key with mode `0600` and `O_EXCL`, and connects with a client whose minimum version is TLS 1.3 and whose hostname check is on. It needs no network, so it works in the air-gapped namespace. Setting `TLS_SELFTEST_URL` (and `TLS_SELFTEST_CA_FILE` for an internal CA) probes a real `https` endpoint instead; the target is read only from the environment, never from the request.

## Try it: install the prebuilt wheel

Install the same `cryptography` version as a manylinux wheel into a scratch environment inside the image, let that environment see the app, and run the app's own self-test against the wheel:

```bash
podman run --rm --entrypoint sh clavis-python:dev -c '
python3 -m venv /tmp/v
/tmp/v/bin/pip install -q --disable-pip-version-check --only-binary=:all: cryptography==51.0.1
echo /app/.venv/lib/python3.14/site-packages > /tmp/v/lib/python3.14/site-packages/app.pth
/tmp/v/bin/python -c "from clavis_python import crypto; r = crypto.selftest(); print(r[\"cryptography_openssl\"], r[\"cryptography_links\"], r[\"uses_system_openssl\"], sep=\"\\n\")"
ldd /tmp/v/lib/python3.14/site-packages/cryptography/hazmat/bindings/_rust.abi3.so | grep -cE "libcrypto|libssl"'
```

Expected output:

```text
OpenSSL 4.1.1 1 Dec 2026
[]
False
0
```

The `.pth` file adds the app's packages after the scratch environment's own, so the wheel's `cryptography` wins. Its OpenSSL is 4.1.1, linked inside the extension, not the system's 3.5.10; the extension declares no `libcrypto` or `libssl`, and `ldd` finds none. The check reports `False`. The system `libcrypto` is still mapped in this process, because the `ssl` module loaded it, which is why the check cannot rest on `/proc/self/maps` alone. The unit tests in `tests/test_app.py` cover the same case without a container. This is the difference `--no-binary cryptography` makes.

## Checkpoint

```bash
podman run -d --rm --name clavis-python -p 8080:8080 \
  -e OTEL_TRACES_EXPORTER=none -e OTEL_METRICS_EXPORTER=none -e OTEL_LOGS_EXPORTER=none \
  clavis-python:dev
for _ in $(seq 60); do curl -sf 127.0.0.1:8080/health >/dev/null && break; sleep 1; done
curl -sf 127.0.0.1:8080/health >/dev/null || podman logs clavis-python
curl -s 127.0.0.1:8080/crypto-selftest | jq -r '.uses_system_openssl, .cryptography_links[0]'
podman stop clavis-python
```

Expected output: the container ID, then `true` and `libcrypto.so.3`, then `clavis-python` as it stops. Next, [Building with no network]({{ '/docs/transfer-gate-and-offline-build/' | relative_url }}) runs this build on the cluster with no network, from inputs that crossed the transfer gate.

## For deeper coverage

- The `cryptography` documentation, the installation page on building from source and choosing the OpenSSL to link.
- Red Hat, *Security hardening* for RHEL 10, the chapters on FIPS mode and the system cryptographic modules.
- The uv documentation (docs.astral.sh/uv) on `uv export`, `uv pip install --require-hashes` and build isolation.
- Python's `hashlib` documentation on the `usedforsecurity` parameter.
- OpenTelemetry Python documentation on the OTLP exporters and zero-code instrumentation.
