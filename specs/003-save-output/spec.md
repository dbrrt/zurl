# Feature Specification: Save Output

**Feature Branch**: `003-save-output`

**Created**: 2026-12-09

**Status**: Draft

**Input**: User description: "Third wave of the curl clone: write the body to a file, name that file from the URL, and silence the error line."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Write the body to a file (Priority: P1)

A person passes `-o` or `--output` and the body is that file. Standard output
does not also receive the body. An existing file is replaced.

**Why this priority**: A transfer that can only use the terminal cannot save a
payload.

**Independent Test**: Fetch a known body with `-o` and compare the file to the
body. Confirm standard output is empty.

**Acceptance Scenarios**:

1. **Given** `-o page.bin` and a server that returns a known body, **When** the transfer succeeds, **Then** `page.bin` is those bytes, standard output is empty, and the exit is 0.
2. **Given** `-o -`, **When** the transfer succeeds, **Then** the body is on standard output, as in wave 001.
3. **Given** a file that already exists, **When** `-o` names it, **Then** the file is replaced by the new body.
4. **Given** a parent directory that does not exist, **When** `-o` names a file there, **Then** the exit is 23, the directory is not created, and the exit is not 0.

---

### User Story 2 - Use the URL's file name (Priority: P1)

A person passes `-O` or `--remote-name` and the file name is the last segment
of the URL path. A URL with no file name fails before a file is created.

**Why this priority**: Curl users expect `-O` to pick the name.

**Independent Test**: Fetch `http://127.0.0.1:port/a/b.txt` with `-O` and
confirm the file `b.txt` matches the body.

**Acceptance Scenarios**:

1. **Given** a URL whose path ends in `b.txt`, **When** the user passes `-O`, **Then** the body is written to `b.txt` in the current directory.
2. **Given** a URL whose path is `/` or has an empty last segment, **When** the user passes `-O`, **Then** the exit is 23, standard error reports that the remote file name has no length, and no file is created.
3. **Given** a last segment that is `.` or `..`, or that decodes to a path with a slash, **When** the user passes `-O`, **Then** the exit is 23 and no file is created.

---

### User Story 3 - Hide the error line (Priority: P2)

A person passes `-s` or `--silent` and a failure no longer prints on standard
error. The exit code stays. `-S` or `--show-error` brings the line back when
silence is also on.

**Why this priority**: Scripts check the exit code and do not want the line.
Silence that also hides the failure would break wave 001.

**Independent Test**: Fetch a closed port with `-s` and with `-sS`. Both exit
7. Only `-sS` prints the error line.

**Acceptance Scenarios**:

1. **Given** `-s` and a connection failure, **When** the user runs it, **Then** standard error is empty and the exit is the same code wave 001 would have used.
2. **Given** `-sS` and the same failure, **When** the user runs it, **Then** the error line is back and the exit is unchanged.
3. **Given** `-S` without `-s`, **When** a transfer fails, **Then** the error line is printed, as it is without `-S`.
4. **Given** a successful transfer, **When** the user passes `-s`, **Then** the body destination is unchanged and the exit is 0.

---

### User Story 4 - Keep one destination (Priority: P2)

A person who passes both `-o` and `-O` gets a usage error. This wave still
has one URL, so it has one destination.

**Why this priority**: Two destinations for one body would be a new behavior,
not curl's single-URL save.

**Independent Test**: Pass `-o a -O` and confirm exit 2 and that no file was
created.

**Acceptance Scenarios**:

1. **Given** both `-o` and `-O`, **When** the user runs the program, **Then** the exit is 2 and no transfer starts.
2. **Given** no save flag, **When** a transfer succeeds, **Then** the body is on standard output, as in wave 001.

---

### Edge Cases

- A query string is not part of the remote name. The name comes from the path.
- The remote name is percent-decoded before the `.`, `..`, and slash checks.
- On a failed transfer, a file already created may contain a partial body. The exit is non-zero. The partial file is not deleted.
- `-o` does not create missing parent directories.
- A save flag that points at a directory exits 23.
- There is still no progress meter. `-s` only affects the error line.
- `-i`, `-D`, and `-I` are not this wave. They exit 2.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-301**: `-o` and `--output` MUST write the body to that path and MUST NOT also write it to standard output. `-o -` MUST mean standard output. An existing file MUST be replaced.
- **FR-302**: `-O` and `--remote-name` MUST write the body to the percent-decoded last path segment, in the current directory. An empty segment MUST exit 23 with the remote-name error and MUST NOT create a file. A segment of `.` or `..`, or one that contains a slash, MUST exit 23 and MUST NOT create a file.
- **FR-303**: The program MUST NOT create missing parent directories. A destination that cannot be opened MUST exit 23 before the body is treated as saved.
- **FR-304**: `-o` and `-O` together MUST exit 2 before any connection. With neither flag, the body MUST go to standard output.
- **FR-305**: `-s` and `--silent` MUST suppress the error line and MUST NOT change the exit code or the success body. `-S` and `--show-error` MUST print the error line again when silence is on, and MUST change nothing when silence is off.
- **FR-306**: A transfer that fails after the file is opened MUST still exit non-zero. The partial file MAY remain.
- **FR-307**: `--help` MUST name the wave 001 and wave 002 flags and `-o`, `--output`, `-O`, `--remote-name`, `-s`, `--silent`, `-S`, and `--show-error`.
- **FR-308**: `-sS` and `-Ss` MUST mean both silence and show-error.

### Key Entities

- **Destination**: Standard output, or one file path. A run has one destination.
- **Silence**: Whether a failure prints its `zurl:` line. It does not change the exit code.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-301**: A user who passes `-o` finds the response body in that file and nothing on standard output.
- **SC-302**: A user who passes `-O` for a URL ending in a file name finds that file in the current directory, with the body inside.
- **SC-303**: A user who passes `-s` on a refused connection sees exit 7 and no error line. The same user with `-sS` sees the line and the same exit.
- **SC-304**: A user who passes both `-o` and `-O` sees exit 2, and no file is created.

## Assumptions

- Waves 001 and 002 are already specified. Save flags apply to whatever request those waves send. This wave does not change the request.
- One URL, so one destination. Curl's per-URL output list for many URLs waits until many URLs exist.
- The remote name is a single path segment. The program does not write outside the current directory through `-O`.
- Partial files on failure are left in place, which is what curl does. Success is still only exit 0.
- Header dumping and include-headers are a later wave.
