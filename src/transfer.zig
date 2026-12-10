const std = @import("std");
const options = @import("options.zig");

pub const Exit = struct {
    code: u8,
    reason: Reason,
};

pub const Reason = union(enum) {
    none,
    static: []const u8,
    scheme: []const u8,
};

const ok: Exit = .{ .code = 0, .reason = .none };

fn fail(code: u8, reason: []const u8) Exit {
    return .{ .code = code, .reason = .{ .static = reason } };
}

const malformed = fail(3, "malformed URL");
const auth = fail(3, "authentication in the URL is not supported");
const resolve = fail(6, "could not resolve host");
const connect_fail = fail(7, "could not connect");
const tls_fail = fail(35, "TLS handshake failed");
const cert_fail = fail(60, "certificate verify failed");
const write_fail = fail(23, "write error");
const short_fail = fail(56, "transfer closed early");

pub fn certificateFailure(err: anyerror) bool {
    return switch (err) {
        error.CertificateHostMismatch,
        error.CertificateExpired,
        error.CertificateNotYetValid,
        error.TlsCertificateNotVerified,
        error.CertificateFieldHasInvalidLength,
        error.CertificatePublicKeyInvalid,
        error.CertificateFieldHasWrongDataType,
        error.CertificateIssuerMismatch,
        error.CertificateSignatureAlgorithmMismatch,
        error.CertificateSignatureAlgorithmUnsupported,
        error.CertificateSignatureInvalid,
        error.CertificateSignatureInvalidLength,
        error.CertificateSignatureNamedCurveUnsupported,
        error.CertificateSignatureUnsupportedBitCount,
        error.CertificateTimeInvalid,
        error.CertificateHasUnrecognizedObjectId,
        error.CertificateHasInvalidBitString,
        error.UnsupportedCertificateVersion,
        => true,
        else => false,
    };
}

const Plan = struct {
    bytes: []u8,
    host: []u8,
    port: u16,
    tls: bool,

    fn deinit(self: *Plan, gpa: std.mem.Allocator) void {
        gpa.free(self.bytes);
        gpa.free(self.host);
    }
};

const Prepare = union(enum) {
    ready: Plan,
    exit: Exit,
};

fn prepare(gpa: std.mem.Allocator, url: []const u8) (error{OutOfMemory} || std.Io.Writer.Error)!Prepare {
    const uri = std.Uri.parse(url) catch return .{ .exit = malformed };
    if (uri.user != null or uri.password != null) return .{ .exit = auth };

    const tls = std.ascii.eqlIgnoreCase(uri.scheme, "https");
    if (!tls and !std.ascii.eqlIgnoreCase(uri.scheme, "http")) {
        return .{ .exit = .{ .code = 1, .reason = .{ .scheme = uri.scheme } } };
    }
    if (uri.host == null) return .{ .exit = malformed };

    var host_buf: [std.Io.net.HostName.max_len]u8 = undefined;
    const host_name = uri.getHost(&host_buf) catch return .{ .exit = malformed };
    const bracketed = host_name.bytes.len >= 2 and host_name.bytes[0] == '[' and host_name.bytes[host_name.bytes.len - 1] == ']';
    const connect_host = if (bracketed) host_name.bytes[1 .. host_name.bytes.len - 1] else host_name.bytes;
    if (connect_host.len == 0) return .{ .exit = malformed };

    var header_buf: [std.Io.net.HostName.max_len + 8]u8 = undefined;
    const host_header = if (uri.port) |port|
        std.fmt.bufPrint(&header_buf, "{s}:{d}", .{ host_name.bytes, port }) catch return .{ .exit = malformed }
    else
        host_name.bytes;

    var request: std.Io.Writer.Allocating = .init(gpa);
    errdefer request.deinit();
    const path = uri.path.percent_encoded;
    if (path.len == 0) {
        try request.writer.writeByte('/');
    } else {
        try request.writer.writeAll(path);
    }
    if (uri.query) |query| {
        try request.writer.writeByte('?');
        try request.writer.writeAll(query.percent_encoded);
    }
    const target = try request.toOwnedSlice();
    defer gpa.free(target);

    var message: std.Io.Writer.Allocating = .init(gpa);
    errdefer message.deinit();
    try message.writer.print(
        "GET {s} HTTP/1.1\r\nHost: {s}\r\nUser-Agent: zurl/{s}\r\nAccept: */*\r\n\r\n",
        .{ target, host_header, options.version },
    );
    const bytes = try message.toOwnedSlice();
    errdefer gpa.free(bytes);

    return .{
        .ready = .{
            .bytes = bytes,
            .host = try gpa.dupe(u8, connect_host),
            .port = uri.port orelse if (tls) 443 else 80,
            .tls = tls,
        },
    };
}

