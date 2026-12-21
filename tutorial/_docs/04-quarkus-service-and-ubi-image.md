---
title: "The Quarkus service and its UBI image"
order: 4
part: "The connected Java lane"
description: "Walk the clavis-java service, its two self-test endpoints, and the multi-stage UBI 10 / OpenJDK 25 Containerfile, including the jdk.tls.namedGroups exclusion that keeps TLS 1.3 working under FIPS."
duration: 40 minutes
---

## Learning objectives

By the end of this chapter you can:

- Explain why the service exposes `/crypto-selftest` and `/tls-selftest` and what each one reports.
- Read the `TlsProbe` ServerHello parser and say why the negotiated key-exchange group has to be read off the wire.
- Describe each stage of the `Containerfile` and why the runtime stage carries no build tools.
- State why `jdk.tls.namedGroups` excludes `X25519MLKEM768` under FIPS, and why the property is set through `JAVA_TOOL_OPTIONS`.
- Separate what this chapter's checks prove on a laptop from what needs a FIPS host.

## Diagram

{% include excalidraw.html file="multistage-build" alt="A multi-stage container build. A build stage on a UBI base image holds the compiler and build tools and produces the application artifacts. Only those artifacts are copied into a minimal runtime stage, which ships without the compiler or build tools." caption="Figure 4.1: Multi-stage build. The build stage compiles; the runtime stage only runs." %}

## Why this matters

The remediation loop starts on the connected side. Before an image can be signed, scanned, or carried across an air gap, something has to produce it, and that something has to make a claim a reviewer can check: which crypto provider answered, which TLS group was negotiated, which base image it stands on. This chapter builds that artifact. The new idea is that the service is small and self-describing. It does two jobs well enough to be probed and reports what the JVM is doing instead of asserting a compliance state.

