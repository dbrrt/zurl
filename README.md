<h1 align="center">zURL</h1>

<p align="center">
<b>Fastest library for transferring data with URLs.</b>
</p>

<p align="center">
  <a href="https://ziglang.org/download/"><img alt="Zig 0.16.0" src="https://img.shields.io/badge/zig-0.16.0-f7a41d.svg" /></a>
  <a href="https://github.com/dbrrt/zurl/actions/workflows/ci.yml"><img alt="tests" src="https://img.shields.io/github/actions/workflow/status/dbrrt/zurl/ci.yml?branch=main&label=tests" /></a>
  <a href="https://github.com/dbrrt/zurl/actions/workflows/coverage.yml"><img alt="coverage" src="https://img.shields.io/endpoint?url=https://raw.githubusercontent.com/dbrrt/zurl/main/.github/coverage.json" /></a>
  <a href="https://github.com/dbrrt/zurl/releases"><img alt="release" src="https://img.shields.io/github/v/release/dbrrt/zurl?label=release" /></a>
</p>

<p align="center">
  <a href="https://dbrrt.github.io/zurl/">Docs</a> ·
  <a href="https://dbrrt.github.io/zurl/download/">Download</a> ·
  <a href="#install">Install</a> ·
  <a href="#features">Features</a> ·
  <a href="#build-from-source">Build from source</a> ·
  <a href="#benchmarks">Benchmarks</a>
</p>

```bash
zurl http://127.0.0.1:8080/a/b?x=1
```

## Install

Download the macOS, Linux, or Windows archive from the [download page](https://dbrrt.github.io/zurl/download/). Linux binaries are statically linked.

Zig 0.16.0 is required to build from source. The same steps are in the [install guide](https://dbrrt.github.io/zurl/guide/#install).

```bash
git clone https://github.com/dbrrt/zurl.git
cd zurl
zig build -Doptimize=ReleaseSafe
```

The binary is `zig-out/bin/zurl`.

## Features

- One http or https URL. zURL writes the response body.
- A finished transfer exits 0. A redirect is not followed.
- A chunked body is written as the decoded bytes.
- `--grpc` and a `/Service/Method` URL write the reply message.
- A rejected certificate writes nothing.

## Docs

[https://dbrrt.github.io/zurl/](https://dbrrt.github.io/zurl/)

## Build from source

A checkout uses the install commands, then these tasks.

| Task | Description |
| --- | --- |
| `zig build test` | Run the tests |
| `zig build coverage` | The same tests under kcov. Needs `kcov` on `PATH` |
| `zig build run` | Run zurl |

## Benchmarks

Timed as one request then exit, a cell is the p50 against curl 8.7.1, not a ranking.

| Workload | zURL 0.0.0 | curl 8.7.1 |
| --- | --- | --- |
| `--version` | 1.93 ms | 5.49 ms |
| GET, 13 bytes | 2.19 ms | 5.96 ms |
| GET, 8 MiB | 4.18 ms | 7.87 ms |
| HTTPS, exit 60 | 4.04 ms | 10.01 ms |
