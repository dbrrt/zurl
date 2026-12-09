# Contract: Fetch a Body

The oracle for wave 001. Tests compare these bytes.

## Usage

```text
zurl [--help] [--version] [--] URL
```

`--help` and `--version` must not be followed by a URL. `--` ends flags.

## Request

`zurl http://example.com/a/b?x=1#frag` sends:

```text
GET /a/b?x=1 HTTP/1.1
Host: example.com
User-Agent: zurl/0.0.0
Accept: */*

```

Each line ends in CRLF, including the blank line. The fragment is absent. No `Accept-Encoding`, no `Connection`, no `Content-Length`, no body.

| URL | Request target | Host |
|-----|----------------|------|
| `http://example.com` | `/` | `example.com` |
| `http://example.com:8080/a` | `/a` | `example.com:8080` |
| `https://example.com/a` | `/a` | `example.com` |
| `http://[::1]:8080/a` | `/a` | `[::1]:8080` |

Scheme comparison is case-insensitive. `HTTP://example.com/` is `http`.

## Standard output

The body bytes, and nothing else, when the exit is 0. A body that does not end in a newline is not given one.

A 302 is that response's body. The `Location` URL is not requested.

## Exit codes

| Condition | Exit | Standard error |
|-----------|------|----------------|
| Body delivered, any final status | 0 | empty |
| `--help` or `--version` | 0 | empty |
| No URL, extra positional, unknown flag | 2 | `zurl: ` and the reason |
| Malformed URL, or userinfo in the URL | 3 | `zurl: malformed URL` or `zurl: authentication in the URL is not supported` |
| Scheme other than `http` or `https` | 1 | `zurl: unsupported scheme: ftp` (the scheme that was written) |
| Name does not resolve | 6 | `zurl: could not resolve host` |
| Connection refused or timed out by the OS | 7 | `zurl: could not connect` |
| TLS handshake failed, other than a certificate error | 35 | `zurl: TLS handshake failed` |
| Certificate error from `std.crypto.tls.Client` | 60 | `zurl: certificate verify failed` |
| Standard output could not be written | 23 | `zurl: write error` |
| Short body, or a response that is not HTTP | 56 | `zurl: transfer closed early` |

Exit 2, 3, and 1 happen before a socket. Exit 7, 6, 35, and 60 write no body. Exit 23 and 56 may already have written a prefix.

`--version` prints exactly `zurl 0.0.0` and a newline. `--help` names `zurl`, `--help`, `--version`, and the URL.

## Listener checks

A loopback server can assert the request bytes above.

- Status 200, body `hi`, no chunking: stdout is `hi`, exit 0.
- Status 404, body `no`: stdout is `no`, exit 0.
- Status 302, body `go`, `Location: http://127.0.0.1/elsewhere`: stdout is `go`, exit 0, and `/elsewhere` is not requested.
- Status 204 and `Content-Length: 0`: stdout empty, exit 0, without waiting for the peer to close.
- Chunked `4\r\nwiki\r\n0\r\n\r\n`: stdout is `wiki`.
- `https://127.0.0.1:<plain-port>/` exits 35.
- The certificate classifier returns 60 for `error.CertificateExpired`, `error.CertificateHostMismatch`, `error.CertificateNotYetValid`, and `error.TlsCertificateNotVerified`.