The code is in the [clavis-java](https://github.com/patterncatalyst/clavis-java) repository. The files discussed here are `src/main/java/dev/clavis/CryptoSelfTestResource.java`, `TlsProbe.java`, `TlsSelfTestResource.java`, `src/main/resources/application.properties`, `scripts/entrypoint.sh`, and `Containerfile`. Raw URLs follow the pattern `https://raw.githubusercontent.com/patterncatalyst/clavis-java/main/<path>`.

## The shape of the service

The `pom.xml` imports the Quarkus BOM (3.40 line) and compiles with `maven.compiler.release` set to 25. Four runtime extensions carry the whole service:

| Extension | Job |
|---|---|
| `quarkus-rest-jackson` | JAX-RS endpoints with JSON serialization |
| `quarkus-smallrye-health` | `/q/health/live`, which the TLS probe also uses as a harmless loopback target |
| `quarkus-opentelemetry` | traces, metrics, logs over OTLP |
| `quarkus-micrometer-opentelemetry` | JVM and HTTP server meters bridged to OTLP |

There is no crypto extension and no bundled provider. Every digest and every handshake goes through the JDK in the runtime image. That is the point: the only crypto in the process is the one the platform ships, so what the platform's FIPS configuration does is what the service does.

## How the code works

### `/crypto-selftest`: report, do not assert

`CryptoSelfTestResource` is a JAX-RS resource at `/crypto-selftest` that returns a Java `record` named `Result`. The records are the data structures here, and each has one job:

```java
public record ProviderInfo(String name, String version, String info) { ... }

public record Result(
        String digestAlgorithm, String digestInput, String digestHex,
        ProviderInfo digestProvider,
        String secureRandomAlgorithm, ProviderInfo secureRandomProvider,
        int randomBytesDrawn, boolean randomNotAllZero,
        List<String> installedProviders,
        String redHatFipsProperty, String javaVersion) {}
```

`ProviderInfo` exists because the interesting fact about a digest is not the hex string but which `java.security.Provider` computed it. `Result` pairs each operation with the provider that served it. Records give immutable, serializable shapes with no boilerplate, and Jackson writes them straight to JSON.

The handler does four things:

1. `MessageDigest.getInstance("SHA-256")` hashes the constant `clavis-crypto-selftest`. SHA-256 is chosen because it is FIPS-approved; the fixed input means the output is a known value. The unit test compares against a digest computed independently with `sha256sum`, so a wrong answer cannot hide behind a wrong implementation.
2. `new SecureRandom()` draws 32 bytes. The test sets `randomNotAllZero` by OR-ing every byte. An all-zero buffer would mean the DRBG is broken. The buffer is then wiped with `Arrays.fill(buf, (byte) 0)` so the sample does not linger on the heap.
3. `md.getProvider()` and `sr.getProvider()` are captured, not assumed. This is the observable that changes under FIPS: a FIPS-configured Red Hat JDK serves these from a different provider chain than a stock one.
4. `System.getProperty("com.redhat.fips", "unset")` is reported verbatim. The class comment states it: it does not assert FIPS mode, it reports what the JVM is using. An endpoint that returned `"fips": true` from a config flag would be a claim; one that returns the provider list is evidence.

### `/tls-selftest`: why the group is read off the wire

`TlsSelfTestResource` is thin. It reads `clavis.tls.target-url` (default: this service's own HTTPS listener at `https://localhost:8443/q/health/live`), calls `TlsProbe.handshake`, and maps any exception to a 502 with the exception class and message. The target comes from configuration, never from the request, so the endpoint cannot be steered at an arbitrary host.

`TlsProbe` carries the real work. JSSE's `SSLSession` reports the protocol and cipher suite, but it does not report the negotiated key-exchange group. The group is the thing the FIPS problem is about, so the probe has to find it another way. It wraps the connection in a `TeeSocket`:

```java
static final class TeeSocket extends Socket {
    private final ByteArrayOutputStream cap = new ByteArrayOutputStream();
    private static final int LIMIT = 16 * 1024;
    ...
}
```

`TeeSocket` overrides `getInputStream()` to return a `FilterInputStream` that copies the first 16 KiB of bytes read from the server into `cap`. The limit bounds memory: a handshake flight is a few kilobytes, and a hostile peer cannot make the probe buffer an unbounded stream. The probe then layers the TLS stack on top with `ctx.getSocketFactory().createSocket(raw, host, port, true)`, so the JSSE handshake runs normally while the tee records the plaintext ServerHello.

The handshake setup is strict. `SSLContext.getInstance("TLSv1.3")` and `params.setProtocols(new String[] {"TLSv1.3"})` refuse anything older. `setEndpointIdentificationAlgorithm("HTTPS")` turns on hostname verification, so the self-signed loopback certificate has to carry a matching SAN. Without that line the probe would accept any certificate for any name.

`serverHelloGroup` then parses RFC 8446 section 4.2.8 by hand. It walks TLS records (type, version, length), selects handshake records (type 22) whose first byte is `2` (`server_hello`), skips the fixed header, 32-byte random, session ID, cipher suite and compression byte, and scans the extension list for type `0x0033` (`key_share`). The two bytes after the extension header are the selected group ID. The core of it:

```java
int q = rec + 4 + 2 + 32; // header, legacy_version, random
q += 1 + (b[q] & 0xff) + 2 + 1; // session id, cipher suite, compression
...
if (et == 0x0033 && el >= 2 && q + 6 <= b.length && el != 2) { // key_share; len 2 = HRR
    result = u16(b, q + 4);
}
q += 4 + el;
```

The parser can only read the ServerHello because TLS 1.3 sends it in the clear. Everything after it is encrypted and arrives in application-data records (type 23), which the type check skips. The loop conditions check offsets against the buffer length, since the bytes come from a remote peer, and a parse that finds nothing returns `-1`, which `groupName` reports as `unknown` instead of guessing. Two more details matter:

- A `key_share` of length 2 is a HelloRetryRequest, which carries only a group ID and no key; the check `el != 2` skips it so the result is the group of the real ServerHello.
- Group IDs map to names through the `GROUPS` table, including the post-quantum hybrids (`0x11ec` is `X25519MLKEM768`). Unknown IDs print as hex rather than being hidden behind a default.

The trust store is also worth reading. `trustManagers()` loads a PKCS12 file when `clavis.tls.trust-store-path` is set and falls back to the JVM default store otherwise. The password char array is zeroed in a `finally` block.

### Wiring the loopback listener

`application.properties` enables an HTTPS port (`quarkus.http.ssl-port=8443`) and sets `quarkus.http.ssl.protocols=TLSv1.3,TLSv1.2`. No key material is in the repository or the image. `scripts/entrypoint.sh` mints an ephemeral self-signed PKCS12 at container start when no operator-supplied keystore path is set:

```bash
CLAVIS_TLS_PW="$CLAVIS_TLS_PW" keytool -genkeypair -alias clavis \
  -keyalg EC -groupname secp256r1 -sigalg SHA256withECDSA -validity 30 \
  -dname "CN=localhost" -ext "SAN=dns:localhost,ip:127.0.0.1" \
  -storetype PKCS12 -keystore "$tls_dir/tls.p12" -storepass:env CLAVIS_TLS_PW
```

Each choice has a reason. `-storepass:env` keeps the password out of the process table, where `ps` would show it on a command line. The directory is `mktemp -d` with mode 700. The key is ECDSA on `secp256r1`, a FIPS-approved curve, so even the throwaway certificate does not need a non-approved algorithm. The same keystore is exported as the trust store for the loopback self-call, so the probe trusts exactly the certificate it just created and nothing else. In a cluster, a mounted Secret sets `QUARKUS_TLS_KEY_STORE_P12_PATH` and the minting branch is skipped. The script ends with `exec` into the UBI `run-java.sh` launcher so the launcher replaces the shell as the container's main process and receives signals directly.

## The multi-stage Containerfile

The `Containerfile` has two stages, and both base images are referenced by digest, not by tag. A tag moves; a digest names exactly one image. The tag-to-digest table is in the repository's `docs/SURVEY.md`.

**Stage 1, build.** `FROM registry.access.redhat.com/ubi10/openjdk-25@sha256:...` brings a JDK and Maven. The `USER 0` then `chown 185:0 /build` then `USER 185` sequence creates the work directory as root, hands it to the image's unprivileged user, and drops back, so the build itself never runs as root. `COPY pom.xml` comes before `COPY src`, but there is no separate dependency-resolution step between them, so Maven's downloads happen inside the single `mvn` layer and are not cached when source changes. Adding a `mvn dependency:go-offline` line after the `pom.xml` copy would give the cache that ordering suggests. `mvn -B -ntp package -DskipTests -Dmaven.javadoc.skip=true` builds the Quarkus fast-jar layout; tests run in `mvn verify` outside the image build.

**Stage 2, runtime.** `ubi10/openjdk-25-runtime` has a JRE and no compiler. Four `COPY --from=build` lines bring `lib/`, the launcher jars, `app/`, and `quarkus/` from `target/quarkus-app/` into `/deployments/`, each with `--chown=185`. This is the fast-jar layout: dependency jars sit in `lib/` as a separate layer, so a source-only change rewrites only the small `app/` layer. The entrypoint script is copied with `--chmod=0555`, read and execute only, so the running user cannot rewrite it. The stage runs as `USER 185` and exposes 8080 and 8443. Three `ENV` lines and the entrypoint finish it:

```dockerfile
ENV JAVA_OPTS_APPEND="-Dquarkus.http.host=0.0.0.0 -Djava.util.logging.manager=org.jboss.logmanager.LogManager"
ENV JAVA_APP_JAR="/deployments/quarkus-run.jar"
ENTRYPOINT ["/deployments/entrypoint.sh"]
```

`JAVA_APP_JAR` tells the UBI launcher which jar to run. `JAVA_OPTS_APPEND` binds the listener to all interfaces so the container port is reachable and selects the JBoss log manager that Quarkus expects. Because the entrypoint is `entrypoint.sh`, not the launcher, the keystore minting runs before the JVM starts.

Nothing the build needed, Maven, the local repository, the compiler, `pom.xml`, survives into the final image. That is the attack-surface argument in Figure 4.1: a scanner sees fewer packages, and an attacker who lands in the container has fewer tools.

## The FIPS TLS 1.3 workaround

The last block of the `Containerfile` is the one that needs the most explanation.

```dockerfile
ENV JAVA_TOOL_OPTIONS="-Djdk.tls.namedGroups=secp256r1,secp384r1,secp521r1,ffdhe2048,ffdhe3072,ffdhe4096,ffdhe6144,ffdhe8192"
```

**The failure.** JEP 527 adds hybrid post-quantum key exchange to the default TLS 1.3 named-group list: `X25519MLKEM768` and the `SecP*MLKEM` variants. When the JVM runs in Red Hat FIPS mode, `RedHatFIPSFilter` rejects the `ML-KEM-768` algorithm. The JDK's `NamedGroup` class initializes its table in a static initializer, and that initializer throws `NoSuchAlgorithmException` for `ML-KEM-768`. Because the failure is in static init, it is not limited to the hybrid group: every TLS 1.3 handshake in the process fails, including ones that would have used a plain P-256 exchange.

**The fix.** Set `jdk.tls.namedGroups` to an explicit list of classical, FIPS-approved groups: three NIST curves and the finite-field groups. The list leaves out every ML-KEM hybrid. It also leaves out `x25519` and `x448`, which are not approved for key agreement. The static initializer then never sees an ML-KEM group.

**Why `JAVA_TOOL_OPTIONS`.** `jdk.tls.namedGroups` is a system property, not a `java.security` property, so a `java.security` drop-in file cannot carry it. `JAVA_TOOL_OPTIONS` is read by the JVM at startup before any application class initializes, which is early enough to beat the static initializer. The tradeoff is visibility: the property now shows up in every JVM tool output and every child JVM. `TlsProbe` reports `System.getProperty("jdk.tls.namedGroups", ...)` in its result, so `/tls-selftest` shows the exclusion list the process is really running with.

**What it costs.** The service gives up post-quantum hybrid key exchange for now. That is the trade: working FIPS TLS today against hybrid groups later. The comment in the `Containerfile` marks the exclusion for removal once the upstream filter and `NamedGroup` interaction is fixed. It also records that a native-image build would need the same flag at build time, because static initialization can run during image build. Native is not part of this build.

## Build, run, observe

```bash
git clone https://github.com/patterncatalyst/clavis-java && cd clavis-java
mvn verify
podman build -f Containerfile -t clavis-java:dev .
podman run --rm -p 8080:8080 clavis-java:dev
curl -s localhost:8080/crypto-selftest
curl -s localhost:8080/tls-selftest
```

Expect `/crypto-selftest` to return the digest `6c423b5a...90ce`, a provider name for each operation, and `redHatFipsProperty` as `unset` on a non-FIPS host. Expect `/tls-selftest` to return `"protocol": "TLSv1.3"` and a `namedGroup` from the allowed list, typically `secp256r1`. `configuredNamedGroups` echoes the exclusion list. The `mvn verify` run includes `SelfTestResourceTest`, which asserts the known digest and that the handshake negotiates TLS 1.3.

## Cross-check

Compute the same digest outside the JVM:

```bash
printf 'clavis-crypto-selftest' | sha256sum
```

The result must match `digestHex`. For the TLS side, run `openssl s_client -connect localhost:8443 -tls1_3 -groups secp256r1` against the running container and compare the reported group with `namedGroup`. Two independent tools agreeing is what separates a probe that works from one that merely returns plausible text.

## What you learned

- The service reports what the JVM is using instead of asserting compliance; `TlsProbe` reads the negotiated group from the ServerHello because JSSE does not expose it.
- The `Containerfile` splits build and runtime on UBI 10 by digest, runs as UID 185, and ships only the fast-jar artifacts.
- `jdk.tls.namedGroups` removes ML-KEM hybrids because FIPS mode makes the JDK's static group table fail for all TLS 1.3 traffic. It must go through `JAVA_TOOL_OPTIONS` to be early enough.

The next chapter shows how Shipwright builds this image on the cluster and how a Tekton pipeline gates it.

## For deeper coverage

- Quarkus guides: the REST, OpenTelemetry, and TLS registry guides at quarkus.io/guides.
- RFC 8446, *The Transport Layer Security (TLS) Protocol Version 1.3*, section 4.2.8 (Key Share) and section 4.1.4 (HelloRetryRequest).
- JEP 527, hybrid key exchange for TLS 1.3, on openjdk.org.
- Red Hat documentation for UBI 10 OpenJDK images and for configuring FIPS mode on RHEL.

---

*Verification status: <span class="status status--unverified">unverified</span>.
The service, unit tests, and image build were exercised on a non-FIPS workstation. The `jdk.tls.namedGroups` failure and its fix need a FIPS-enabled host to reproduce; no FIPS run has been captured yet. `/crypto-selftest` on a FIPS host should show a different provider chain and `com.redhat.fips` set; confirm both before relying on this chapter's FIPS claims.*