pub fn fetch(io: std.Io, gpa: std.mem.Allocator, url: []const u8, stdout: *std.Io.Writer) Exit {
    var prepared = prepare(gpa, url) catch return fail(1, "out of memory");
    switch (prepared) {
        .exit => |exit| return exit,
        .ready => {},
    }
    var plan = &prepared.ready;
    defer plan.deinit(gpa);

    const stream = open(io, plan.host, plan.port) catch |err| return mapConnect(err);
    defer stream.close(io);

    if (plan.tls) {
        return fetchTls(io, gpa, plan, stream, stdout);
    }
    return exchange(io, plan.bytes, stream, stdout);
}

fn open(io: std.Io, host: []const u8, port: u16) !std.Io.net.Stream {
    if (std.Io.net.IpAddress.parseIp4(host, port)) |address| {
        return address.connect(io, .{ .mode = .stream });
    } else |_| {}
    if (std.Io.net.IpAddress.parseIp6(host, port)) |address| {
        return address.connect(io, .{ .mode = .stream });
    } else |_| {}

    const name = std.Io.net.HostName.init(host) catch return error.UnknownHostName;
    return name.connect(io, port, .{ .mode = .stream });
}

fn mapConnect(err: anyerror) Exit {
    return switch (err) {
        error.UnknownHostName,
        error.NameServerFailure,
        error.NoAddressReturned,
        error.ResolvConfParseFailed,
        error.InvalidDnsARecord,
        error.InvalidDnsAAAARecord,
        error.InvalidDnsCnameRecord,
        error.DetectingNetworkConfigurationFailed,
        => resolve,
        else => connect_fail,
    };
}

fn fetchTls(io: std.Io, gpa: std.mem.Allocator, plan: *const Plan, stream: std.Io.net.Stream, stdout: *std.Io.Writer) Exit {
    const record = std.crypto.tls.Client.min_buffer_len;
    const socket_read = gpa.alloc(u8, record) catch return fail(1, "out of memory");
    defer gpa.free(socket_read);
    const socket_write = gpa.alloc(u8, record) catch return fail(1, "out of memory");
    defer gpa.free(socket_write);
    const plain_read = gpa.alloc(u8, 16 * 1024) catch return fail(1, "out of memory");
    defer gpa.free(plain_read);
    const plain_write = gpa.alloc(u8, 8 * 1024) catch return fail(1, "out of memory");
    defer gpa.free(plain_write);

    var stream_reader = stream.reader(io, socket_read);
    var stream_writer = stream.writer(io, socket_write);

    var bundle: std.crypto.Certificate.Bundle = .empty;
    defer bundle.deinit(gpa);
    const now = std.Io.Clock.real.now(io);
    bundle.rescan(gpa, io, now) catch return cert_fail;
    var lock: std.Io.RwLock = .init;

    var entropy: [std.crypto.tls.Client.Options.entropy_len]u8 = undefined;
    io.random(&entropy);

    var tls_client = std.crypto.tls.Client.init(&stream_reader.interface, &stream_writer.interface, .{
        .host = .{ .explicit = plan.host },
        .ca = .{ .bundle = .{
            .gpa = gpa,
            .io = io,
            .lock = &lock,
            .bundle = &bundle,
        } },
        .read_buffer = plain_read,
        .write_buffer = plain_write,
        .entropy = &entropy,
        .realtime_now = now,
        .allow_truncation_attacks = true,
    }) catch |err| {
        if (certificateFailure(err)) return cert_fail;
        return tls_fail;
    };

    tls_client.writer.writeAll(plan.bytes) catch return tls_fail;
    tls_client.writer.flush() catch return tls_fail;
    stream_writer.interface.flush() catch return tls_fail;

    return readResponse(&tls_client.reader, stdout);
}

