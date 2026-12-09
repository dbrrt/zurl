<!--
Sync Impact Report
- Version change: (unratified template) → 1.0.0
- Modified principles:
  - [PRINCIPLE_1_NAME] → I. The Request Is What Was Asked
  - [PRINCIPLE_2_NAME] → II. The Body Written Is the Body Received
  - [PRINCIPLE_3_NAME] → III. The Exit Status Tells the Truth
  - [PRINCIPLE_4_NAME] → IV. An Implemented Flag Matches curl
  - [PRINCIPLE_5_NAME] → V. Nothing Is Remembered
- Added sections:
  - Product
  - Development Workflow
- Removed sections: none (template placeholders replaced)
- Product: a TLS certificate rejection is classified from the standard
  library's certificate errors. Zig 0.16 has no TLS server, so that one
  failure is not demonstrated against a listener.
- Follow-up TODOs: none
-->

# zurl Constitution

## Core Principles

### I. The Request Is What Was Asked

The method, the target, the headers, and the body the user named are what is
sent. zurl MUST NOT add, rewrite, or drop a header the user set. The only
headers it may add are the ones a transfer cannot omit when the user did not
set them: `Host`, and `Content-Length` when the body length is known. A header
the user set replaces the default of the same name. zurl MUST NOT send
`Accept-Encoding`, and MUST NOT decompress a response, unless a specification
says the user asked for that. A URL fragment is not part of the request.

### II. The Body Written Is the Body Received

The bytes written to the destination are the response body after chunked
transfer decoding, in order. zurl MUST NOT pretty-print, recode, or append a
newline the server did not send. A short read or a short write is a failed
transfer. zurl MUST NOT report success for a partial body.

### III. The Exit Status Tells the Truth

Exit 0 means the transfer finished under the rules of that invocation. A usage
error, a malformed URL, an unsupported scheme, a name that does not resolve, a
refused connection, a TLS failure, a protocol error, or an HTTP status the user
asked to treat as failure MUST be a non-zero exit. Unless the user asked for
silence, the same failure MUST produce one message on standard error. An HTTP
4xx or 5xx is success until the user passes the fail option. An option this
program does not implement MUST be rejected. It MUST NOT be ignored. Success
MUST NOT print an error line.

### IV. An Implemented Flag Matches curl

Where zurl implements a curl option, the spelling and the observable result
match curl for that option, including the exit code that option produces. zurl
MUST NOT give a curl spelling a different meaning. A second spelling for the
same behavior is rejected. Behavior curl only shows for an option zurl does
not implement is out of scope, and that option MUST fail as usage.

### V. Nothing Is Remembered

Each invocation reads its arguments, performs that transfer, and exits. zurl
MUST NOT read a config file, a cookie jar, a netrc file, or proxy environment
variables until a specification names that input and the user pointed at it.
Credentials do not persist between runs. There is no library API until its own
specification. The program does not listen and does not stay running.

## Product

zurl is a command-line transfer tool. The binary is `zurl`. The language is
Zig. The compiler is the version pinned in `build.zig.zon` (0.16.0). HTTP and
TLS come from the Zig standard library. The program MUST NOT link libcurl,
OpenSSL, or another HTTP stack.

The first product speaks `http` and `https` over HTTP/1.1, one URL per
invocation. Other schemes, HTTP/2, HTTP/3, cookies, compression, proxies,
authentication helpers, timeouts, a progress meter, and a library API wait for
their own specifications. The program is a host executable. It is not built
for freestanding wasm, because it opens sockets.

A behavior a wave claims MUST be demonstrated against a listener the test
starts. The one exception is a TLS certificate rejection: Zig 0.16 has no
TLS server, so that failure is demonstrated by classifying the standard
library's certificate errors. `zig build test` MUST pass with no route to
the public internet. Tests live in the Zig sources, not in a separate test
tree.

## Development Workflow

Work follows Spec Kit: constitution, specification, plan, tasks, then
implementation. Waves are sequential specifications. A later wave MUST NOT be
implemented before the waves it depends on. The first four waves edit the same
command, so they are not implemented in parallel. Order is fixed in
`specs/ROADMAP.md`.

A change is acceptable only when all of the following hold:

- It complies with Principles I–V.
- `zig build test` passes.
- The command contract for each implemented wave still matches that contract.
- A curl flag was specified before the program accepted it.

Reviewers reject a change that follows a redirect the user did not ask for,
hides a transport failure behind exit 0, ignores an unknown flag, or links
another HTTP stack.

## Governance

This constitution supersedes informal curl compatibility and style
preferences. Specs, plans, and tasks MUST be checked against it before
implementation. If a proposal conflicts with a principle, the principle wins
unless this document is amended first.

Amendments are pull requests that change this file, state the version bump,
and list which principles changed. Versioning is semantic:

- MAJOR: a principle is removed or redefined so existing decisions no longer
  comply.
- MINOR: a new principle or a materially expanded rule.
- PATCH: wording that does not change what is required.

Ratification and amendment dates use ISO `YYYY-MM-DD`. Compliance is reviewed
when a wave is planned and again when it is implemented. The behavior
reference for an implemented flag is curl's documented result for that flag.
Where this constitution and a curl man page disagree about a flag zurl has
specified, the specification states the difference and this file is amended
first if a principle would otherwise break.

**Version**: 1.0.0 | **Ratified**: 2026-12-09 | **Last Amended**: 2026-12-09
