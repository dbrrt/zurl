# Contract: Redirects and Fail

Extends the fetch, request, and output contracts.

## Flags

```text
-L
--location
--max-redirs N
-f
--fail
```

`--location-trusted` and `--fail-with-body` are unknown and exit 2.

## When the next URL is requested

| Flags | First status | What the user receives |
|-------|--------------|------------------------|
| none | 302 with `Location` | the 302 body, exit 0, target not requested |
| `-L` | 302 with `Location` | the target's body, exit 0 |
| `-L` | 200 | that body, one request |
| `-L` | 302 with no `Location` | the 302 body, exit 0 |
| `-L` | 300, 304, or 305 | that response, target not requested |
| `--max-redirs 0 -L` | 302 with `Location` | the 302 body, target not requested |

`Location` may be absolute, `//host/path` (current scheme), or a relative path. It is resolved against the URL that was just requested.

## Method on the next hop

The first hop is a POST with a body.

| Status | Next request |
|--------|----------------|
| 301, 302, 303 | `GET`, no body, no Content-Type, no Content-Length |
| 307, 308 | `POST`, the same body |

## Headers on a host change

The user set `Authorization`, `Cookie`, and `X-Trace`.

| Next host | Sent on the next hop |
|-----------|----------------------|
| same name, any port, any case | all three |
| different name | `X-Trace` only |

No hop adds `Referer`.

## Cap and fail

| Situation | Exit | Body destination |
|-----------|------|------------------|
| Follows would exceed 50, or the user's `--max-redirs` | 47 | not written |
| `-f` and final status 404 | 22 | not written |
| `-f -L` and the final status is 200 | 0 | written |
| `-f` and a 302, without `-L` | 0 | the 302 body is written |
| `-L` to a `ftp:` URL | 1 | not written |
| `--max-redirs -1` | 2 | no connection |

Exit 47's error line is `zurl: too many redirects`. Exit 22's line is `zurl: HTTP error`. Silence from wave 003 applies to both.

## Listener check

Path `/go` returns 302 and `Location: /land`. Path `/land` returns 200 and `ok`.

- `zurl http://127.0.0.1:<port>/go` writes the 302 body, exits 0, and does not request `/land`.
- `zurl -L http://127.0.0.1:<port>/go` writes `ok` and exits 0.
- `zurl -L -f http://127.0.0.1:<port>/missing`, where `/missing` is 404, exits 22 and creates no `-o` file.