fn exchange(io: std.Io, request: []const u8, stream: std.Io.net.Stream, stdout: *std.Io.Writer) Exit {
    var read_buf: [16 * 1024]u8 = undefined;
    var write_buf: [8 * 1024]u8 = undefined;
    var stream_reader = stream.reader(io, &read_buf);
    var stream_writer = stream.writer(io, &write_buf);
    stream_writer.interface.writeAll(request) catch return connect_fail;
    stream_writer.interface.flush() catch return connect_fail;
    return readResponse(&stream_reader.interface, stdout);
}

const Head = struct {
    status: u16,
    chunked: bool,
    content_length: ?u64,
};

fn parseHead(bytes: []const u8) error{NotHttp}!Head {
    const line_end = std.mem.indexOf(u8, bytes, "\r\n") orelse return error.NotHttp;
    const line = bytes[0..line_end];
    if (line.len < 12 or !std.mem.startsWith(u8, line, "HTTP/1.") or line[8] != ' ') return error.NotHttp;
    if (line.len > 12 and line[12] != ' ') return error.NotHttp;
    const status = std.fmt.parseInt(u16, line[9..12], 10) catch return error.NotHttp;

    var head: Head = .{ .status = status, .chunked = false, .content_length = null };
    var rest = bytes[line_end + 2 ..];
    while (rest.len > 0) {
        if (std.mem.startsWith(u8, rest, "\r\n")) break;
        const next = std.mem.indexOf(u8, rest, "\r\n") orelse return error.NotHttp;
        const header = rest[0..next];
        rest = rest[next + 2 ..];
        if (header.len == 0) break;
        const colon = std.mem.indexOfScalar(u8, header, ':') orelse return error.NotHttp;
        const name = header[0..colon];
        const value = std.mem.trim(u8, header[colon + 1 ..], " \t");
        if (std.ascii.eqlIgnoreCase(name, "transfer-encoding")) {
            var last: []const u8 = "";
            var it = std.mem.splitScalar(u8, value, ',');
            while (it.next()) |part| last = std.mem.trim(u8, part, " \t");
            if (std.ascii.eqlIgnoreCase(last, "chunked")) {
                head.chunked = true;
            } else if (last.len != 0) {
                return error.NotHttp;
            }
        } else if (std.ascii.eqlIgnoreCase(name, "content-length")) {
            const length = std.fmt.parseInt(u64, value, 10) catch return error.NotHttp;
            if (head.content_length) |previous| if (previous != length) return error.NotHttp;
            head.content_length = length;
        }
    }
    return head;
}

fn readResponse(plain: *std.Io.Reader, stdout: *std.Io.Writer) Exit {
    var http_reader: std.http.Reader = .{
        .in = plain,
        .interface = undefined,
        .state = .ready,
        .max_head_len = plain.buffer.len,
    };
    var transfer_buf: [4096]u8 = undefined;
    var informational: u8 = 0;

    while (true) {
        if (informational == 8) return short_fail;
        const head_bytes = http_reader.receiveHead() catch return short_fail;
        const head = parseHead(head_bytes) catch return short_fail;
        if (head.status >= 100 and head.status < 200) {
            informational += 1;
            continue;
        }
        if (head.status == 204 or head.status == 304) return flushOut(stdout);

        if (head.chunked) {
            const body = http_reader.bodyReader(&transfer_buf, .chunked, null);
            const streamed = streamUntilEnd(body, stdout);
            if (http_reader.body_err != null) return if (streamed == .write) write_fail else short_fail;
            if (streamed == .write) return write_fail;
            if (streamed == .read) return short_fail;
            return flushOut(stdout);
        }

        if (head.content_length) |length| {
            const body = http_reader.bodyReader(&transfer_buf, .none, length);
            var left = length;
            while (left > 0) {
                const got = body.stream(stdout, .limited64(left)) catch |err| switch (err) {
                    error.WriteFailed => return write_fail,
                    error.EndOfStream, error.ReadFailed => return short_fail,
                };
                if (got == 0) return short_fail;
                left -= got;
            }
            return flushOut(stdout);
        }

        const body = http_reader.bodyReader(&transfer_buf, .none, null);
        const streamed = streamUntilEnd(body, stdout);
        if (streamed == .write) return write_fail;
        if (streamed == .read) return short_fail;
        return flushOut(stdout);
    }
}

const Streamed = enum { done, read, write };

fn streamUntilEnd(body: *std.Io.Reader, stdout: *std.Io.Writer) Streamed {
    while (true) {
        _ = body.stream(stdout, .unlimited) catch |err| switch (err) {
            error.EndOfStream => return .done,
            error.WriteFailed => return .write,
            error.ReadFailed => return .read,
        };
    }
}

