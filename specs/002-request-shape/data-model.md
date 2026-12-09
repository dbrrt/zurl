# Data Model: Request Shape

Wave 001's Invocation gains the fields below. Help and version still short-circuit before a transfer.

## Method

`[]const u8`

| Input | Stored |
|-------|--------|
| No `-X`, no body | `GET` |
| No `-X`, any data flag | `POST` |
| `-X` / `--request` | The user's bytes, if they are a token |

## Header operation

One element of the list `options` builds.

| Form | Kind | Name | Value |
|------|------|------|-------|
| `Name: value` | replace | as written | value, one leading space removed |
| `Name:` | delete | as written | none |
| `Name;` | replace | as written | empty |

Names compare case-insensitively. The wire uses the casing of the operation that won. Delete means the name is not sent.

Default operations, before the user's, when nothing later deletes them:

| Name | Value |
|------|-------|
| Host | From the wave 001 target rules |
| User-Agent | `zurl/0.0.0` |
| Accept | `*/*` |
| Content-Type | `application/x-www-form-urlencoded`, only if a body exists |
| Content-Length | Decimal byte length, only if a body exists |

## Body

One optional buffer. Absent when no data flag was passed, including `-X POST` with no data. Present when any `-d` or `--data-binary` was passed, even if the joined buffer is empty (`-d ''`).

| Piece source | Newlines |
|--------------|----------|
| `-d` / `--data` literal | CR and LF removed |
| `--data-binary` literal | kept |
| `@path` | the flag's rule, after the read |
| `@-` | the flag's rule, after stdin EOF |

Joiner between pieces is `&`.

## What transfer receives

| Field | Source |
|-------|--------|
| method | The slice above |
| headers | The folded list, in send order |
| body | The buffer, or none |

Send order is Host, User-Agent, Accept, Content-Type, Content-Length, then every other surviving name in command order. A missing default is skipped, not left blank.
