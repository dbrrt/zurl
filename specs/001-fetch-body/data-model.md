# Data Model: Fetch a Body

## Invocation

`options.Invocation`, parsed before any socket.

| Field | Required | Notes |
|-------|----------|-------|
| url | yes | The one positional argument, after `--` if present. |
| help | no | `--help`. When set, `url` is absent and the process exits 0. |
| version | no | `--version`. Same rule. |

No method, headers, body, destination, or redirect policy. Those arrive in later waves. A second positional, an unknown flag, or a missing URL is not an Invocation. It is exit 2.

## Target

The result of parsing `url`, rejected before connect.

| Check | Result |
|-------|--------|
| Not a URL | Exit 3, `zurl: malformed URL`. |
| Scheme other than `http` or `https`, case-insensitive | Exit 1, `zurl: unsupported scheme: <scheme>`. |
| `user` or `password` is set | Exit 3, `zurl: authentication in the URL is not supported`. |
| Fragment | Discarded. Not sent. |
| Empty path | Request target is `/`. |
| Port absent | 80 for `http`, 443 for `https`. Omitted from `Host`. |
| Port present | Included in `Host`, including when it is the default. |

`Host` for an IPv6 literal keeps the brackets.

## Outcome

What `main` prints and returns.

| Field | Notes |
|-------|-------|
| exit | One of the codes in [contracts/fetch.md](./contracts/fetch.md). |
| stdout | The body for exit 0, or a prefix then exit 23 or 56. Empty for the other failures. |
| stderr | Empty on exit 0, on `--help`, and on `--version`. Otherwise one `zurl:` line. |

## Response body

Not stored. `transfer.zig` classifies the head, then streams.

| Head | Body |
|------|------|
| 1xx | Ignore. Read the next head. |
| 204 or 304 | Empty. |
| `Transfer-Encoding: chunked` | `ChunkParser` output. |
| `Content-Length: N` | Exactly N bytes. Fewer is exit 56. |
| Otherwise | Bytes until the peer closes. |
