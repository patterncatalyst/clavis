---
title: "Build the Quarkus image"
description: "Build the clavis-java image on its pinned UBI 10 bases, run it, and check its two self-tests against sha256sum and openssl, including the TLS group setting that keeps TLS 1.3 working under FIPS."
duration: 40 minutes
order: 5
part: "The connected Java lane"
label: "Module"
kind: module
permalink: /docs/build-the-quarkus-image/
---

## Why this matters

Before an image can be scanned, signed or carried anywhere, something has to build it, and a reviewer has to be able to ask it what it is doing. The Java service in `clavis-java` is a small Quarkus app with two endpoints that report which crypto provider answered and which TLS group was negotiated. It reports what the JVM is doing rather than asserting a compliance state. In this module you build it on the pinned bases from [Check the pins]({{ '/docs/check-the-pins/' | relative_url }}), run it, and confirm both reports with tools outside the JVM.

{% include excalidraw.html file="multistage-build" alt="A multi-stage container build. A build stage on a UBI base image holds the compiler and build tools and produces the application artifacts. Only those artifacts are copied into a minimal runtime stage, which ships without the compiler or build tools." caption="Figure 5.1: The build stage compiles; the runtime stage only runs" %}

## Learning objectives

- Build the image with `podman` and say what each stage contributes.
- Confirm that the runtime image runs unprivileged and carries no build tools.
- Read `/crypto-selftest` and match its digest with `sha256sum`.
- Read `/tls-selftest` and match its TLS group with `openssl s_client`.
- Explain why `jdk.tls.namedGroups` leaves out `X25519MLKEM768`, and watch what the JVM picks without it.

## Before you start

You need `podman`, `curl`, `jq` and `openssl`, and `$CLAVIS_HOME` from [Start here]({{ '/docs/start-here/' | relative_url }}). Ports 8080 and 8443 must be free on your workstation. The build downloads Maven dependencies and Red Hat errata, so it needs network access; the cluster builds in later modules use the same Containerfile.

## Step 1: Build the image

```bash
cd "$CLAVIS_HOME/clavis-java"
podman build --pull --no-cache -f Containerfile -t clavis-java:dev .
```

The build takes about a minute. Its last two lines name the image and print its ID (yours differs):

```text
Successfully tagged localhost/clavis-java:dev
69c77ba2927621e72ba0a86bf764b5d6e3f5d831cea26ff806b4ddda6636db7b
```

The log shows the two stages. The build stage (`[1/2]`) starts from the pinned `openjdk-25` image and runs `mvn -B -ntp package`, which produces the Quarkus fast-jar layout under `target/quarkus-app/`: dependency jars in `lib/` and the application in `app/`, so a source-only change rewrites only the small layer. The runtime stage (`[2/2]`) starts from `openjdk-25-runtime`, a JRE with no compiler, and its fourth step upgrades packages that Red Hat fixed after the pinned build:

```text
[2/2] STEP 4/15: RUN microdnf -y upgrade --refresh --setopt=install_weak_deps=0 && microdnf clean all
 Upgrading:         8 packages
```

The count changes as errata ship. `--no-cache` makes sure that step runs every time; the scan gate in [The scan gate]({{ '/docs/scan-gate/' | relative_url }}) fails an image with a fixable Important or Critical CVE, and a base image can lag its own errata by days.

There is no crypto library in `pom.xml`. Every digest and every handshake goes through the JDK in the runtime image, so what the platform's FIPS configuration does is what the service does. If you have JDK 25 and Maven 3.9 installed, `mvn -B -ntp verify` runs the four tests in `SelfTestResourceTest`, which assert the known digest and a TLS 1.3 handshake.

## Step 2: Check what shipped

{% raw %}
```bash
podman image inspect clavis-java:dev \
  --format 'user={{.Config.User}} entrypoint={{.Config.Entrypoint}} ports={{.Config.ExposedPorts}}'
podman run --rm --entrypoint sh clavis-java:dev -c 'command -v mvn javac || echo "no mvn, no javac"'
scripts/verify-image.sh clavis-java:dev
```
{% endraw %}

Expected output:

