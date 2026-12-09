# Research: Save Output

## Decision: One writer, chosen before connect

**Decision**: Resolve the destination while parsing. `-o PATH` opens that path with create and truncate after arguments are valid and before the request is sent only once the transfer is about to write the body. Open failure exits 23 and does not print a body on standard output. `-o -` is the standard-output writer wave 001 already uses. Both `-o` and `-O` is exit 2.

**Rationale**: The spec allows a partial file after a failure, which means the file exists before the body is finished. Opening before the first body byte, and not before the request is known to be legal, keeps usage errors from creating files. Curl truncates on `-o`.

**Alternatives considered**: Write the body to memory and rename into place. That would avoid partial files, which is nicer and is not what curl does. The spec says a partial file may remain.

## Decision: The remote name is one decoded segment

**Decision**: Take the URL path, drop the query, split on `/`, and percent-decode the last segment. Empty decodes to exit 23 and `zurl: remote file name has no length`. `.`, `..`, or a decoded slash exits 23 and `zurl: remote file name is not safe`. The file is created in the process's current directory. No other directory is consulted.

**Rationale**: `-O` must not write outside the current directory through a segment of `..` or an encoded slash. Curl refuses an empty remote name. Query strings are not file names.

**Alternatives considered**: Use the raw segment, still percent-encoded. The saved name would not be the file the URL names. Walk a multi-segment relative path. That is a later feature, and it fights the one-segment rule.

## Decision: Silence is a print flag

**Decision**: `-s` sets silence. `-S` sets show-error. `-sS` and `-Ss` set both, and so does any order of the long flags. The error line is printed when silence is false, or when both are true. The exit code is chosen first and is not modified. Success still prints nothing, so `-s` on success is invisible. There is no progress meter to hide.

**Rationale**: Curl's `-s` hides the error line and `-S` restores it. This program has no meter, so those flags have nothing else to do. Hiding the exit code would break Principle III.

**Alternatives considered**: Make `-s` a no-op until a meter exists. Then `-s` would not match curl for the error line, which already exists.

## Decision: Do not create parents

**Decision**: Open the path as given. A missing parent is exit 23, `zurl: write error`. A directory is the same exit. The program does not call mkdir.

**Rationale**: Curl does not create parent directories for `-o`. Creating them would surprise a typo.