fn flushOut(stdout: *std.Io.Writer) Exit {
    stdout.flush() catch return write_fail;
    return ok;
}

fn expectRequest(url: []const u8, expected: []const u8, port: u16, tls: bool) !void {
    const gpa = std.testing.allocator;
    var prepared = try prepare(gpa, url);
    switch (prepared) {
        .exit => |exit| {
            std.debug.print("prepare exit {d} {any}\n", .{ exit.code, exit.reason });
            return error.TestUnexpectedResult;
        },
        .ready => {},
    }
    var plan = &prepared.ready;
    defer plan.deinit(gpa);
    try std.testing.expectEqualStrings(expected, plan.bytes);
    try std.testing.expectEqual(port, plan.port);
    try std.testing.expectEqual(tls, plan.tls);
}

test "request bytes match the fetch contract" {
    try expectRequest(
        "http://example.com/a/b?x=1#frag",
        "GET /a/b?x=1 HTTP/1.1\r\nHost: example.com\r\nUser-Agent: zurl/0.0.1\r\nAccept: */*\r\n\r\n",
        80,
        false,
    );
    try expectRequest(
        "http://example.com",
        "GET / HTTP/1.1\r\nHost: example.com\r\nUser-Agent: zurl/0.0.1\r\nAccept: */*\r\n\r\n",
        80,
        false,
    );
    try expectRequest(
        "http://example.com:8080/a",
        "GET /a HTTP/1.1\r\nHost: example.com:8080\r\nUser-Agent: zurl/0.0.1\r\nAccept: */*\r\n\r\n",
        8080,
        false,
    );
    try expectRequest(
        "https://example.com/a",
        "GET /a HTTP/1.1\r\nHost: example.com\r\nUser-Agent: zurl/0.0.1\r\nAccept: */*\r\n\r\n",
        443,
        true,
    );
    try expectRequest(
        "HTTP://example.com/",
        "GET / HTTP/1.1\r\nHost: example.com\r\nUser-Agent: zurl/0.0.1\r\nAccept: */*\r\n\r\n",
        80,
        false,
    );
    try expectRequest(
        "http://[::1]:8080/a",
        "GET /a HTTP/1.1\r\nHost: [::1]:8080\r\nUser-Agent: zurl/0.0.1\r\nAccept: */*\r\n\r\n",
        8080,
        false,
    );
}

test "url errors happen before a socket" {
    const gpa = std.testing.allocator;
    const auth_plan = try prepare(gpa, "http://user:secret@example.com/");
    try std.testing.expectEqual(@as(u8, 3), auth_plan.exit.code);
    try std.testing.expectEqualStrings("authentication in the URL is not supported", auth_plan.exit.reason.static);

    const scheme_plan = try prepare(gpa, "ftp://example.com/file");
    try std.testing.expectEqual(@as(u8, 1), scheme_plan.exit.code);
    try std.testing.expectEqualStrings("ftp", scheme_plan.exit.reason.scheme);

    const bad_plan = try prepare(gpa, "not a url");
    try std.testing.expectEqual(@as(u8, 3), bad_plan.exit.code);
}

test "certificate errors are exit 60 and other tls errors are not" {
    try std.testing.expect(certificateFailure(error.CertificateExpired));
    try std.testing.expect(certificateFailure(error.CertificateHostMismatch));
    try std.testing.expect(certificateFailure(error.CertificateNotYetValid));
    try std.testing.expect(certificateFailure(error.TlsCertificateNotVerified));
    try std.testing.expect(!certificateFailure(error.TlsAlert));
    try std.testing.expect(!certificateFailure(error.TlsConnectionTruncated));
}

const Fixture = struct {
    io: std.Io,
    server: std.Io.net.Server,
    port: u16,

    fn start(io: std.Io) !Fixture {
        const address: std.Io.net.IpAddress = .{ .ip4 = .loopback(0) };
        const server = try address.listen(io, .{});
        return .{
            .io = io,
            .server = server,
            .port = server.socket.address.getPort(),
        };
    }

    fn deinit(self: *Fixture) void {
        self.server.deinit(self.io);
    }
};