```text
user=185 entrypoint=[/deployments/entrypoint.sh] ports=map[8080/tcp:{} 8443/tcp:{}]
no mvn, no javac
image env: JAVA_TOOL_OPTIONS=-Djdk.tls.namedGroups=secp256r1,secp384r1,secp521r1,ffdhe2048,ffdhe3072,ffdhe4096,ffdhe6144,ffdhe8192
OK
```

The process runs as UID 185, not root. Maven, the compiler and the source stayed in the build stage, so a scanner sees fewer packages and an attacker who lands in the container has fewer tools. Given an image name, `verify-image.sh` also checks the built image's environment, not only the Containerfile, for the TLS group setting that step 6 explains.

## Step 3: Start the service

```bash
podman run -d --rm --name clavis-java -p 8080:8080 -p 8443:8443 clavis-java:dev
for _ in $(seq 30); do curl -sf 127.0.0.1:8080/q/health/live >/dev/null && break; sleep 1; done
podman logs clavis-java 2>&1 | grep -E 'Generating|started in'
```

Expected output, after the container ID (the start time varies):

```text
Generating 256-bit EC (secp256r1) key pair and self-signed certificate (SHA256withECDSA) with a validity of 30 days
... clavis-java 0.1.0-SNAPSHOT on JVM (powered by Quarkus 3.40.2.1) started in 1.269s. Listening on: http://0.0.0.0:8080 and https://0.0.0.0:8443
```

No key material is in the repository or the image. `scripts/entrypoint.sh` creates a throwaway ECDSA P-256 keystore at start, passes its password through the environment (`-storepass:env`) so it never appears in the process table, and trusts only that certificate for the service's call to itself. On the cluster, a mounted Secret supplies the keystore and this step is skipped.

## Step 4: Ask which provider computed the digest

```bash
curl -s 127.0.0.1:8080/crypto-selftest | jq '{digestHex, digestProvider: .digestProvider.name, secureRandomProvider: .secureRandomProvider.name, redHatFipsProperty, javaVersion}'
```

Expected output:

```json
{
  "digestHex": "6c423b5aa123e8a397b4c26f56764cd35d0191c7ef79dfc2f4451561810990ce",
  "digestProvider": "SUN",
  "secureRandomProvider": "SUN",
  "redHatFipsProperty": "unset",
  "javaVersion": "25.0.5.1+2-LTS"
}
```

The endpoint hashes the fixed string `clavis-crypto-selftest` with SHA-256, draws 32 bytes from `SecureRandom`, and reports the `java.security.Provider` that served each one. The provider is the evidence: a JDK running in Red Hat FIPS mode serves these from a different provider chain, and `redHatFipsProperty` reports the `com.redhat.fips` property as it finds it. `unset` is correct on a workstation. The full response also lists every installed provider.

## Step 5: Compute the digest outside the JVM

```bash
printf 'clavis-crypto-selftest' | sha256sum
```

Expected output:

```text
6c423b5aa123e8a397b4c26f56764cd35d0191c7ef79dfc2f4451561810990ce  -
```

It matches `digestHex`. Two independent implementations agreeing is what separates a working self-test from one that returns plausible text.

## Step 6: Ask which TLS group was negotiated

```bash
curl -s 127.0.0.1:8080/tls-selftest | jq .
```

Expected output:

```json
{
  "ok": true,
  "target": "https://127.0.0.1:8443/q/health/live",
  "protocol": "TLSv1.3",
  "cipherSuite": "TLS_AES_256_GCM_SHA384",
  "namedGroup": "secp256r1",
  "namedGroupId": 23,
  "peerPrincipal": "CN=localhost",
  "configuredNamedGroups": "secp256r1,secp384r1,secp521r1,ffdhe2048,ffdhe3072,ffdhe4096,ffdhe6144,ffdhe8192"
}
```

The service opens a TLS 1.3 connection to its own HTTPS listener, with hostname verification on. The target comes from configuration, never from the request, so the endpoint cannot be pointed at another host. Java's `SSLSession` reports the protocol and cipher suite but not the key-exchange group, and the group is what FIPS mode cares about. So `TlsProbe` copies the first 16 KiB the server sends, finds the ServerHello (TLS 1.3 sends it unencrypted), and reads the `key_share` extension (type `0x0033`) from it. Group 23 is `secp256r1`.

