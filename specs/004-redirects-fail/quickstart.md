# Quickstart: Redirects and Fail

## Prerequisites

Waves 001 through 003 are implemented. Zig 0.16.0.

## Run

```sh
zig build test
```

## Expected

- Tests exit 0.
- The listener check in [contracts/redirects.md](./contracts/redirects.md) matches: no `-L` stops at the 302, `-L` returns `ok`, and `-L -f` on a 404 exits 22 without creating the `-o` file.
- A 301 after `-X POST -d hi` is followed with GET and no body. A 307 is followed with POST and `hi`.
- `Authorization` is absent on a hop whose host name changed, and present on a hop that only changed port.
- A chain longer than `--max-redirs 1` exits 47 and writes no file.
- `--location-trusted` exits 2.

## Failure

A redirect followed without `-L`, a 303 that keeps the POST body, an output file created for a 404 under `-f`, or a use of `std.http.Client`'s own redirect loop fails the wave.
