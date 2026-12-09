# Contract: Request Shape

Extends [the fetch contract](../../001-fetch-body/contracts/fetch.md). With no request flags, that contract still holds.

## Flags

```text
-X METHOD
--request METHOD
-XMETHOD
--request=METHOD
-H HEADER
--header HEADER
--header=HEADER
-d DATA
--data DATA
--data-binary DATA
```

`-d @path` and `--data-binary @path` read a file. `@-` reads standard input.

## Method and body

| Command, after the URL flags | Method | Body |
|------------------------------|--------|------|
| (none) | `GET` | absent |
| `-d a=1 -d b=2` | `POST` | `a=1&b=2` |
| `-d` with value `a=1`, a newline, then `b` | `POST` | `a=1b` |
| `--data-binary` with value `a=1` and a trailing newline | `POST` | `a=1` plus that newline |
| `-X PUT` | `PUT` | absent |
| `-X GET -d hello` | `GET` | `hello` |
| `-X post` | `post` | absent |

A body adds these headers unless the user replaced or deleted them:

```text
Content-Type: application/x-www-form-urlencoded
Content-Length: <decimal length>
```

`-X POST` with no data sends no Content-Type and no Content-Length.

## Headers

Start from the fetch-contract defaults.

| Flag | On the wire |
|------|-------------|
| `-H "Accept: text/plain"` | one `Accept: text/plain`, not `Accept: */*` |
| `-H "User-Agent:"` | no User-Agent line |
| `-H "X-Empty;"` | `X-Empty:` with an empty value |
| `-H "Host:"` | no Host line |
| `-H "Content-Type: text/plain"` together with `-d hi` | that Content-Type, not the form type |
| `-H "Content-Type:"` together with `-d hi` | no Content-Type line |

User names that are not defaults follow the defaults, in command order. CR or LF in a name or a value exits 2 and sends nothing.

## Exits added

| Condition | Exit | Standard error |
|-----------|------|----------------|
| Method missing or not a token | 2 | `zurl: bad method` |
| Header missing a colon and not ending in `;` | 2 | `zurl: bad header` |
| `@path` cannot be read | 26 | `zurl: could not read data` |

`--data-raw`, `-G`, and `-F` stay unknown. They exit 2.

## Listener check

`-H "Accept: text/plain" -H "User-Agent:" -H "X-Trace: 1" -d a=1` to `http://127.0.0.1/submit` sends:

```text
POST /submit HTTP/1.1
Host: 127.0.0.1
Accept: text/plain
Content-Type: application/x-www-form-urlencoded
Content-Length: 3
X-Trace: 1

a=1
```

No User-Agent line. The body is `a=1`.
