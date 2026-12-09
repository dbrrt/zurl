# Feature Specification: Fetch a Body

**Feature Branch**: `001-fetch-body`

**Created**: 2026-12-09

**Status**: Draft

**Input**: User description: "A curl clone. First wave: GET one http or https URL and write the response body to standard output."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Read one page (Priority: P1)

A person passes one `http` or `https` address and reads the response body on
standard output. The program exits 0 when the server answers, including when
the status is 404 or 302. It does not request the redirect target.

**Why this priority**: Without a completed GET there is no transfer tool.

**Independent Test**: Point the program at a local server that returns a known
body and compare standard output to that body.

**Acceptance Scenarios**:

1. **Given** a server that returns status 200 and a fixed body, **When** the user passes that URL, **Then** standard output is those bytes and the exit is 0.
2. **Given** a server that returns status 404 and a body, **When** the user passes that URL, **Then** standard output is that body and the exit is 0.
3. **Given** a server that returns status 302, a body, and a `Location` header, **When** the user passes that URL, **Then** standard output is the 302 body, the exit is 0, and the `Location` target is not requested.
4. **Given** a body that does not end in a newline, **When** the transfer succeeds, **Then** standard output does not gain one.

---

### User Story 2 - Hear about a failed transfer (Priority: P1)

A person who passes a URL the program cannot fetch sees one line on standard
error, no successful body, and a non-zero exit. The exit code is the one curl
uses for that failure.

**Why this priority**: A silent failure, or exit 0 after a refused connection,
is a broken transfer tool.

**Independent Test**: Pass a URL on a closed local port and confirm exit 7,
one error line, and empty standard output.

**Acceptance Scenarios**:

1. **Given** a port with nothing listening, **When** the user passes an `http` URL on that port, **Then** the exit is 7, standard error is one `zurl:` line, and standard output is empty.
2. **Given** a name that does not resolve, **When** the user passes it, **Then** the exit is 6 and standard output is empty.
3. **Given** an `https` server whose certificate is not trusted, **When** the user passes that URL, **Then** the exit is 60 and the body is not written.
4. **Given** a connection that closes in the middle of the body, **When** the user passes that URL, **Then** the exit is 56. Bytes already written may remain. The exit is not 0.

---

### User Story 3 - Refuse what this wave does not do (Priority: P1)

A person who passes a second URL, an unknown flag, a scheme other than `http`
or `https`, or a URL with a username or password gets a usage or URL error.
No transfer starts.

**Why this priority**: Ignoring an unknown flag would claim a behavior this
wave does not have.

**Independent Test**: Pass `--compressed` and confirm exit 2 and that no
connection was opened.

**Acceptance Scenarios**:

1. **Given** no URL, **When** the user runs the program, **Then** the exit is 2 and no transfer starts.
2. **Given** two URLs, or a flag this wave does not implement, **When** the user runs the program, **Then** the exit is 2 and no transfer starts.
3. **Given** an `ftp` URL, **When** the user passes it, **Then** the exit is 1 and no transfer starts.
4. **Given** a URL with a username or password, **When** the user passes it, **Then** the exit is 3 and no transfer starts.

---

### User Story 4 - Ask who this is (Priority: P2)

A person can ask for help or the version. The program prints it and exits 0
without transferring.

**Why this priority**: The binary has to be identifiable before later waves
add flags.

**Independent Test**: Run `--help` and `--version` and confirm each exits 0
and neither opens a connection.

**Acceptance Scenarios**:

1. **Given** `--help`, **When** the user runs it, **Then** the exit is 0, the text names `zurl` and the flags this wave accepts, and no transfer starts.
2. **Given** `--version`, **When** the user runs it, **Then** the exit is 0 and the text is `zurl 0.0.0`.

---

### Edge Cases

- A fragment (`#...`) is not sent. The query string is sent.
- The default port is omitted from `Host`. A non-default port is included.
- An IPv6 literal is accepted (`http://[::1]:port/path`).
- An empty body is a successful transfer with empty standard output.
- A chunked body is delivered as the decoded bytes, in order.
- A URL that is not a URL exits 3.
- `--` ends options, so a URL that starts with `-` can be passed after it.
- Standard output that cannot be written exits 23. Bytes already written may remain.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-101**: The program MUST accept exactly one positional URL per invocation, plus the flags this wave defines (`--help`, `--version`, and `--`).
- **FR-102**: The program MUST send one HTTP/1.1 GET for an `http` or `https` URL and MUST NOT send a body.
- **FR-103**: The request MUST include `Host`, `User-Agent: zurl/0.0.0`, and `Accept: */*`, and MUST NOT include `Accept-Encoding`. The shape is the fetch contract.
- **FR-104**: Standard output MUST be the response body after chunked decoding, and MUST NOT be decompressed. No extra newline is added.
- **FR-105**: A completed HTTP response MUST exit 0 for every status, including 3xx, 4xx, and 5xx. A 3xx MUST NOT be followed.
- **FR-106**: Failures MUST use the exit codes in the fetch contract. Unless the failure is a write error, standard output MUST be empty. Standard error MUST be one `zurl:` line, and success MUST NOT write that line.
- **FR-107**: An unknown option, a missing URL, or an extra positional argument MUST exit 2 before any connection. A scheme other than `http` or `https` MUST exit 1. A malformed URL, and a URL with a username or password, MUST exit 3.
- **FR-108**: `--help` and `--version` MUST exit 0 without a transfer. `--version` MUST print `zurl 0.0.0`.
- **FR-109**: The program MUST NOT read a config file, a cookie jar, or proxy environment variables. Each run MUST depend only on its arguments.
- **FR-110**: `https` MUST verify the server certificate against the system trust store. A certificate the store does not trust MUST exit 60.

### Key Entities

- **Transfer**: One URL, the GET that was sent, and the response that came back. This wave has no method flag, no header flag, and no body.
- **Outcome**: The body bytes, the exit code, and at most one error line. Status is not printed.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-101**: A user who passes one reachable `http` or `https` URL receives that response body on standard output and exit 0, including when the status is an error status.
- **SC-102**: A user who passes a closed local port sees exit 7, one error line, and no body.
- **SC-103**: A user who passes an unknown flag, no URL, or a second URL sees exit 2, and no connection is opened.
- **SC-104**: A user who passes `--help` or `--version` sees exit 0, and no connection is opened.

## Assumptions

- The program is named `zurl`. Its version string is `0.0.0` until a later specification changes it.
- One URL per run. Several URLs are a later wave.
- HTTP/1.1 only. HTTP/2 and HTTP/3 are later waves.
- Curl's exit codes for the failures this wave can produce are the ones in the fetch contract. This wave does not implement `-f`, so an HTTP error status is still exit 0.
- There is no progress meter, so standard error stays quiet on success.
- A transfer waits until the operating system gives up. Timeouts are a later wave.
- The system trust store is the default for `https`. An insecure flag is a later wave.
- Tests use a local listener. They do not need the public internet.
