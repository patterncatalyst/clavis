---
title: "The FastAPI service and air-gap-safe crypto"
order: 6
part: "The air-gapped Python lane"
description: "Walk the clavis-python FastAPI app and its Containerfile: why cryptography and cffi are built from source against system OpenSSL, how the self-tests prove it, and why telemetry leaves over HTTP only."
duration: 45 minutes
---

## Learning objectives

By the end of this chapter you can:

- Explain why a manylinux `cryptography` wheel sits outside the validated OpenSSL boundary.
- Read `crypto.selftest()` and say how it proves which `libcrypto` the process loaded.
- Follow the five-step install order in the `Containerfile` and say why `cffi` is built first.
- Apply the `usedforsecurity` convention to hashing in Python.
- Say why the OTLP exporter is HTTP and why `grpcio` is not installed.

## Diagram

{% include excalidraw.html file="multistage-build" alt="A multi-stage container build. A build stage on a UBI base image holds the compiler, Rust toolchain, and build tools and produces a virtual environment. Only that virtual environment is copied into a minimal runtime stage with no compiler." caption="Figure 6.1: Multi-stage build for the Python service. The compiler and Rust live only in the build stage." %}

## Why this matters

The Java lane gets its crypto from the JDK. Python has no such luxury: the common crypto library, `cryptography`, ships binary wheels that carry their own copy of OpenSSL. In a FIPS context that copy is the problem. This chapter builds the high-side service so that every native crypto path goes through the operating system's OpenSSL, and then proves it at runtime. The new idea is that "built from source" is a compliance property here and not a preference, and the service includes an endpoint that checks it.