fn acceptAndReply(
    io: std.Io,
    server: *std.Io.net.Server,
    response: []const u8,
    request: []u8,
    request_len: *usize,
    hold_ns: i96,
) !void {
    const stream = try server.accept(io);
    defer stream.close(io);
    var read_buf: [8192]u8 = undefined;
    var reader = stream.reader(io, &read_buf);
    var parser: std.http.HeadParser = .{};
    var head_len: usize = 0;
    while (parser.state != .finished) {
        const buffered = reader.interface.buffered();
        const consumed = parser.feed(buffered[head_len..]);
        head_len += consumed;
        if (parser.state == .finished) break;
        try reader.interface.fillMore();
    }
    if (head_len > request.len) return error.RequestTooLong;
    @memcpy(request[0..head_len], reader.interface.buffered()[0..head_len]);
    request_len.* = head_len;

    var write_buf: [1024]u8 = undefined;
    var writer = stream.writer(io, &write_buf);
    try writer.interface.writeAll(response);
    try writer.interface.flush();
    if (hold_ns > 0) {
        const pause: std.Io.Clock.Duration = .{
            .raw = .{ .nanoseconds = hold_ns },
            .clock = .awake,
        };
        try pause.sleep(io);
    }
}

fn fetchUrl(io: std.Io, gpa: std.mem.Allocator, url: []const u8, body: []u8) struct { Exit, []u8 } {
    var stdout: std.Io.Writer = .fixed(body);
    const exit = fetch(io, gpa, url, &stdout);
    return .{ exit, stdout.buffered() };
}

test "listener checks" {
    const io = std.testing.io;
    const gpa = std.testing.allocator;
    var fixture = try Fixture.start(io);
    defer fixture.deinit();

    var request: [1024]u8 = undefined;
    var request_len: usize = 0;
    const response = "HTTP/1.1 200 OK\r\nContent-Length: 2\r\n\r\nhi";
    var serve = try io.concurrent(acceptAndReply, .{ io, &fixture.server, response, &request, &request_len, @as(i96, 0) });

    const url = try std.fmt.allocPrint(gpa, "http://127.0.0.1:{d}/a/b?x=1#frag", .{fixture.port});
    defer gpa.free(url);
    var body: [32]u8 = undefined;
    const exit, const got = fetchUrl(io, gpa, url, &body);
    const served = serve.await(io);
    try served;

    const expected = try std.fmt.allocPrint(gpa, "GET /a/b?x=1 HTTP/1.1\r\nHost: 127.0.0.1:{d}\r\nUser-Agent: zurl/0.0.1\r\nAccept: */*\r\n\r\n", .{fixture.port});
    defer gpa.free(expected);
    try std.testing.expectEqualStrings(expected, request[0..request_len]);
    try std.testing.expectEqual(@as(u8, 0), exit.code);
    try std.testing.expectEqualStrings("hi", got);
}

fn oneShot(io: std.Io, response: []const u8, path: []const u8, body: []u8) !struct { Exit, usize } {
    const gpa = std.testing.allocator;
    var fixture = try Fixture.start(io);
    defer fixture.deinit();
    var request: [512]u8 = undefined;
    var request_len: usize = 0;
    var serve = try io.concurrent(acceptAndReply, .{ io, &fixture.server, response, &request, &request_len, @as(i96, 0) });
    const url = try std.fmt.allocPrint(gpa, "http://127.0.0.1:{d}{s}", .{ fixture.port, path });
    defer gpa.free(url);
    const exit, const got = fetchUrl(io, gpa, url, body);
    try serve.await(io);
    return .{ exit, got.len };
}

test "status 404 still writes the body" {
    var body: [64]u8 = undefined;
    const exit, const len = try oneShot(std.testing.io, "HTTP/1.1 404 Not Found\r\nContent-Length: 2\r\n\r\nno", "/missing", &body);
    try std.testing.expectEqual(@as(u8, 0), exit.code);
    try std.testing.expectEqualStrings("no", body[0..len]);
}

test "a redirect is not followed" {
    var body: [64]u8 = undefined;
    const exit, const len = try oneShot(
        std.testing.io,
        "HTTP/1.1 302 Found\r\nLocation: http://127.0.0.1:1/elsewhere\r\nContent-Length: 2\r\n\r\ngo",
        "/",
        &body,
    );
    try std.testing.expectEqual(@as(u8, 0), exit.code);
    try std.testing.expectEqualStrings("go", body[0..len]);
}

