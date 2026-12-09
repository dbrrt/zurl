# Quickstart: Save Output

## Prerequisites

Waves 001 and 002 are implemented. Zig 0.16.0.

## Run

```sh
zig build test
```

## Expected

- Tests exit 0.
- `-o` writes the listener's body to the named file and leaves standard output empty.
- `-O` on `/a/b.txt` creates `b.txt` and does not create a file for a URL whose path is `/`.
- `%2e%2e` is rejected and no file appears.
- `-s` on a closed port exits 7 with empty standard error. `-sS` exits 7 with the error line.
- `-o` together with `-O` exits 2 and creates no file.
- A wave 001 request fixture is unchanged.

## Failure

A created parent directory, a remote name that leaves the current directory, silence that turns a failure into exit 0, or a second copy of the body on standard output fails the wave.
