# zurl waves

zurl is a command-line transfer tool in the shape of curl. It fetches one
`http` or `https` URL over HTTP/1.1 and exits. It is not a library, and it
does not speak the rest of curl's protocols.

Wave 001's GET is in the source tree. `--grpc` is also in the tree. It is not
a curl flag and it is not part of this order. Waves 002 through 004 are
specified and planned. Their flags are not accepted yet. They do not have
`tasks.md`. The next implementation step is `/speckit-tasks` on wave 001, then
002, 003, and 004. Waves 005 through 014 are the feature order after that.
They are not specified yet. A flag from a later wave still exits 2.

The work is aimed at performance. Waves 005 through 014 stay the feature
order, and each of them has to pass the gate below. There is no separate
sequence of optimization waves: a one-shot GET is already close to the cost
of spawning a process, and the body path already matches curl.

## Performance

ReleaseFast `zurl`, curl 8.7.1, loopback, stdout discarded, Apple M4 Pro.
Times are p50. The spawn floor is `/usr/bin/true` in the same harness.

| Workload | zurl | curl |
|----------|------|------|
| Spawn floor (`/usr/bin/true`) | 1.31 ms | 1.31 ms |
| `--version` | 1.93 ms | 5.49 ms |
| GET, 13 bytes | 2.19 ms | 5.96 ms |
| GET, 8 MiB | 4.18 ms | 7.87 ms |
| HTTPS handshake, then exit 60 on an untrusted local certificate | 4.04 ms | 10.01 ms |

`zurl --version` is 0.6 ms over the spawn floor. A 13-byte GET is 0.3 ms over
`--version`. The 8 MiB body adds about 2 ms for zurl and about 2 ms for curl,
so the throughput is the same and the gap is startup. curl `-k` against that
same TLS server, which skips verification and returns the body, took 8.60 ms.

A later wave must not make the flagless GET slower than curl on either
sample. `--version` stays within 1 ms of `/usr/bin/true` in this harness. The
comparison is re-run on the ReleaseFast binary before the wave is accepted.
New flags pay their cost only when the user passes them. The flagless request
stays the one wave 001 sends.

Connection pooling is out. One invocation still performs one transfer and
exits, so a pool has nothing to reuse. HTTP/2 is not a performance wave for
this GET.

## Order

| Wave | Directory | Depends on | Delivers |
|------|-----------|------------|----------|
| 001 | `specs/001-fetch-body` | — | `zurl URL`. GET the body to standard output. Transport failures use curl's exit codes. No other flags. |
| 002 | `specs/002-request-shape` | 001 | `-X`, `-H`, `-d`, and `--data-binary`. The user can set the method, replace or remove a header, and send a body. |
| 003 | `specs/003-save-output` | 001 | `-o`, `-O`, `-s`, and `-S`. The body can go to a file. Silence hides the error line and does not change the exit code. |
| 004 | `specs/004-redirects-fail` | 002, 003 | `-L`, `--max-redirs`, and `-f`. Redirects follow curl's method rules. An HTTP error can fail the transfer and write no body. |
| 005 | `specs/005-timeouts` | 004 | `-m` and `--connect-timeout`. The transfer can end before the operating system gives up. Exit 28. |
| 006 | `specs/006-response-headers` | 004 | `-i`, `-D`, and `-I`. Response headers can be shown, saved, or requested alone. |
| 007 | `specs/007-query-data` | 002 | `-G`, `--data-raw`, and `--data-urlencode`. Data can land on the query string, skip `@`, or be encoded. |
| 008 | `specs/008-write-out` | 004, 005 | `-w`. After the transfer, a fixed set of facts can be printed. |
| 009 | `specs/009-compressed` | 001 | `--compressed`. The request asks for gzip, deflate, or zstd, and the body written is the decoded body. |
| 010 | `specs/010-cookies` | 004 | `-b` and `-c`. Cookies are sent and stored only when the user points at them. |
| 011 | `specs/011-auth` | 004 | `-u`, `--oauth2-bearer`, `--netrc`, and `--netrc-file`. A URL userinfo becomes Basic authentication. |
| 012 | `specs/012-tls-trust` | 001 | `-k`, `--cacert`, `--cert`, and `--key`. Verification can be skipped, a trust root added, or a client certificate sent. |
| 013 | `specs/013-location-trusted` | 004, 011 | `--location-trusted`. A redirect to another host name may keep `Authorization`. |
| 014 | `specs/014-proxy` | 005, 011 | `-x`. One explicit HTTP proxy. Environment proxy variables stay unread. |

002 and 003 both edit the command parser, and 003 does not require 002's
request shape to be correct for a plain GET. They are still implemented in
order, because 004 needs both: a redirect rewrites the method and the body,
and `--fail` must not write the file from 003. Do not implement them together.

005 through 014 are also one implementation sequence. Several of them edit
`options.zig` and the same transfer. Do not implement them together. A wave
that does not name an earlier flag leaves that flag as a usage error. Each of
them re-runs the performance table before it is accepted.

`.specify/feature.json` points at `specs/001-fetch-body`, which is the wave
to task next.

## What each new wave keeps

### 005 — Timeouts

