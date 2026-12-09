# Data Model: Save Output

## Destination

One value on the Invocation.

| Variant | Chosen by | Opens |
|---------|-----------|-------|
| stdout | no `-o` and no `-O`, or `-o -` | the existing standard output |
| file | `-o PATH` with PATH other than `-` | that path, create or truncate |
| remote | `-O` | the decoded last segment, in the current directory |

`-o` and `-O` both set is not a Destination. It is exit 2.

The remote-name checks run at parse time, before connect. Open runs when the transfer is ready to write the body. Open failure is exit 23 and no Destination.

## Silence

Two booleans, both default false.

| `-s` | `-S` | Error line on failure |
|------|------|------------------------|
| false | false | printed |
| true | false | hidden |
| false | true | printed |
| true | true | printed |

Exit codes from waves 001 and 002 are not inputs to this table.

## Unchanged

Method, headers, body, and the response-body rules stay as waves 001 and 002 defined them. The stream's sink changes. The bytes do not.
