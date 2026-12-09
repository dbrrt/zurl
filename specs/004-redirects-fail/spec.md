# Feature Specification: Redirects and Fail

**Feature Branch**: `004-redirects-fail`

**Created**: 2026-12-09

**Status**: Draft

**Input**: User description: "Fourth wave of the curl clone: follow redirects the way curl does, and optionally fail on HTTP error statuses."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Follow a redirect (Priority: P1)

A person passes `-L` or `--location` and a 301, 302, 303, 307, or 308 with a
`Location` header is requested again at that target. Without `-L`, wave 001
still returns the redirect response itself.

**Why this priority**: Most public URLs answer once with a redirect. A clone
that stops there does not fetch the page the user asked for.

**Independent Test**: Serve a 302 to a second local path that returns a known
body. Without `-L`, the body is the 302 body. With `-L`, the body is the
second response.

**Acceptance Scenarios**:

1. **Given** a 302 with a `Location` and no `-L`, **When** the user fetches it, **Then** the body is the 302 body, the exit is 0, and the target is not requested.
2. **Given** the same 302 and `-L`, **When** the user fetches it, **Then** the body is the final response body and the exit is 0.
3. **Given** a 301, 302, or 303 and a request that had a method and a body, **When** `-L` follows it, **Then** the next request is GET and has no body.
4. **Given** a 307 or 308 and a request that had a method and a body, **When** `-L` follows it, **Then** the next request uses the same method and the same body.

---

### User Story 2 - Stop after too many hops (Priority: P1)

A person can cap the hops with `--max-redirs`. The default cap is 50. One hop
past the cap exits 47 and writes no body.

**Why this priority**: An uncapped redirect loop must not run forever.

**Independent Test**: Point two local paths at each other, pass `--max-redirs 1`,
and confirm exit 47 and no body file.

**Acceptance Scenarios**:

1. **Given** a chain longer than 50 and `-L` with no cap flag, **When** the user fetches it, **Then** the exit is 47 and no body is written.
2. **Given** `--max-redirs 0` and `-L`, **When** the first response is a redirect, **Then** that first response is the result and the target is not requested.
3. **Given** `--max-redirs` with a negative number, **When** the user runs it, **Then** the exit is 2 and no transfer starts.

---

### User Story 3 - Fail on an HTTP error (Priority: P1)

A person passes `-f` or `--fail` and a final status of 400 or higher exits 22.
The body is not written to standard output or to the output file. Statuses
below 400, including a redirect the user did not follow, are unchanged.

**Why this priority**: Scripts need a non-zero exit for a missing page, which
curl does not do unless asked.

**Independent Test**: Fetch a local 404 with `-f` and confirm exit 22 and no
body. Fetch the same URL without `-f` and confirm exit 0 and the body.

**Acceptance Scenarios**:

1. **Given** a final status 404 and `-f`, **When** the user fetches it, **Then** the exit is 22 and the body is not written.
2. **Given** the same 404 without `-f`, **When** the user fetches it, **Then** the exit is 0 and the body is written.
3. **Given** `-L` that lands on a 200, **When** `-f` is also set, **Then** the final body is written and the exit is 0.
4. **Given** `-f` and a 302 without `-L`, **When** the user fetches it, **Then** the exit is 0 and the 302 body is written.

---

### User Story 4 - Do not carry secrets to another host (Priority: P2)

A person who set `Authorization` or `Cookie` keeps those headers on a redirect
to the same host name, and loses them when the host name changes. Other
headers are still sent.

**Why this priority**: Following a redirect to another site must not forward
credentials the user set.

**Independent Test**: Send `-H "Authorization: Bearer s"` and `-L` to a
redirect whose host name differs, and confirm the second request has no
Authorization header.

**Acceptance Scenarios**:

1. **Given** a redirect to the same host name, **When** the user had set Authorization, **Then** the next request still has it.
2. **Given** a redirect to a different host name, **When** the user had set Authorization or Cookie, **Then** the next request has neither, and other user headers remain.
3. **Given** a `Location` whose scheme is not `http` or `https`, **When** `-L` would follow it, **Then** the exit is 1 and no body is written.

---

### Edge Cases

- A 300, 304, or 305 is not followed, even with `-L`. The response the server sent is the result.
- A 3xx with no `Location` is not followed.
- `Location` may be absolute, protocol-relative (`//host/path`), or relative to the current URL.
- Host comparison ignores case and ignores the port. `https://Example.com` and `https://example.com:8443` are the same host name.
- `-f` looks at the final response only. An intermediate redirect is not an HTTP failure.
- Exit 47 wins over `-f` when the cap is exceeded. No body is written.
- `--location-trusted` is not this wave. It exits 2.
- `--fail-with-body` is not this wave. It exits 2.
- With `-o`, a failed `-f` or a too-many-redirects result does not leave the body in the file. A file opened for a hop that is later discarded is not the successful save.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-401**: Without `-L` or `--location`, a 3xx MUST be delivered as the response, as in wave 001. The `Location` target MUST NOT be requested.
- **FR-402**: With `-L`, a 301, 302, 303, 307, or 308 that has a `Location` MUST be followed, up to the cap. Any other status, and a 3xx with no `Location`, MUST be the final response.
- **FR-403**: On 301, 302, and 303, the next request MUST be GET with no body, and `Content-Type` and `Content-Length` from the previous request MUST NOT be sent. On 307 and 308, the method and the body MUST be sent again.
- **FR-404**: The default cap MUST be 50. `--max-redirs N` for `N` >= 0 MUST set the cap. Exceeding it MUST exit 47 and MUST NOT write a body. A negative value MUST exit 2.
- **FR-405**: A `Location` MUST be resolved against the current URL. A next hop whose scheme is not `http` or `https` MUST exit 1 and MUST NOT write a body.
- **FR-406**: On a host-name change, `Authorization` and `Cookie` MUST be dropped. Other headers MUST be kept. The same host name MUST keep `Authorization` and `Cookie`. Comparison MUST ignore case and MUST ignore port.
- **FR-407**: `-f` and `--fail` MUST exit 22 when the final status is 400 or higher, and MUST NOT write that body. A final status below 400 MUST be unchanged. Without the flag, wave 001's rule (any completed status exits 0) MUST stand.
- **FR-408**: `--help` MUST name the earlier flags and `-L`, `--location`, `--max-redirs`, `-f`, and `--fail`.
- **FR-409**: Redirects MUST NOT be followed unless the user passed `-L`. The program MUST NOT add a `Referer` header while following.

### Key Entities

- **Hop**: One request and its response. A follow continues from `Location`. The cap counts follows, not the first request.
- **Final response**: The hop that is not followed. `-f` and the destination apply to this response only.
- **Carried headers**: The header list after wave 002's rules, minus `Authorization` and `Cookie` when the host name changed, and minus the body headers when the method became GET.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-401**: A user who passes `-L` on a 302 receives the target's body. The same user without `-L` receives the 302 body and the target is not contacted.
- **SC-402**: A user whose redirect chain exceeds the cap sees exit 47 and no saved body.
- **SC-403**: A user who passes `-f` on a 404 sees exit 22 and no body. Without `-f`, the same URL exits 0 and the body is kept.
- **SC-404**: A user who set Authorization and follows a redirect to another host name does not send that header on the next hop.

## Assumptions

- Waves 001 through 003 are already specified. This wave uses their request, their destination, and their silence flag.
- The cap default of 50 matches curl. `--max-redirs` without `-L` is stored and does not by itself follow.
- 300 and 305 are not follows. Proxies are a later wave, so 305 is an ordinary final response.
- Same-host means the same host name. A different port does not strip Authorization.
- `--location-trusted` would keep Authorization across hosts. It is a later wave, so the safe rule is the only rule.
- Intermediate redirect bodies are not written to the destination.