`configuredNamedGroups` is the list the Containerfile sets:

```dockerfile
ENV JAVA_TOOL_OPTIONS="-Djdk.tls.namedGroups=secp256r1,secp384r1,secp521r1,ffdhe2048,ffdhe3072,ffdhe4096,ffdhe6144,ffdhe8192"
```

The JDK 25 in this image (25.0.5) puts the post-quantum hybrid `X25519MLKEM768` first in its default TLS 1.3 groups; the Try it section below shows it negotiating that group. In Red Hat FIPS mode, `RedHatFIPSFilter` rejects `ML-KEM-768`, and the JDK's `NamedGroup` class throws while building its table in a static initializer. Because the failure is in static initialization, every TLS 1.3 handshake in the process fails, not only the hybrid one. The explicit list holds three NIST curves and the finite-field groups, all FIPS-approved, and leaves out the ML-KEM hybrids and `x25519`/`x448`. It goes through `JAVA_TOOL_OPTIONS` because `jdk.tls.namedGroups` is a system property, which a `java.security` file cannot set, and the JVM reads `JAVA_TOOL_OPTIONS` before any class initializes. The cost is no hybrid post-quantum key exchange until the upstream interaction is fixed; the Containerfile comment marks the setting for removal then.

## Step 7: Confirm the group from outside

```bash
openssl s_client -connect 127.0.0.1:8443 -tls1_3 -servername localhost </dev/null 2>/dev/null \
  | grep -E '^(Peer Temp Key|Server Temp Key|Protocol)'
```

Expected output with OpenSSL 4.0 (OpenSSL 3.x prints `Server Temp Key`):

```text
Peer Temp Key: ECDH, prime256v1, 256 bits
Protocol: TLSv1.3
```

OpenSSL 3.5 and later offer the ML-KEM hybrid first among their default groups; older releases offer classical groups only. The server picks P-256 (`prime256v1` is OpenSSL's name for `secp256r1`) because it is the first group on its own list that both sides support, which is what `/tls-selftest` reported.

## Try it: remove the group list

Start a second container with `JAVA_TOOL_OPTIONS` cleared, so the JDK uses its default groups:

```bash
podman run -d --rm --name clavis-java-default -e JAVA_TOOL_OPTIONS= -p 18080:8080 clavis-java:dev
for _ in $(seq 30); do curl -sf 127.0.0.1:18080/q/health/live >/dev/null && break; sleep 1; done
curl -s 127.0.0.1:18080/tls-selftest | jq '{namedGroup, namedGroupId, configuredNamedGroups}'
podman stop clavis-java-default
```

Expected output:

```json
{
  "namedGroup": "X25519MLKEM768",
  "namedGroupId": 4588,
  "configuredNamedGroups": "unset (JDK default)"
}
```

On a workstation the hybrid group works, and the JVM prefers it. On a FIPS host the same image would fail every TLS 1.3 handshake. The setting is the difference, and `verify-image.sh` fails the build if it is missing or contains an ML-KEM group. Confirming the failure itself needs a FIPS-enabled cluster; [FIPS: provable and deferred]({{ '/docs/fips-provable-and-deferred/' | relative_url }}) covers that run.

## Checkpoint

```bash
scripts/verify-image.sh clavis-java:dev | tail -1
curl -s 127.0.0.1:8080/tls-selftest | jq -r '"\(.protocol) \(.namedGroup)"'
podman stop clavis-java
```

The output is `OK`, then `TLSv1.3 secp256r1`, then the container name as `podman` stops it. Next, [Shipwright and Tekton for the Java build]({{ '/docs/run-the-java-pipeline/' | relative_url }}) builds the same Containerfile on the cluster with Shipwright.

## For deeper coverage

- Quarkus guides (quarkus.io/guides), the REST, TLS registry and OpenTelemetry guides.
- RFC 8446, *The Transport Layer Security (TLS) Protocol Version 1.3*, section 4.2.8 (Key Share) and section 4.1.4 (HelloRetryRequest).
- JEP 527 on openjdk.org, hybrid post-quantum key exchange for TLS 1.3.
- Red Hat documentation for the UBI 10 OpenJDK images and for running the JDK in FIPS mode on RHEL.
