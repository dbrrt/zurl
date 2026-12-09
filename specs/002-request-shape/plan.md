# Implementation Plan: Request Shape

**Branch**: `002-request-shape` | **Date**: 2026-12-09 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/002-request-shape/spec.md`

## Summary

Add the method, the header list, and the request body to the wave 001 command. The method is the user's bytes, not `std.http.Method`. A body on GET is a normal request. Header instructions apply in order, and the last one for a name wins. Decisions are in [research.md](./research.md).

## Technical Context

**Language/Version**: Zig 0.16.0.

**Primary Dependencies**: None. Wave 001's writer stays. This wave edits `src/options.zig` and `src/transfer.zig`. It does not call `Client.request`.

**Storage**: N/A. `-d @file` reads a file. `@-` reads standard input. Nothing is saved after the process exits.

**Testing**: `zig build test`. See [quickstart.md](./quickstart.md).

**Target Platform**: Host executable. Same as wave 001.

**Project Type**: CLI.

**Performance Goals**: No speed claim. The body is already in memory before the request, because `-d` joins it first. It is not re-encoded.

**Constraints**: Newline stripping applies only to `-d` / `--data` pieces. User header casing is kept. A header or method with CR or LF is exit 2 before connect. Wave 001 with no new flags is unchanged.

**Scale/Scope**: No new source file. One header list, one body buffer, one method slice.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Gate | Plan condition | Result |
|------|----------------|--------|
| I. The request is what was asked | The method slice is sent as written. `Name:` deletes that header, including Host. The user Content-Type replaces the form default. | Pass |
| II. The body written is the body received | This wave changes the request, not the response path. | Pass |
| III. The exit status tells the truth | A bad method or header exits 2. A missing `@file` exits 26. Both happen before connect. | Pass |
| IV. An implemented flag matches curl | `-X`, `-H`, `-d`, and `--data-binary` follow the request contract, including newline stripping and `Name;` for an empty value. | Pass |
| V. Nothing is remembered | The body and headers live in this process. `@-` is the only new standard-input read, and only when the user wrote it. | Pass |
| Product | Still HTTP/1.1, one URL, no new stack. | Pass |
| Development workflow | After wave 001. Not beside wave 003. | Pass |

**Post-design re-check**: Passed. The request bytes are [contracts/request.md](./contracts/request.md). `std.http.Method` is still not on the write path, so `-X post` and `-X GET -d` stay possible.

## Project Structure

### Documentation (this feature)

```text
specs/002-request-shape/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   └── request.md
└── tasks.md             # later, /speckit-tasks
```

### Source Code (repository root)

```text
src/
├── main.zig             # help text grows
├── options.zig          # method, headers, body pieces
└── transfer.zig         # write the method, the header list, the body
```

**Structure Decision**: No new file. `options.zig` owns the join and the newline rule so `transfer.zig` receives one method, one header list, and one optional body.

## Command surface

Wave 001, plus:

```text
-X, --request METHOD
-H, --header HEADER
-d, --data DATA
--data-binary DATA
```

Short options take a separate argument or an attached one (`-XPOST`, `-d@file`). `--header=Name: value` is accepted. The contract is [contracts/request.md](./contracts/request.md).

## Complexity Tracking

No constitution violation. A custom method slice is required by Principle IV. Mapping the user onto `std.http.Method` would uppercase the token and reject a body on GET.
