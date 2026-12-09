# Research: Fetch a Body

## Decision: zurl writes the request

**Decision**: `transfer.zig` writes the request line and headers. `std.http.Client.request` and `Client.fetch` are not used.

**Rationale**: `Client.request` writes `@tagName` of a closed `std.http.Method` enum, so the method is one of nine uppercase words. Wave 002 has to send the user's spelling, including a body on GET. `fetch` follows up to three redirects when there is no body, and it decompresses gzip, deflate, and zstd. The default head also sends `user-agent: zig/<compiler> (std.http)`, `connection: keep-alive`, and `accept-encoding`. All three disagree with the fetch contract.

**Alternatives considered**: Override every default header and set `redirect_behavior` to `.unhandled`. That fixes wave 001's defaults and still cannot send `-X GET -d` or `-X post` later. Two writers would mean two bug paths. Rejected.

## Decision: TLS errors stay specific

**Decision**: Connect with `std.Io` and wrap `https` in `std.crypto.tls.Client`. Load trust with `Certificate.Bundle.rescan`, which is what `Client.request` calls. Do not call `Client.connect`.

**Rationale**: `Client.connect` turns every TLS failure except out-of-memory into `error.TlsInitializationFailed`. Curl's exit 35 (handshake) and exit 60 (certificate) would become the same code. `tls.Client` returns `CertificateHostMismatch`, `CertificateExpired`, `CertificateNotYetValid`, `TlsCertificateNotVerified`, and the other `Certificate*` errors as themselves. Those map to exit 60. Any other TLS failure maps to exit 35.

**Alternatives considered**: Use `Client.connect` and always exit 35. That drops a curl code the spec already names. A vendored TLS stack. Forbidden by the constitution.

## Decision: One response body rule

**Decision**: After the head, the body is chosen in this order. Status 1xx is not the final head: read another head. Method `HEAD`, status 204, and status 304 have an empty body. `Transfer-Encoding: chunked` is decoded with `std.http.ChunkParser`. Otherwise a `Content-Length` is that many bytes. Otherwise read until the connection closes. The destination is written as bytes arrive. A short read exits 56.

**Rationale**: A 204 on a connection that stays open would hang if the program waited for close. Curl does not print a body for 204, 304, or HEAD. Chunked decoding is the one transform Principle II allows. The program does not advertise `Accept-Encoding` and does not decompress if a server sends `Content-Encoding` anyway.

**Alternatives considered**: Buffer the whole body, then write it. A large response would sit in memory for no contract reason. `Client.fetch`'s decompressor. It implements the compression this product does not offer.

## Decision: The listener is plain HTTP

**Decision**: Tests start a TCP listener on `127.0.0.1` and write raw HTTP/1.1. An `https` URL pointed at that listener must exit 35, which shows the scheme selected TLS. Exit 60 is a unit test of the error classifier, not a live handshake. Zig 0.16 ships `std.crypto.tls.Client` and no TLS server.

**Rationale**: The constitution requires a listener for claimed behavior, and it names this certificate case as the exception. The suite must not need the public internet or a second runtime.

**Alternatives considered**: `openssl s_server` or a Python `ssl` listener. Either would demonstrate exit 60 live and would make `zig build test` depend on a tool the product does not need. Rejected until a Zig TLS server exists.

## Decision: No proxy setup

**Decision**: Never call `Client.initDefaultProxies`. The environment is not read.

**Rationale**: Principle V. A proxy wave would name the variables it reads.

**Alternatives considered**: Honor `http_proxy` because curl does. That is a hidden input this wave does not specify.
