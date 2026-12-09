# Data Model: Redirects and Fail

## Policy

On the Invocation, beside the wave 003 destination.

| Field | Default | Set by |
|-------|---------|--------|
| follow | false | `-L`, `--location` |
| max_redirs | 50 | `--max-redirs N` for N >= 0 |
| fail | false | `-f`, `--fail` |

`--max-redirs` without `-L` stores the number and follows nothing. A negative N is exit 2, not a Policy.

## Hop

One request and one response. The loop holds:

| Field | Notes |
|-------|-------|
| target | The URL for this hop. The first is the user's URL. |
| method | Wave 002's slice, replaced by `GET` when a 301, 302, or 303 is followed. |
| headers | Wave 002's folded list, then the deletions below. |
| body | Wave 002's buffer, or none after a 301, 302, or 303. |
| follows | How many follows have already been done. The first hop is zero. |

When a follow is taken:

| Status | Next method | Next body | Headers removed |
|--------|-------------|-----------|-----------------|
| 301, 302, 303 | `GET` | none | `Content-Type`, `Content-Length`, and, if the host name changed, `Authorization` and `Cookie` |
| 307, 308 | unchanged | unchanged | `Authorization` and `Cookie` only if the host name changed |

Host name comparison is case-insensitive. The port is ignored. `Example.com:443` and `example.com:8443` are the same host name.

## Final response

The hop that is not followed. The destination from wave 003 opens only for this hop, and only when the outcome is a normal completion.

| Condition | Exit | Destination |
|-----------|------|-------------|
| Cap would be exceeded | 47 | not opened |
| Next scheme is not `http` or `https` | 1 | not opened |
| `fail` and final status >= 400 | 22 | not opened |
| Otherwise | the wave 001 code for that hop | opened for a completed body |

Silence from wave 003 still decides whether exit 47, 22, and 1 print a line.
