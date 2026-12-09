# Research: Redirects and Fail

## Decision: The loop is ours

**Decision**: `transfer.zig` repeats a single hop. `redirect_behavior` is never set because `Client.request` is still not called. A hop that is not followed returns. A hop that is followed discards its body without writing the destination.

**Rationale**: `std.http.Client` follows only when its own request object is used. On 301 and 302 it changes the method to GET only if the current method is POST. Curl changes 301, 302, and 303 to GET for any method, and it keeps the method on 307 and 308. The client also cannot represent the method slice from wave 002.

**Alternatives considered**: Drive `Client.request` for the nine enum methods and use the custom loop otherwise. Two redirect implementations will drift. Rejected.

## Decision: Which statuses follow

**Decision**: With `-L`, follow only 301, 302, 303, 307, and 308, and only when a `Location` header is present. 300, 304, and 305 do not follow. 1xx is still consumed as in wave 001 and is not a hop. Without `-L`, nothing follows, including when `--max-redirs` was set.

**Rationale**: The spec names those five codes. 305 would mean a proxy, which is unscheduled. 304 is not a redirect. 300 is a list, not a single next URL, in the common case, and this wave does not parse a list.

**Alternatives considered**: Follow any 3xx that has `Location`. That would follow 300 and 305 and start proxy behavior early.

## Decision: Rewrite, then strip

**Decision**: On 301, 302, and 303, the next method is `GET`, the body is dropped, and `Content-Type` and `Content-Length` are removed. On 307 and 308, the method and the body are sent again. If the next host name differs, case-insensitive and ignoring port, remove `Authorization` and `Cookie`. Other headers stay. Do not add `Referer`.

**Rationale**: This is curl without `--location-trusted`. Port is not part of the host-name comparison the spec chose. Adding `Referer` would invent a header the user did not set.

**Alternatives considered**: Strip on any origin change, including the port. The spec says the port does not matter. Keep Authorization across hosts. That is `--location-trusted`, which this wave rejects as an unknown flag.

## Decision: Resolve Location against the current URL

**Decision**: An absolute `http` or `https` URL is the next target. A protocol-relative URL (`//host/path`) keeps the current scheme. A relative URL is resolved against the current URL. Any other scheme exits 1 and writes no body. Resolution uses `std.Uri`.

**Rationale**: Curl resolves relative locations. A `file:` or `ftp:` hop must not be fetched by a different stack, and it must not be ignored.

**Alternatives considered**: Accept only absolute URLs. Relative `Location` is normal and the spec requires it.

## Decision: Fail before the file exists

**Decision**: The cap is 50 unless `--max-redirs` sets a non-negative integer. The first request does not count as a follow. When the next follow would exceed the cap, exit 47 and do not open the destination. When the final status is 400 or higher and `-f` is set, exit 22 and do not open the destination. Intermediate hops never open it.

**Rationale**: Wave 003 allows a partial file only after a transfer that was supposed to be saved has started writing. A discarded redirect or a refused HTTP error was never supposed to be saved. Opening the file early would leave an empty file on exit 22, which the spec forbids.

**Alternatives considered**: Open the file on the first hop and truncate it away on failure. That creates and deletes a file the user was told would not exist.

## Decision: One connection per hop

**Decision**: Each hop opens its own connection and closes it. No pool.

**Rationale**: A CLI does not reuse a connection after it exits, and a redirect often changes host. Pooling would add state the contract does not ask for.

**Alternatives considered**: Keep the connection when the next hop is the same origin. Correct, and not needed for the tests. A later wave can add it if it specifies connection reuse.
