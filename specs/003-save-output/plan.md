# Implementation Plan: Save Output

**Branch**: `003-save-output` | **Date**: 2026-12-09 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/003-save-output/spec.md`

## Summary

Send the streamed body to one destination: standard output, `-o` path, or the URL's last path segment. Silence suppresses the error line and does not change the exit code. The request from waves 001 and 002 is unchanged. Decisions are in [research.md](./research.md).

## Technical Context

**Language/Version**: Zig 0.16.0.

**Primary Dependencies**: None. Edits `src/options.zig`, `src/transfer.zig`, and the help text in `src/main.zig`.

**Storage**: One output file when `-o` or `-O` is set. The file is created or truncated by the process. Parents are not created. A partial file may remain after a failed transfer.

**Testing**: `zig build test`, using a temporary directory the test creates. See [quickstart.md](./quickstart.md).

**Target Platform**: Host executable. Same as wave 001.

**Project Type**: CLI.

**Performance Goals**: No speed claim. Bytes still stream to the file. The file is not written via a second full copy.

**Constraints**: One destination. `-o` and `-O` together are exit 2. `-O` refuses an empty name, `.`, `..`, and any slash. `-s` does not hide a non-zero exit.

**Scale/Scope**: No new source file. One destination enum and one silence pair.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Gate | Plan condition | Result |
|------|----------------|--------|
| I. The request is what was asked | Save flags do not change the request bytes. | Pass |
| II. The body written is the body received | The file receives the same stream standard output received. No newline is added. A failed transfer does not exit 0. | Pass |
| III. The exit status tells the truth | `-s` removes the line only. Exit 23 still covers a missing parent, a directory, and a bad remote name. | Pass |
| IV. An implemented flag matches curl | `-o`, `-O`, `-s`, `-S`, and the clusters `-sS` and `-Ss` follow the output contract. | Pass |
| V. Nothing is remembered | The file is the path the user named, or the current directory for `-O`. No download database. | Pass |
| Product | Same binary. Tests stay in the Zig sources and use the loopback listener. | Pass |
| Development workflow | After wave 002, before wave 004. Shares the parser with 002, so it is not implemented beside it. | Pass |

**Post-design re-check**: Passed. Destinations and silence are [contracts/output.md](./contracts/output.md).

## Project Structure

### Documentation (this feature)

```text
specs/003-save-output/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   └── output.md
└── tasks.md             # later, /speckit-tasks
```

### Source Code (repository root)

```text
src/
├── main.zig             # help text, stderr gated by silence
├── options.zig          # destination, silence, show-error
└── transfer.zig         # open the file, stream into it
```

**Structure Decision**: No new file. `main.zig` prints the error line only when silence is off or show-error is on. `transfer.zig` does not print.

## Command surface

Wave 001 and 002, plus:

```text
-o, --output PATH
-O, --remote-name
-s, --silent
-S, --show-error
```

`-o-` is standard output. The contract is [contracts/output.md](./contracts/output.md).

## Complexity Tracking

No constitution violation. Leaving a partial file in place is curl's result for a short write, and Principle II is satisfied because the exit is not 0.