test "chunked body is the decoded bytes" {
    var body: [64]u8 = undefined;
    const exit, const len = try oneShot(
        std.testing.io,
        "HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n4\r\nwiki\r\n0\r\n\r\n",
        "/",
        &body,
    );
    try std.testing.expectEqual(@as(u8, 0), exit.code);
    try std.testing.expectEqualStrings("wiki", body[0..len]);
}

test "204 does not wait for the peer to close" {
    const io = std.testing.io;
    const gpa = std.testing.allocator;
    var fixture = try Fixture.start(io);
    defer fixture.deinit();
    var request: [256]u8 = undefined;
    var request_len: usize = 0;
    const response = "HTTP/1.1 204 No Content\r\nContent-Length: 0\r\n\r\n";
    const hold: i96 = 1500 * std.time.ns_per_ms;
    var serve = try io.concurrent(acceptAndReply, .{ io, &fixture.server, response, &request, &request_len, hold });
    const url = try std.fmt.allocPrint(gpa, "http://127.0.0.1:{d}/", .{fixture.port});
    defer gpa.free(url);
    var body: [8]u8 = undefined;
    const started = std.Io.Clock.Timestamp.now(io, .awake);
    const exit, const got = fetchUrl(io, gpa, url, &body);
    const elapsed = started.untilNow(io);
    try std.testing.expect(elapsed.raw.nanoseconds < 800 * std.time.ns_per_ms);
    try std.testing.expectEqual(@as(u8, 0), exit.code);
    try std.testing.expectEqual(@as(usize, 0), got.len);
    try serve.await(io);
}

test "a short body is exit 56" {
    var body: [64]u8 = undefined;
    const exit, const len = try oneShot(std.testing.io, "HTTP/1.1 200 OK\r\nContent-Length: 5\r\n\r\nhi", "/", &body);
    try std.testing.expectEqual(@as(u8, 56), exit.code);
    try std.testing.expectEqualStrings("transfer closed early", exit.reason.static);
    try std.testing.expectEqualStrings("hi", body[0..len]);
}

fn acceptAndClose(io: std.Io, server: *std.Io.net.Server) !void {
    const stream = try server.accept(io);
    stream.close(io);
}

test "https to a plain listener is exit 35" {
    const io = std.testing.io;
    const gpa = std.testing.allocator;
    var fixture = try Fixture.start(io);
    defer fixture.deinit();
    var serve = try io.concurrent(acceptAndClose, .{ io, &fixture.server });
    const url = try std.fmt.allocPrint(gpa, "https://127.0.0.1:{d}/", .{fixture.port});
    defer gpa.free(url);
    var body: [8]u8 = undefined;
    const exit, const got = fetchUrl(io, gpa, url, &body);
    serve.cancel(io) catch {};
    try std.testing.expectEqual(@as(u8, 35), exit.code);
    try std.testing.expectEqualStrings("TLS handshake failed", exit.reason.static);
    try std.testing.expectEqual(@as(usize, 0), got.len);
}

test "a closed port is exit 7" {
    var body: [8]u8 = undefined;
    const exit, const got = fetchUrl(std.testing.io, std.testing.allocator, "http://127.0.0.1:1/", &body);
    try std.testing.expectEqual(@as(u8, 7), exit.code);
    try std.testing.expectEqualStrings("could not connect", exit.reason.static);
    try std.testing.expectEqual(@as(usize, 0), got.len);
}

test "a write failure is exit 23" {
    const io = std.testing.io;
    const gpa = std.testing.allocator;
    var fixture = try Fixture.start(io);
    defer fixture.deinit();
    var request: [256]u8 = undefined;
    var request_len: usize = 0;
    var serve = try io.concurrent(acceptAndReply, .{
        io,
        &fixture.server,
        "HTTP/1.1 200 OK\r\nContent-Length: 2\r\n\r\nhi",
        &request,
        &request_len,
        @as(i96, 0),
    });
    const url = try std.fmt.allocPrint(gpa, "http://127.0.0.1:{d}/", .{fixture.port});
    defer gpa.free(url);
    var stdout: std.Io.Writer = .failing;
    const exit = fetch(io, gpa, url, &stdout);
    try serve.await(io);
    try std.testing.expectEqual(@as(u8, 23), exit.code);
    try std.testing.expectEqualStrings("write error", exit.reason.static);
}
