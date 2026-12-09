# Feature Specification: Request Shape

**Feature Branch**: `002-request-shape`

**Created**: 2026-12-09

**Status**: Draft

**Input**: User description: "Second wave of the curl clone: choose the method, set or remove headers, and send a request body."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Send a body (Priority: P1)

A person passes `-d` or `--data-binary` and the server receives a POST with
that body. Several data flags become one body, joined in order by `&`.

**Why this priority**: A GET-only tool cannot submit a form or a payload.

**Independent Test**: POST two `-d` values to a local server and compare the
method and body the server read.

**Acceptance Scenarios**:

1. **Given** `-d a=1 -d b=2` and no method flag, **When** the user passes a URL, **Then** the method is POST and the body is `a=1&b=2`.
2. **Given** `-d` data that contains a newline, **When** the user passes it, **Then** the newline is not in the body.
3. **Given** `--data-binary` data that contains a newline, **When** the user passes it, **Then** the newline stays in the body.
4. **Given** `-d @file` or `-d @-`, **When** the file or standard input can be read, **Then** those bytes are the data, after the newline rule for `-d`.

---

### User Story 2 - Choose the method (Priority: P1)

A person passes `-X` or `--request` and that method is what is sent. Data
does not override an explicit method.

**Why this priority**: PUT, PATCH, and a GET that still has a body are normal
curl uses.

**Independent Test**: Send `-X PUT` with `-d` and confirm the server saw PUT
and the body.

**Acceptance Scenarios**:

1. **Given** `-X PUT` and no data, **When** the user passes a URL, **Then** the method is PUT and there is no body.
2. **Given** `-X GET` and `-d hello`, **When** the user passes a URL, **Then** the method is GET and the body is `hello`.
3. **Given** a method that is not an HTTP token, or an empty method, **When** the user passes it, **Then** the exit is 2 and no transfer starts.

---

### User Story 3 - Set or remove a header (Priority: P1)

A person passes `-H` or `--header`. A header with a value is sent. A header
written as `Name:` is removed, including a default. A header written as
`Name;` is sent with an empty value.

**Why this priority**: The defaults from the fetch wave are wrong for many
calls, and the user has to be able to override them.

**Independent Test**: Send `-H "Accept: text/plain"` and `-H "User-Agent:"`
and confirm the request carries the new Accept and no User-Agent.

**Acceptance Scenarios**:

1. **Given** `-H "Accept: text/plain"`, **When** the user passes a URL, **Then** the request has that Accept and not `Accept: */*`.
2. **Given** `-H "User-Agent:"`, **When** the user passes a URL, **Then** the request has no User-Agent header.
3. **Given** `-H "X-Empty;"`, **When** the user passes a URL, **Then** the request has `X-Empty` with an empty value.
4. **Given** a header name or value that contains a newline, **When** the user passes it, **Then** the exit is 2 and no transfer starts.

---

### User Story 4 - Leave the fetch wave alone (Priority: P2)

A person who passes only a URL still gets the GET from wave 001. The same
exit codes still apply.

**Why this priority**: Request flags are additions. They do not replace the
first wave.

**Independent Test**: Repeat a wave 001 fetch with no new flags and confirm
the body and the exit match.

**Acceptance Scenarios**:

1. **Given** only a URL, **When** the user runs the program, **Then** the request is the wave 001 GET and the body rules are unchanged.
2. **Given** a data file that cannot be read, **When** the user passes `-d @that`, **Then** the exit is 26 and no transfer starts.

---

### Edge Cases

- `-d` and `--data-binary` may be mixed. Each piece keeps its own newline rule. Pieces join with `&` in the order written.
- Data implies `Content-Type: application/x-www-form-urlencoded` unless the user set or removed `Content-Type`.
- `-H "Content-Type: text/plain"` replaces that default. `-H "Content-Type:"` sends no Content-Type.
- A known body sends `Content-Length` with that length. The user can remove it with `-H "Content-Length:"`.
- `-H "Host:"` removes Host. The program does not put it back.
- `@file` is a path. A path that is a directory exits 26.
- `--data-raw`, `-G`, and `-F` are not this wave. They exit 2.
- Header names are matched without regard to case when replacing or removing.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-201**: `-X` and `--request` MUST set the method bytes the user wrote. With no method flag, data MUST select POST, and no data MUST select GET.
- **FR-202**: `-d` and `--data` MUST append a body piece with CR and LF removed. `--data-binary` MUST append a body piece unchanged. Pieces MUST join with `&` in command order.
- **FR-203**: `-d @path` and `--data-binary @path` MUST read that file. `@-` MUST read standard input until EOF. A file that cannot be read MUST exit 26 before any connection.
- **FR-204**: A body MUST set `Content-Type: application/x-www-form-urlencoded` unless the user set or removed `Content-Type`. A known body length MUST set `Content-Length` unless the user removed it.
- **FR-205**: `-H` and `--header` MUST be repeatable. `Name: value` sends that header. `Name:` removes every header with that name, including defaults. `Name;` sends that name with an empty value. The last instruction for a given name wins.
- **FR-206**: A header name or value that contains CR or LF, or a method that is empty or not an HTTP token, MUST exit 2 before any connection.
- **FR-207**: With no request-shape flags, the wave 001 request, body, and exit rules MUST be unchanged.
- **FR-208**: `--help` MUST name the wave 001 flags and `-X`, `--request`, `-H`, `--header`, `-d`, `--data`, and `--data-binary`.

### Key Entities

- **Method**: The token that will be sent, or the implied GET or POST.
- **Header list**: Defaults, then each user instruction applied in order. Removal deletes the name. Replacement leaves one entry.
- **Body**: The joined pieces, or no body. Standard input is a piece only when the user wrote `@-`.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-201**: A user who passes `-d` with no method flag has a POST delivered, and the server observes the joined body.
- **SC-202**: A user who removes `User-Agent` and replaces `Accept` has a request with those headers and no second copy of either name.
- **SC-203**: A user who passes `-d @` a missing file sees exit 26, and no connection is opened.
- **SC-204**: A user who passes only a URL still receives the wave 001 body and exit code.

## Assumptions

- Wave 001 is already specified. This wave does not change its exit codes except to add 26 for a data file that cannot be read.
- `--data-raw` is not implemented. Curl's newline-stripping difference between `-d` and `--data-binary` is implemented, because those two spellings do not mean the same thing.
- One URL per run is unchanged. There is still no redirect and no output file.
- The method is sent as the user spelled it. The program does not uppercase it.
- Form encoding means the Content-Type default only. The program does not encode the body further.