`-m` and `--max-time` bound the whole invocation, including every hop of 004.
`--connect-timeout` bounds each TCP connection. Either deadline expiring exits
28 and writes no successful body. A missing number, a negative number, or a
zero that curl rejects exits 2 before a connection. No deadline flag means the
operating system still decides, as in 001.

### 006 — Response headers

`-i` writes the response status line and headers before the body, to the same
destination 003 chose. `-D` writes those header bytes to a separate file and
does not put them in the body destination. `-I` sends HEAD and writes headers
with no body. `-f` still writes nothing: no headers and no body. `-I` does not
follow redirects unless `-L` is also set. Header bytes are the bytes received.
They are not reformatted.

### 007 — Query data

This finishes the data spellings 002 left open.

`--data-raw` posts the bytes as written. It does not strip newlines, and it
does not treat `@` as a file. `-d` still strips newlines and still reads
`@file`. `--data-urlencode` encodes one piece the way curl encodes that flag,
then joins with `&` like the other data pieces.

`-G` appends the joined data to the URL query and sends no body. The method
stays GET unless `-X` set one. The form `Content-Type` is not added when `-G`
removed the body. Without `-G`, `--data-urlencode` is still a body piece.

`-F` is not this wave.

### 008 — Write-out

`-w` prints after a finished transfer. The body destination is unchanged.
`-s` does not suppress `-w`. The format string supports these names only:
`http_code`, `exitcode`, `size_download`, `time_total`, `url_effective`, and
`num_redirects`. `time_total` covers the whole invocation, so this wave sits
after the 005 deadlines. `num_redirects` and `url_effective` use the 004 hop
result. A name outside this set is specified to match curl for that name when
the spec is written, rather than inventing a second spelling. No progress
meter is added.

### 009 — Compressed

`--compressed` is the specification that allows `Accept-Encoding`. The request
advertises gzip, deflate, and zstd, which the Zig 0.16 standard library can
decode. It does not advertise brotli. The body written is the decoded body.
The wire bytes are not the destination. An encoding outside those three, or a
body that does not decode, is a failed transfer. Without the flag, wave 001's
rule stands: no `Accept-Encoding`, and the body is not decoded.

### 010 — Cookies

`-b` sends cookies. A value that contains `=` is a cookie header. Any other
value is a Netscape cookie-jar file. `-c` writes the jar after the transfer,
including cookies stored while `-L` followed hops. No jar is read or written
unless the user passed these flags. There is no default cookie path.

004 still drops a `Cookie` header when the host name changes. This wave does
not add `--location-trusted` behavior for cookies.

### 011 — Authentication

`-u` sends Basic authentication. The password may be left empty, or read the
way curl reads a trailing colon. `--oauth2-bearer` sends
`Authorization: Bearer` with the token the user wrote. Both are ordinary
headers after that, so 004 still drops `Authorization` when the host name
changes.

A URL that carries a username or password is no longer exit 3. It is Basic
authentication for the target, the same as `-u`. Until this wave, that URL
still exits 3.

`--netrc` reads `$HOME/.netrc` because the user passed the flag.
`--netrc-file` reads the path the user named. Nothing reads a netrc file
otherwise. Digest, NTLM, and Negotiate stay unspecified.

### 012 — TLS trust

`-k` connects even when certificate verification would have exited 60. The
certificate is still parsed far enough to complete the handshake the standard
library allows. `--cacert` adds one PEM trust root for that invocation.
`--cert` and `--key` send one client certificate and its private key. A file
that cannot be read fails before the handshake is treated as success. This
wave does not change which hosts receive `Authorization`.

### 013 — Location trusted

`--location-trusted` is `-L` plus one exception to 004: `Authorization` is
kept when the host name changes. `Cookie` is still dropped on that change.
Without the flag, 004's strip stands. The flag without a redirect to another
host changes nothing. `--fail-with-body` is still not this wave.

### 014 — Proxy

`-x` sends that one transfer through the HTTP proxy URL the user wrote. An
`https` target uses CONNECT. A proxy URL may carry its own userinfo. That
userinfo authenticates to the proxy. It is not the target authentication from
011. Timeouts from 005 cover the proxy connection and the tunneled transfer.

`http_proxy`, `https_proxy`, `all_proxy`, and `NO_PROXY` are not read. Curl
reads them by default. Principle V forbids that until this constitution is
amended, so this wave does not implement that half of curl's proxy behavior.
A later wave can add it only after that amendment. SOCKS proxies are not this
wave.

## Still unscheduled

These wait for their own specification. Until then the program rejects the
flag instead of guessing:

- Multipart upload (`-F`, `--form-string`). 007's data flags are not a form.
- Resume (`-C`) and a progress meter. 008 prints facts. It does not draw a
  meter, and `-s` does not grow a new meaning for one.
- More than one URL. One destination and one proxy flag assume one URL.
- HTTP/2 and HTTP/3. The transfer stays HTTP/1.1 from the standard library.
  `--grpc` is a separate cleartext HTTP/2 path and these waves do not extend
  it.
- Any scheme other than `http` and `https`.
- A config file, and a library API.
- Digest authentication, brotli, and proxy environment variables.

Proxy environment variables also wait on a constitution amendment. Reading
them with no flag would break Principle V.
