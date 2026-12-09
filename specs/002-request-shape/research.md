# Research: Request Shape

## Decision: The method is a slice

**Decision**: Store the method as `[]const u8`. No `-X` and no body selects `GET`. No `-X` and a body selects `POST`. `-X` stores the bytes after the flag, with one leading or trailing ASCII space rejected as usage. The token test is the HTTP `tchar` set. Anything else, including empty, is exit 2.

**Rationale**: `std.http.Method` has nine tags and `@tagName` is always uppercase. `curl -X post` sends `post`. `curl -X GET -d hello` sends a GET with a body. `sendBody` asserts `requestHasBody()`, which is false for GET, so the standard client cannot do the second one.

**Alternatives considered**: Uppercase a known method and reject the rest. That gives `-X post` a meaning curl does not give it. Rejected.

## Decision: Header instructions are a list, then a fold

**Decision**: Each `-H` is parsed into one of three operations, matched by header name without regard to case.

| Written | Operation |
|---------|-----------|
| `Name: value` | Replace. One entry, user's casing, value with one leading space skipped if present. |
| `Name:` | Delete. The name is absent, including a default. |
| `Name;` | Replace with an empty value. The sent line is the user's name, a colon, and CRLF. |

Defaults are inserted first as Replace operations for `Host`, `User-Agent`, and `Accept`. A body also inserts `Content-Type` and `Content-Length`. User operations then fold over that list. The last operation for a name wins. Extra names keep command order.

**Rationale**: Principle I. A later `-H "Host:"` must remove the default Host, and the program must not put it back. Folding by name stops a second `Accept` line.

**Alternatives considered**: Append user headers after defaults and hope servers use the last one. Two `Accept` lines are not what `-H` means. Rejected.

## Decision: Join body pieces, then one length

**Decision**: Each `-d` / `--data` piece drops `\r` and `\n`. Each `--data-binary` piece is kept. Pieces join with `&` in command order, including a mix of the two flags. `@path` reads the file first, then the newline rule runs. `@-` reads standard input until EOF. The result is one buffer. If it exists, and the user did not set or delete `Content-Type`, the default value is `application/x-www-form-urlencoded`. If the user did not delete `Content-Length`, its value is the decimal length. There is no chunked request body in this wave.

**Rationale**: This is curl's `-d` versus `--data-binary` split. The form type is a default header, so `-H "Content-Type:"` removes it and `-H "Content-Type: text/plain"` replaces it. Length is known because the buffer exists before connect.

**Alternatives considered**: `--data-raw` in this wave. The roadmap leaves it unspecified, so the flag stays exit 2. Encoding the body as a form. The user already wrote the bytes.

## Decision: Exit 26 is a read, before connect

**Decision**: A data path that cannot be opened or read exits 26 with `zurl: could not read data`. A directory is the same exit. No socket is opened.

**Rationale**: Curl uses 26 (`CURLE_READ_ERROR`) for a data file it cannot read. Doing it before connect keeps a missing file from looking like a transfer failure.

**Alternatives considered**: Exit 2. That collapses usage and I/O. The spec names 26.
