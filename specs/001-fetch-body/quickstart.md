# Quickstart: Fetch a Body

## Prerequisites

Zig 0.16.0. No network route is required.

## Run

```sh
zig build test
zig build run -- --version
zig build run -- --help
```

## Expected

- `zig build test` exits 0.
- The tests cover the listener checks in [contracts/fetch.md](./contracts/fetch.md): request bytes, a 404 body with exit 0, a 302 that is not followed, a 204 that does not hang, a chunked body, and `https` to the plain listener exiting 35.
- The certificate classifier maps the errors named in that contract to exit 60.
- `--version` prints `zurl 0.0.0`.
- An unknown flag exits 2 and does not connect.

## Failure

A followed redirect, an `Accept-Encoding` header, a `zig/` user agent, exit 0 on a refused connection, or a test that contacts anything other than the loopback listener fails the wave.
