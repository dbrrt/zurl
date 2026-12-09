# Implementation Plan: Fetch a Body

**Branch**: `001-fetch-body` | **Date**: 2026-12-09 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/001-fetch-body/spec.md`

## Summary

Ship the `zurl` executable. One `http` or `https` URL becomes one HTTP/1.1 GET, and the response body goes to standard output. zurl writes the request bytes itself. The standard library supplies the socket, TLS, the system trust store, and the parsers for the response head and chunked bodies. Decisions are in [research.md](./research.md).

## Technical Context

**Language/Version**: Zig 0.16.0.

**Primary Dependencies**: None. `std.http.Client` is not the request writer. Sockets and name lookup use `std.Io`. TLS uses `std.crypto.tls.Client`. Trust uses `std.crypto.Certificate.Bundle`. The response head uses `std.http.HeadParser`. Chunked bodies use `std.http.ChunkParser`.

**Storage**: N/A.

**Testing**: `zig build test` against a loopback listener. See [quickstart.md](./quickstart.md).

**Target Platform**: Host executable, macOS and Linux. Not freestanding wasm.

**Project Type**: CLI.

**Performance Goals**: No speed claim. The body is streamed. It is not buffered to completion before the first byte is written.

**Constraints**: One URL. No redirects. No `Accept-Encoding` and no decompression. No config file and no proxy environment variables. Unknown flags exit 2 before a connection. Certificate failures stay distinct from other TLS failures.

**Scale/Scope**: Three source files. One binary, `zurl`. Version string `0.0.0`.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Gate | Plan condition | Result |
|------|----------------|--------|
| I. The request is what was asked | The request line and the three default headers are written by zurl. Nothing adds `Accept-Encoding`. A fragment is not sent. | Pass |
| II. The body written is the body received | Chunked decoding only. No decompression. A short body exits 56. No added newline. | Pass |
| III. The exit status tells the truth | Exit codes are the fetch contract, including 0 for every completed HTTP status. Unknown flags exit 2 before connect. | Pass |
| IV. An implemented flag matches curl | This wave's flags are `--help`, `--version`, and `--`. The GET defaults match curl's single-URL GET, including not following redirects. | Pass |
| V. Nothing is remembered | Arguments only. `initDefaultProxies` is not called. No config, cookie, or netrc path. | Pass |
| Product | Zig 0.16.0, no C library, HTTP/1.1, `http` and `https` only. Tests are in the Zig sources. | Pass |
| Development workflow | First wave. Nothing to implement before it. | Pass |

**Post-design re-check**: Passed. The command surface is [contracts/fetch.md](./contracts/fetch.md). Certificate rejection is exit 60 by classifying `std.crypto.tls.Client` errors, which is the exception the constitution names. `Client.connect` is not used, because it collapses those errors into `TlsInitializationFailed`.

## Project Structure

### Documentation (this feature)

```text
specs/001-fetch-body/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   └── fetch.md
└── tasks.md             # later, /speckit-tasks
```

### Source Code (repository root)

```text
build.zig
build.zig.zon            # version 0.0.0, no dependencies
src/
├── main.zig             # argv, help, version, process exit
├── options.zig          # one URL, help, version
└── transfer.zig         # connect, write, read, stream the body
```

**Structure Decision**: One executable. Tests are `test` blocks in these files. There is no `tests/` tree. Later waves edit these files and do not add a second binary.

## Command surface

`zurl [--help] [--version] [--] URL`

The bytes, the exit codes, and the error lines are [contracts/fetch.md](./contracts/fetch.md). `--version` prints `zurl 0.0.0`. That string is the `build.zig.zon` version, also used in `User-Agent`.

## Complexity Tracking

No constitution violation. Writing the request in `transfer.zig` is how Principles I and IV hold. `std.http.Client.request` cannot emit this contract: its method set is a closed enum, and its defaults add `Accept-Encoding` and a `zig/` user agent.
