# Quickstart: Request Shape

## Prerequisites

Wave 001 is implemented. Zig 0.16.0.

## Run

```sh
zig build test
```

## Expected

- Tests exit 0.
- A request with no new flags still matches the fetch contract, including the `User-Agent` and the lack of a body.
- The listener check in [contracts/request.md](./contracts/request.md) matches byte for byte.
- `-X GET -d hello` is a GET with that body.
- `-d` drops a newline. `--data-binary` keeps it.
- `-d @` a missing path exits 26 and the listener accepts no connection.
- `-H "User-Agent:"` removes the header.

## Failure

A second Accept line, an uppercased method the user did not write, a body the standard client refused to send, or a wave 001 fixture that changed fails the wave.
