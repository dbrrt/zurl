# Contract: Save Output

Extends the fetch and request contracts. The request bytes do not change.

## Flags

```text
-o PATH
--output PATH
--output=PATH
-O
--remote-name
-s
--silent
-S
--show-error
-sS
-Ss
```

## Where the body goes

| Flags | Success |
|-------|---------|
| none | body on standard output, as in wave 001 |
| `-o page.bin` | `page.bin` is the body, standard output is empty, an existing file is replaced |
| `-o -` | body on standard output |
| `-O` and path `/a/b.txt` | `./b.txt` is the body |
| `-O` and path `/a/b.txt?x=1` | `./b.txt` |
| `-o` and `-O` | exit 2, no file, no connection |

## Remote name

| Last segment | Result |
|--------------|--------|
| `b.txt` | file `b.txt` |
| empty, or path `/` | exit 23, `zurl: remote file name has no length`, no file |
| `.` or `..` | exit 23, `zurl: remote file name is not safe`, no file |
| decoded value contains `/` | exit 23, `zurl: remote file name is not safe`, no file |

`%2e%2e` is `..` after decoding and is not safe. The query is ignored.

## Silence

A refused connection:

| Flags | Exit | Standard error |
|-------|------|----------------|
| none | 7 | `zurl: could not connect` |
| `-s` | 7 | empty |
| `-S` | 7 | `zurl: could not connect` |
| `-sS` or `-Ss` | 7 | `zurl: could not connect` |

A successful `-s` still writes the body to the destination and exits 0.

## Files that are not saved

| Condition | Exit | File |
|-----------|------|------|
| Parent directory missing | 23 | not created |
| Path is a directory | 23 | not replaced |
| Transfer fails after the file is opened | the transfer's code | partial bytes may remain, exit is not 0 |

`-i`, `-D`, and `-I` are unknown. They exit 2.
