# Implementation Plan: Redirects and Fail

**Branch**: `004-redirects-fail` | **Date**: 2026-12-09 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/004-redirects-fail/spec.md`

## Summary

Follow 301, 302, 303, 307, and 308 only when the user passed `-L`, up to a cap of 50. Rewrite the method and drop the body on 301, 302, and 303. Drop `Authorization` and `Cookie` when the host name changes. `-f` turns a final status of 400 or higher into exit 22 and writes no body. The loop belongs to zurl. Decisions are in [research.md](./research.md).

## Technical Context

**Language/Version**: Zig 0.16.0.

**Primary Dependencies**: None. The loop is in `src/transfer.zig`. It does not use `Request.RedirectBehavior`.

**Storage**: N/A. A redirect does not write an intermediate body to the destination. `-f` does not create the output file.

**Testing**: `zig build test` with two paths on the loopback listener. See [quickstart.md](./quickstart.md).

**Target Platform**: Host executable. Same as wave 001.

**Project Type**: CLI.

**Performance Goals**: No speed claim. Each hop is one connection. Connections are not pooled.

**Constraints**: No follow unless `-L`. Cap defaults to 50. `--max-redirs 0` does not follow. A non-http(s) next hop exits 1. `--location-trusted` and `--fail-with-body` stay unknown.

**Scale/Scope**: No new source file. One loop around the wave 001 transfer, plus a fail check before the destination is opened.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Gate | Plan condition | Result |
|------|----------------|--------|
| I. The request is what was asked | Without `-L`, the first response is the result. A follow sends the next URL the `Location` header named, after the method rules. No `Referer` is added. | Pass |
| II. The body written is the body received | Only the final hop is written. Exit 22 and exit 47 write nothing. | Pass |
| III. The exit status tells the truth | Exit 47 is the cap. Exit 22 is `-f` on a final status of 400 or higher. A 302 without `-L` or `-f` is still exit 0. | Pass |
| IV. An implemented flag matches curl | Method rewrite, the cap of 50, host-based header stripping, and exit 22 match the redirect contract. | Pass |
| V. Nothing is remembered | Hop state dies with the process. No cookie jar appears in order to strip `Cookie`. | Pass |
| Product | Still the standard library for sockets and TLS. Still one URL argument. | Pass |
| Development workflow | After waves 002 and 003. Needs the method and the body in order to rewrite them, and the destination in order not to write it on failure. | Pass |

**Post-design re-check**: Passed. The hop rules are [contracts/redirects.md](./contracts/redirects.md). `std.http.Client`'s redirect path is not used: it rewrites only POST on 301 and 302, and only for its method enum.

## Project Structure

### Documentation (this feature)

```text
specs/004-redirects-fail/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   └── redirects.md
└── tasks.md             # later, /speckit-tasks
```

### Source Code (repository root)

```text
src/
├── main.zig             # help text
├── options.zig          # follow, cap, fail
└── transfer.zig         # hop loop, then the wave 003 destination
```

**Structure Decision**: No new file. The loop calls the same single-hop writer wave 001 built. It does not open the destination until the hop that will be returned.

## Command surface

Waves 001 through 003, plus:

```text
-L, --location
--max-redirs N
-f, --fail
```

The contract is [contracts/redirects.md](./contracts/redirects.md).

## Complexity Tracking

No constitution violation. Owning the loop is how Principle IV holds. The standard library's redirect behavior is a different rule, and using it would change 303 and custom methods.