The code is in [clavis-python](https://github.com/patterncatalyst/clavis-python): `src/clavis_python/main.py`, `crypto.py`, `tls.py`, `Containerfile`, `pyproject.toml`, `docs/FIPS.md`, and `docs/OBSERVABILITY.md`. Raw URLs follow `https://raw.githubusercontent.com/patterncatalyst/clavis-python/main/<path>`.

## The FIPS problem in one paragraph

A manylinux wheel of `cryptography` bundles a statically linked OpenSSL. That OpenSSL is not the RHEL OpenSSL module that carries the CMVP (FIPS 140-3) validation. Crypto done through the bundled copy sits outside the validated boundary, so it is a finding even when the host is in FIPS mode. Building from the source distribution links `libcrypto` and `libssl` from the UBI OpenSSL RPM instead: `openssl-devel` at build time, `openssl-libs` at runtime. `cffi` gets the same treatment against the system `libffi`, so no bundled native copy remains.

## How the code works

### The app

`main.py` is the whole HTTP surface:

```python
app = FastAPI(title="clavis-python", version="0.1.0")
_tracer = trace.get_tracer(__name__)

@app.get("/health")
def health() -> dict[str, str]:
    return {"status": "ok"}

@app.get("/crypto-selftest")
def crypto_selftest() -> dict[str, object]:
    with _tracer.start_as_current_span("crypto.selftest"):
        return crypto.selftest()

@app.get("/tls-selftest")
def tls_selftest() -> dict[str, object]:
    with _tracer.start_as_current_span("tls.selftest"):
        try:
            return tls.selftest()
        except (OSError, ValueError) as exc:
            raise HTTPException(status_code=502, detail=type(exc).__name__) from exc
```

The handlers are plain `def`, not `async def`, because the work is blocking (key generation, sockets). FastAPI runs sync handlers in a thread pool, so they do not stall the event loop. Each self-test opens a manual span so the trace shows the operation by name next to the spans that auto-instrumentation creates. The error path returns only the exception class name, not its message, so internal paths or hostnames do not leak into a response.

### `crypto.selftest()`: proving the library

`selftest()` generates a 3072-bit RSA key, signs the bytes `clavis` with PKCS#1 v1.5 and SHA-256, and takes a SHA-256 digest. Those operations exercise the OpenSSL backend. The evidence is in what it reports:

```python
paths = loaded_libcrypto_paths()
...
"cryptography_openssl": backend.openssl_version_text(),
"ssl_module_openssl": ssl.OPENSSL_VERSION,
"libcrypto_loaded_from": paths,
"uses_system_openssl": bool(paths)
    and all(p.startswith(("/usr/lib", "/lib")) for p in paths),
```

`loaded_libcrypto_paths()` reads `/proc/self/maps` and collects every mapped file whose path contains `libcrypto` or `libssl`. This is the key idea: instead of trusting how the wheel was built, ask the kernel which shared objects are in the process. A bundled OpenSSL inside a wheel would map from a path under `site-packages` (a statically linked copy would show no separate library at all, which is why `bool(paths)` is part of the check: an empty list is a failure). `uses_system_openssl` is true only when at least one library is mapped and every one lives under `/usr/lib` or `/lib`. The two version strings come from independent sources, the `cryptography` backend and the standard library `ssl` module, and should agree.

The last field, `openssl_fips_mode_observed`, is `bool(backend._fips_enabled)`. The comment is blunt: it is observed state only. On a non-FIPS host it is `false`, and that is expected.

### The hashing convention

`crypto.py` states its rules in the module docstring. Hashes used for security are SHA-2 and pass `usedforsecurity=True` explicitly. Hashes used for non-security purposes pass `usedforsecurity=False`:

```python
def non_security_fingerprint(data: bytes) -> str:
    return hashlib.sha1(data, usedforsecurity=False).hexdigest()[:12]
```

Under FIPS, OpenSSL rejects SHA-1 for security uses, but the flag tells it this call is a label and is allowed. The flag also documents intent for a reviewer reading the code. The rule is that MD5 and SHA-1 never appear without it, and never for a security purpose.

### `tls.selftest()`: no network by default

The TLS test defaults to an in-process loopback server, which keeps it usable in an air-gapped namespace. `_loopback()` calls `self_signed_cert()` (an ephemeral ECDSA P-256 certificate valid for one hour with a `localhost` SAN), writes the key with `os.O_CREAT | os.O_EXCL` and mode `0o600` so another process cannot pre-create or read it, and starts a server thread on `127.0.0.1` port 0. The client context comes from `_context()`, which sets `minimum_version = TLSv1_3`. `_describe()` reports `tls.version()`, the cipher tuple, and `ssl.OPENSSL_VERSION`.

The context helper is where the TLS floor is set, and the loopback client trusts only the ephemeral certificate it just made:

```python
def _context(ca_file: str | None) -> ssl.SSLContext:
    ctx = ssl.create_default_context(cafile=ca_file)
    ctx.minimum_version = ssl.TLSVersion.TLSv1_3
    return ctx
```

The client connects with `server_hostname="localhost"`, so hostname verification is on even for the loopback case. The server thread accepts one connection and reads one byte, which is enough to complete the handshake. A temporary directory holds the certificate and key and is removed when the `with` block exits.

To probe a real endpoint such as the internal registry, set `TLS_SELFTEST_URL` (and optionally `TLS_SELFTEST_CA_FILE` for an internal CA). The target is read only from the environment and never from the request, so the endpoint cannot be used for server-side request forgery. `_remote()` additionally rejects anything but an `https` URL with a hostname.

## The Containerfile, stage by stage

Both base images are pinned by digest. The build stage is `ubi10/ubi`; the runtime stage is `ubi10/python-314-minimal`.

**Build stage.** `dnf install` brings Python 3.14 and its headers, `gcc`, `libffi-devel`, `openssl-devel`, `cargo`, and `pkg-config`. Rust is there because current `cryptography` has a Rust core. None of it ships. `COPY build-inputs/ ./build/` stages the hash-pinned build tools; [Building with no network]({{ '/docs/07-building-with-no-network/' | relative_url }}) explains that directory. `uv` itself is bootstrapped into `/opt/uv` from `build/uv-bootstrap.txt` with `--require-hashes`, so even the installer is verified.

`uv export --frozen --no-dev --no-emit-project --format requirements-txt` turns `uv.lock` into a hashed `requirements.txt`. Then one `RUN` performs the install in a fixed order:

1. Install build tools (`maturin`, `setuptools`, `hatchling` and their dependencies) from `build/build-requirements.txt`, hashed.
2. Use `select-requirements.py` to extract only the `cffi` block, then install it with `--no-deps --no-build-isolation --no-binary cffi`.
3. Install the full hashed set with `--no-build-isolation --no-binary cryptography`. `cffi` is already present, so `cryptography`'s build finds it.
4. Install the app itself with `--no-deps`.
5. Uninstall the build tools so they do not reach the venv that is copied out.

The install step itself is a single shell block. The first lines pick the index flags from `AIRGAP`, and the rest are the five steps:

```bash
UVI="/opt/uv/bin/uv pip install --python $VENV_PY $FLAGS --require-hashes"
$UVI -r build/build-requirements.txt
python3.14 -I build/select-requirements.py requirements.txt cffi > cffi.txt
$UVI --no-deps --no-build-isolation --no-binary cffi -v -r cffi.txt
$UVI --no-build-isolation --no-binary cryptography -v -r requirements.txt
```

`select-requirements.py` prints the named package's block from the hashed file, including its indented `--hash` lines, so the `cffi` install is still hash-checked. `--no-deps` is safe there because the full set follows. The `AIRGAP` switch that fills `$FLAGS` is covered in the next chapter.

`--no-build-isolation` matters: without it, the build backend would create a temporary environment and fetch its own requirements, which are not hashed and in an air gap are not reachable. With it, the build uses the tools installed in step 1. `--no-binary` forces the sdist for exactly the two packages that carry native code. Other packages may still come as wheels, but they are pure Python or have no crypto of their own, and every file is still hash-checked.

**Runtime stage.** The final stage copies only `/app/.venv`. A venv is not relocatable, so it is built at `/app/.venv` and runs there. Environment defaults set `OTEL_SERVICE_NAME`, `OTEL_EXPORTER_OTLP_PROTOCOL=http/protobuf`, and log correlation. The process runs as UID 1001 and starts through `opentelemetry-instrument uvicorn clavis_python.main:app`, so zero-code instrumentation wraps the app. The OTLP endpoint is read from `OTEL_EXPORTER_OTLP_ENDPOINT`; no address is in the image.

## HTTP-only OTLP

`pyproject.toml` depends on `opentelemetry-exporter-otlp-proto-http` and not on the gRPC exporter. The reason is stated in `docs/OBSERVABILITY.md`: `grpcio` bundles its own TLS library (BoringSSL), which would be a second crypto implementation outside the system OpenSSL boundary. The HTTP exporter goes through `requests` and `urllib3` over the standard `ssl` module, which uses the system `libssl`. The cost is that OTLP over HTTP is somewhat less efficient than gRPC. The gain is that telemetry cannot reintroduce the problem the rest of the build removes.

## Build, run, observe

```bash
git clone https://github.com/patterncatalyst/clavis-python && cd clavis-python
podman build -f Containerfile -t clavis-python:dev .
podman run --rm -p 8080:8080 clavis-python:dev
curl -s localhost:8080/crypto-selftest
```

Local builds run online; `scripts/verify-local.sh` automates build, run, and probe. In the response, expect `libcrypto_loaded_from` to list a path such as `/usr/lib64/libcrypto.so.3`, `uses_system_openssl` to be `true`, and `openssl_fips_mode_observed` to be `false` on a non-FIPS host. `/tls-selftest` should report `TLSv1.3`.

## Fragile bits

- `uses_system_openssl` depends on the path prefix. An image that installs OpenSSL somewhere other than `/usr/lib` or `/lib` would report `false` even when the library is the system one.
- `/proc/self/maps` lists only libraries already mapped. The endpoint calls RSA and hashing first so `libcrypto` is loaded before the read.
- The `uv pip uninstall` list in step 5 is a fixed set of names. If a new build backend appears in `build-requirements.txt`, it must be added or it ships in the runtime venv.
- The venv path `/app/.venv` appears in the build stage, the `COPY`, and the `PATH`. Changing it in one place breaks the others.
- `backend._fips_enabled` is a private attribute of `cryptography`, so it can change between releases.

## Cross-check

Run `ldd` on the compiled extension inside the image:

```bash
podman run --rm --entrypoint sh clavis-python:dev -c \
  'ldd /app/.venv/lib/python3.14/site-packages/cryptography/hazmat/bindings/_rust*.so | grep -E "libcrypto|libssl"'
```

The extension should resolve to `/usr/lib64/libcrypto.so.3`. If a wheel had been installed, `ldd` would show no `libcrypto` dependency because OpenSSL would be linked inside the object. That is an independent confirmation of what `/proc/self/maps` reports.

## What you learned

- `--no-binary cryptography` and `--no-binary cffi` keep native crypto inside the system OpenSSL boundary, and the service proves it by reading `/proc/self/maps`.
- Install order matters: build tools, then `cffi`, then everything else, with `--no-build-isolation` so nothing is fetched at build time.
- Mark every non-security hash `usedforsecurity=False`, and keep SHA-1 and MD5 out of security paths.
- HTTP OTLP keeps `grpcio`, and its bundled TLS, out of the image.

The next chapter removes the network entirely and shows how the same build runs from mirrors.

## For deeper coverage

- The `cryptography` project documentation on building from source and on the OpenSSL backend.
- Red Hat documentation on RHEL cryptographic modules and FIPS 140-3 status.
- uv documentation on `uv export`, `uv pip install`, and `--require-hashes`.
- OpenTelemetry Python documentation on the OTLP exporters and zero-code instrumentation.

---

*Verification status: <span class="status status--unverified">unverified</span>.
The image builds online, `cryptography` compiles against `/usr/lib64/libcrypto.so.3`, and `/crypto-selftest` and `/tls-selftest` return the expected fields on a non-FIPS workstation. The `ldd` cross-check is a suggested independent method and has not been run; adjust the glob if the extension filename differs. Not yet verified: that the OpenSSL FIPS provider is active at runtime, that non-approved algorithms are rejected, and that the node's OpenSSL is the validated build. Those need a FIPS-enabled cluster.*
