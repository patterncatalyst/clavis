---
title: "FIPS: provable and deferred"
order: 11
part: Supply-chain integrity
description: "Separate what a local OpenShift cluster can prove from what only a FIPS-enabled cluster can, why the images bundle no crypto, and how a TLS named-group default breaks every handshake under a FIPS filter."
duration: 35 minutes
---

## Learning objectives

By the end of this chapter you can:

- Sort a FIPS-related claim into provable on a local cluster or needing a FIPS-enabled cluster.
- Explain why a bundled cryptographic library breaks a validated-module claim.
- Describe how both lanes keep crypto out of the image.
- Explain the `jdk.tls.namedGroups` setting, what failure it prevents, and why it is a JVM option and not a security property.

## Diagram

{% include excalidraw.html file="crc-vs-fips-split" alt="Two columns. Left: provable on OpenShift Local, covering build, sign, scan, deliver and observe. Right: needs a FIPS-enabled cluster, covering the active FIPS module, the Java TLS handshake, and the no-bundled-crypto claim" caption="Figure 11.1: What a local cluster can show and what it cannot." %}

## Why this matters

A reference build for FIPS environments invites a loose claim: "it is FIPS compliant". That sentence is not supportable from a laptop cluster, and this tutorial does not make it. A local OpenShift cluster cannot run in FIPS mode, so any property that depends on the FIPS provider being active is unobserved here. The useful thing to do is draw the line precisely, so you know what has been shown and what remains to be shown.

The sources are `docs/FIPS.md` in [clavis-python](https://github.com/patterncatalyst/clavis-python) and the `Containerfile` in [clavis-java](https://github.com/patterncatalyst/clavis-java).

## What a local cluster can prove

These are properties of files and pipeline behaviour, and they hold regardless of the host's FIPS state:

- The image builds from a Red Hat base image only, with no vendored crypto wheels or jars. This is a static check on the Containerfile and the lock file.
- The build, SBOM, scan, signing, delivery, and observability steps run end to end.
- The Python service links the system OpenSSL. `/crypto-selftest` reports the library paths, and the local run shows `/usr/lib64/libcrypto.so.3`.
- TLS 1.3 negotiates between the services.

## What needs a FIPS-enabled cluster

- That the OpenSSL FIPS provider is active at runtime. The Python self-test reports `openssl_fips_mode_observed`, which is `false` on a non-FIPS host, as expected.
- That non-approved algorithms, such as MD5 or SHA-1 for signatures, are rejected.
- That the system OpenSSL on the running node is the validated build. Validation status depends on the exact RHEL module version, so it is a fact about the node, not about the image.
- The Java TLS behaviour described below, which only fails under the Red Hat FIPS filter.

Each of these is a claim the build makes possible. None is a claim the build can demonstrate by itself.

## No bundled crypto

FIPS 140 validation is granted to a specific cryptographic module at a specific version, listed in the NIST Cryptographic Module Validation Program. A library you compile into your image is not that module. If an application ships its own OpenSSL or BoringSSL, the cryptography it does is outside the validated boundary, however correct the code is.

Both lanes therefore take their crypto from the base image and add none.

**Java.** The `Containerfile` header states the rule: no crypto provider is bundled, and TLS and digests come from the JDK in the Red Hat runtime image, which is FIPS-capable. The Quarkus fast-jar layout is used instead of an uber-jar, so no provider jar is repackaged into the application.

**Python.** `docs/FIPS.md` lists the specific measures:

- `cryptography` and `cffi` are built from source with `--no-binary` against the UBI 10 system OpenSSL and libffi. A prebuilt manylinux `cryptography` wheel carries its own OpenSSL, which would sit outside the module boundary.
- Security hashing uses SHA-2 with `usedforsecurity=True`. Hashing that is not a security function passes `usedforsecurity=False`. No MD5 or SHA-1 is used for security purposes.
- The OTLP exporter uses HTTP over the system `ssl` module. The gRPC exporter is not installed, because `grpcio` bundles BoringSSL.

The `--no-binary` rule is what makes the air-gapped build interesting. It needs a compiler and headers in the build stage, which the multi-stage build provides while keeping them out of the runtime image.

## The TLS named-groups behaviour

This is the one place where a default in a recent JDK collides with FIPS mode. The Containerfile comment describes it:

> JEP 527 adds hybrid post-quantum key exchange (X25519MLKEM768, plus the SecP*MLKEM variants) to the default TLS 1.3 named-group list. When the JVM runs in Red Hat FIPS mode, RedHatFIPSFilter rejects the ML-KEM-768 algorithm and the JDK's NamedGroup class initialiser throws NoSuchAlgorithmException for "ML-KEM-768".

Read that as a chain of events. The JDK builds its list of supported named groups when the `NamedGroup` class initialises. The new default list includes a hybrid group that depends on ML-KEM-768. Under FIPS mode a Red Hat filter refuses that algorithm. The refusal is an exception thrown from static initialisation. Because the failure is in class initialisation, not in negotiation of one group, it breaks every TLS 1.3 handshake in the process. A service that never wanted post-quantum key exchange cannot make an outbound TLS call at all.

The fix is to state the groups explicitly, using classical groups that FIPS approves:

```dockerfile
ENV JAVA_TOOL_OPTIONS="-Djdk.tls.namedGroups=secp256r1,secp384r1,secp521r1,ffdhe2048,ffdhe3072,ffdhe4096,ffdhe6144,ffdhe8192"
```

Three details matter.

First, the list leaves out every ML-KEM hybrid, and it also leaves out `x25519` and `x448`, which are not approved for key agreement. That explains why the list is not "the default minus one entry".

Second, `jdk.tls.namedGroups` is a system property, not a `java.security` property. A `java.security` drop-in file cannot carry it. `JAVA_TOOL_OPTIONS` is read by the JVM at startup, before any application class loads, so the setting is in place before `NamedGroup` initialises.

Third, a native-image build would need the same exclusion at build time, because static initialisation can run while the image is built. Native builds are not part of this iteration, and the Containerfile notes the work to do.

The Python lane has a related note rather than a fix. OpenSSL 3.5 offers the X25519MLKEM768 hybrid by default and this lane has not changed that default.

Under FIPS this also fixes the scope of post-quantum work. ML-KEM key exchange is not available to the application while the filter is active, so the images do not offer in-app post-quantum TLS. The pin is the correct state for a FIPS target today, and it is revisited when the FIPS module and the JDK agree on ML-KEM.

The setting is a workaround, marked in the Containerfile for removal once the upstream interaction between the filter and `NamedGroup` is fixed. Neither the failure without it nor the success with it has been observed, because both need a FIPS host.

## What is provable where

| Claim | Where it can be shown |
|---|---|
| No vendored crypto in the image | Local, static check |
| Crypto links the system OpenSSL | Local, runtime self-test |
| TLS 1.3 negotiates | Local |
| FIPS provider active at runtime | FIPS cluster |
| Non-approved algorithms rejected | FIPS cluster |
| Java handshake succeeds with the named-group list and fails without it | FIPS cluster |
| System OpenSSL is the validated build | FIPS cluster, per node |

## What you learned

- A local cluster can show how the image is built and what it links. Only a FIPS-enabled cluster can show that the FIPS provider is active and enforcing.
- Validation attaches to the base image's module, so the images add no crypto and build `cryptography` against the system OpenSSL.
- A default named-group list that includes ML-KEM hybrids breaks every TLS 1.3 handshake under the Red Hat FIPS filter. Pinning `jdk.tls.namedGroups` through `JAVA_TOOL_OPTIONS` avoids it.

The next part moves onto the cluster and begins with bootstrapping the platform that these pipeline tasks run on.

## For deeper coverage

- The NIST Cryptographic Module Validation Program, for how modules and versions are listed.
- Red Hat's documentation on FIPS mode in RHEL and in OpenJDK.
- OpenJDK JEP 527 on hybrid key exchange in TLS 1.3.
- The OpenSSL 3 documentation on the FIPS provider.

---

*Verification status: <span class="status status--unverified">unverified</span>. The static claims and the local self-tests have been run. Every item in the FIPS-cluster column is unobserved: the provider being active, rejection of non-approved algorithms, and the Java handshake with and without the named-group pin.*
