const std = @import("std");
const bolt = @import("bolt");
const transfer = @import("transfer.zig");

const max_payload: usize = 1 << 20;
const max_frame: usize = 16_384;

const ok: transfer.Exit = .{ .code = 0, .reason = .none };
const malformed = fail(3, "malformed URL");
const auth = fail(3, "authentication in the URL is not supported");
const bad_path = fail(3, "grpc path must be /Service/Method");
const cleartext = fail(1, "grpc requires cleartext http");
const resolve = fail(6, "could not resolve host");
const connect_fail = fail(7, "could not connect");
const write_fail = fail(23, "write error");
const short_fail = fail(56, "transfer closed early");
const no_status = fail(56, "grpc response had no status");
const too_long = fail(56, "grpc message is too long");
const oom = fail(1, "out of memory");

fn fail(code: u8, reason: []const u8) transfer.Exit {
    return .{ .code = code, .reason = .{ .static = reason } };
}

pub const LoadError = error{ OutOfMemory, PayloadRead };

/// Null sends an empty message. `-` reads standard input. `@file` strips one leading `@`.
pub fn loadPayload(io: std.Io, gpa: std.mem.Allocator, spec: ?[]const u8) LoadError![]u8 {
    const text = spec orelse return gpa.alloc(u8, 0);
    if (std.mem.eql(u8, text, "-")) {
        var scratch: [4096]u8 = undefined;
        var file_reader = std.Io.File.stdin().readerStreaming(io, &scratch);
        return readAll(gpa, &file_reader.interface);
    }
    const path = if (text.len > 0 and text[0] == '@') text[1..] else text;
    var file = std.Io.Dir.cwd().openFile(io, path, .{}) catch return error.PayloadRead;
    defer file.close(io);
    var scratch: [4096]u8 = undefined;
    var file_reader = file.readerStreaming(io, &scratch);
    return readAll(gpa, &file_reader.interface);
}

fn readAll(gpa: std.mem.Allocator, reader: *std.Io.Reader) LoadError![]u8 {
    var out: std.Io.Writer.Allocating = .init(gpa);
    errdefer out.deinit();
    _ = reader.streamRemaining(&out.writer) catch return error.PayloadRead;
    if (out.writer.end > max_payload) return error.PayloadRead;
    return out.toOwnedSlice();
}

/// `status_buf` holds the exit text when the code is 22. It must stay alive until that text is copied.
pub fn call(
    io: std.Io,
    gpa: std.mem.Allocator,
    url: []const u8,
    payload: []const u8,
    stdout: *std.Io.Writer,
    status_buf: *[160]u8,
) transfer.Exit {
    if (payload.len > max_payload) return too_long;
    var host_buf: [std.Io.net.HostName.max_len]u8 = undefined;
    var authority_buf: [std.Io.net.HostName.max_len + 8]u8 = undefined;
    const target = parseUrl(url, &host_buf, &authority_buf) orelse return malformed;
    switch (target) {
        .exit => |exit| return exit,
        .ready => {},
    }
    const ready = target.ready;

    const stream = open(io, ready.host, ready.port) catch |err| {
        return if (err == error.InvalidHostName) malformed else mapConnect(err);
    };
    defer stream.close(io);

    const sock_read = gpa.alloc(u8, 32 * 1024) catch return oom;
    defer gpa.free(sock_read);
    const sock_write = gpa.alloc(u8, 16 * 1024) catch return oom;
    defer gpa.free(sock_write);
    var sock_reader = stream.reader(io, sock_read);
    var sock_writer = stream.writer(io, sock_write);

    if (send(&sock_writer.interface, gpa, ready.path, ready.authority, payload)) |exit| return exit;
    return readResponse(&sock_reader.interface, &sock_writer.interface, gpa, stdout, status_buf);
}

const Ready = struct {
    host: []const u8,
    authority: []const u8,
    path: []const u8,
    port: u16,
};

const Target = union(enum) {
    ready: Ready,
    exit: transfer.Exit,
};

fn parseUrl(url: []const u8, host_buf: *[std.Io.net.HostName.max_len]u8, authority_buf: *[std.Io.net.HostName.max_len + 8]u8) ?Target {
    const uri = std.Uri.parse(url) catch return null;
    if (uri.user != null or uri.password != null) return .{ .exit = auth };
    if (!std.ascii.eqlIgnoreCase(uri.scheme, "http")) return .{ .exit = cleartext };
    if (uri.host == null or uri.query != null) return .{ .exit = if (uri.query != null) bad_path else malformed };

    const host_name = uri.getHost(host_buf) catch return .{ .exit = malformed };
    const bracketed = host_name.bytes.len >= 2 and host_name.bytes[0] == '[' and host_name.bytes[host_name.bytes.len - 1] == ']';
    const host = if (bracketed) host_name.bytes[1 .. host_name.bytes.len - 1] else host_name.bytes;
    if (host.len == 0) return .{ .exit = malformed };

    const authority = if (uri.port) |port|
        std.fmt.bufPrint(authority_buf, "{s}:{d}", .{ host_name.bytes, port }) catch return .{ .exit = malformed }
    else
        host_name.bytes;

    const path = uri.path.percent_encoded;
    if (!isCallPath(path)) return .{ .exit = bad_path };
    return .{
        .ready = .{
            .host = host,
            .authority = authority,
            .path = path,
            .port = uri.port orelse 80,
        },
    };
}

fn isCallPath(target: []const u8) bool {
    if (std.mem.indexOfScalar(u8, target, '?') != null) return false;
    if (target.len < 4 or target[0] != '/') return false;
    const slash = std.mem.indexOfScalarPos(u8, target, 1, '/') orelse return false;
    if (slash == 1 or slash + 1 >= target.len) return false;
    if (std.mem.indexOfScalarPos(u8, target, slash + 1, '/') != null) return false;
    return true;
}

fn open(io: std.Io, host: []const u8, port: u16) !std.Io.net.Stream {
    if (std.Io.net.IpAddress.parseIp4(host, port)) |address| {
        return address.connect(io, .{ .mode = .stream });
    } else |_| {}
    if (std.Io.net.IpAddress.parseIp6(host, port)) |address| {
        return address.connect(io, .{ .mode = .stream });
    } else |_| {}

    const name = std.Io.net.HostName.init(host) catch return error.InvalidHostName;
    return name.connect(io, port, .{ .mode = .stream });
}

fn mapConnect(err: anyerror) transfer.Exit {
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

fn writePrefix(dst: []u8, len: usize) void {
    dst[0] = 0;
    std.mem.writeInt(u32, dst[1..5], @intCast(len), .big);
}

fn send(
    writer: *std.Io.Writer,
    gpa: std.mem.Allocator,
    path: []const u8,
    authority: []const u8,
    payload: []const u8,
) ?transfer.Exit {
    var extra: [64]u8 = undefined;
    var en: usize = 0;
    en += bolt.hpack.writeLiteral(extra[en..], bolt.hpack.staticNameIndex("content-type"), "", "application/grpc");
    en += bolt.hpack.writeLiteral(extra[en..], null, "te", "trailers");

    const block = gpa.alloc(u8, path.len + authority.len + 128) catch return oom;
    defer gpa.free(block);
    const bn = bolt.h2.encodeRequest(block, "POST", path, authority, extra[0..en]);

    const opening = gpa.alloc(u8, bolt.h2.preface.len + 9 + 13 + 9 + bn) catch return oom;
    defer gpa.free(opening);
    @memcpy(opening[0..bolt.h2.preface.len], bolt.h2.preface);
    var pos: usize = bolt.h2.preface.len;
    bolt.h2.appendFrame(opening, &pos, .settings, 0, 0, &.{});
    var grant = [_]u8{ 0x00, 0x10, 0x00, 0x00 };
    bolt.h2.appendFrame(opening, &pos, .window_update, 0, 0, &grant);
    bolt.h2.appendFrame(opening, &pos, .headers, 0x4, 1, block[0..bn]);
    writer.writeAll(opening[0..pos]) catch return write_fail;

    const chunk = gpa.alloc(u8, max_frame) catch return oom;
    defer gpa.free(chunk);
    const frame = gpa.alloc(u8, 9 + max_frame) catch return oom;
    defer gpa.free(frame);

    var sent_prefix = false;
    var offset: usize = 0;
    while (!sent_prefix or offset < payload.len) {
        var n: usize = 0;
        if (!sent_prefix) {
            writePrefix(chunk[0..5], payload.len);
            n = 5;
            sent_prefix = true;
        }
        const take = @min(payload.len - offset, max_frame - n);
        @memcpy(chunk[n..][0..take], payload[offset..][0..take]);
        offset += take;
        n += take;
        var frame_len: usize = 0;
        const flags: u8 = if (offset == payload.len) 0x1 else 0;
        bolt.h2.appendFrame(frame, &frame_len, .data, flags, 1, chunk[0..n]);
        writer.writeAll(frame[0..frame_len]) catch return write_fail;
    }
    writer.flush() catch return write_fail;
    return null;
}

fn decodeMessage(body: []const u8) ?[]const u8 {
    if (body.len < 5 or body[0] != 0) return null;
    const declared: usize = std.mem.readInt(u32, body[1..5], .big);
    if (declared > max_payload or body.len - 5 != declared) return null;
    return body[5..][0..declared];
}

const Step = union(enum) { cont, done, fail: transfer.Exit };

const Resp = struct {
    body: std.Io.Writer.Allocating,
    table: bolt.hpack.DynamicTable = .{},
    header_buf: [8192]u8 = undefined,
    header_len: usize = 0,
    assembling: bool = false,
    end_after_headers: bool = false,
    saw_status: bool = false,
    status_raw: [16]u8 = undefined,
    status_len: usize = 0,
    message_raw: [128]u8 = undefined,
    message_len: usize = 0,

    fn fail(self: *Resp, exit: transfer.Exit) Step {
        _ = self;
        return .{ .fail = exit };
    }
};

fn readResponse(
    reader: *std.Io.Reader,
    writer: *std.Io.Writer,
    gpa: std.mem.Allocator,
    stdout: *std.Io.Writer,
    status_buf: *[160]u8,
) transfer.Exit {
    const raw = gpa.alloc(u8, 64 * 1024) catch return oom;
    defer gpa.free(raw);
    var filled: usize = 0;
    var cursor: usize = 0;
    var resp = Resp{ .body = .init(gpa) };
    defer resp.body.deinit();

    while (true) {
        var i = cursor;
        if (bolt.h2.nextFrame(raw[0..filled], &i)) |fr| {
            cursor = i;
            switch (onFrame(writer, &resp, fr)) {
                .cont => continue,
                .done => return finish(&resp, stdout, status_buf),
                .fail => |exit| return exit,
            }
        }
        if (cursor > 0) {
            const remain = filled - cursor;
            std.mem.copyForwards(u8, raw[0..remain], raw[cursor..filled]);
            filled = remain;
            cursor = 0;
        }
        if (filled == raw.len) return short_fail;
        reader.fillMore() catch return short_fail;
        const chunk = reader.buffered();
        if (chunk.len == 0 or filled + chunk.len > raw.len) return short_fail;
        @memcpy(raw[filled..][0..chunk.len], chunk);
        filled += chunk.len;
        reader.tossBuffered();
    }
}

fn onFrame(writer: *std.Io.Writer, resp: *Resp, fr: bolt.h2.Parsed) Step {
    switch (fr.kind) {
        .settings => {
            if (fr.flags & 0x1 != 0) return .cont;
            if (fr.payload.len % 6 != 0) return resp.fail(short_fail);
            var at: usize = 0;
            while (at + 6 <= fr.payload.len) : (at += 6) {
                const id = std.mem.readInt(u16, fr.payload[at..][0..2], .big);
                const value = std.mem.readInt(u32, fr.payload[at + 2 ..][0..4], .big);
                if (id == 0x1) resp.table.setCapacity(@min(value, bolt.hpack.max_table_capacity));
            }
            return writeControl(writer, .settings, 0x1, &.{});
        },
        .ping => {
            if (fr.stream_id != 0 or fr.payload.len != 8) return resp.fail(short_fail);
            if (fr.flags & 0x1 != 0) return .cont;
            return writeControl(writer, .ping, 0x1, fr.payload);
        },
        .window_update, .priority => return .cont,
        .rst_stream, .goaway, .push_promise => return resp.fail(short_fail),
        .data => {
            if (fr.stream_id != 1 or resp.assembling) return resp.fail(short_fail);
            const bytes = frameContents(fr) orelse return resp.fail(short_fail);
            if (resp.body.writer.end + bytes.len > max_payload + 5) return resp.fail(short_fail);
            resp.body.writer.writeAll(bytes) catch return resp.fail(oom);
            if (fr.flags & 0x1 != 0) return .done;
            return .cont;
        },
        .headers, .continuation => return onHeaders(resp, fr),
        _ => return .cont,
    }
}

fn writeControl(writer: *std.Io.Writer, kind: bolt.transport.FrameType, flags: u8, payload: []const u8) Step {
    var frame: [32]u8 = undefined;
    var n: usize = 0;
    bolt.h2.appendFrame(&frame, &n, kind, flags, 0, payload);
    writer.writeAll(frame[0..n]) catch return .{ .fail = write_fail };
    writer.flush() catch return .{ .fail = write_fail };
    return .cont;
}

fn onHeaders(resp: *Resp, fr: bolt.h2.Parsed) Step {
    if (fr.stream_id != 1) return resp.fail(short_fail);
    if (fr.kind == .headers) {
        if (resp.assembling) return resp.fail(short_fail);
        resp.header_len = 0;
        resp.assembling = true;
        if (fr.flags & 0x1 != 0) resp.end_after_headers = true;
    } else if (!resp.assembling) return resp.fail(short_fail);

    const bytes = frameContents(fr) orelse return resp.fail(short_fail);
    if (resp.header_len + bytes.len > resp.header_buf.len) return resp.fail(short_fail);
    @memcpy(resp.header_buf[resp.header_len..][0..bytes.len], bytes);
    resp.header_len += bytes.len;
    if (fr.flags & 0x4 == 0) return .cont;

    if (takeHeaders(resp)) |exit| return resp.fail(exit);
    resp.assembling = false;
    const ended = resp.end_after_headers;
    resp.end_after_headers = false;
    return if (ended) .done else .cont;
}

fn takeHeaders(resp: *Resp) ?transfer.Exit {
    var headers: [32]bolt.hpack.Header = undefined;
    var arena: [4096]u8 = undefined;
    const decoded = bolt.hpack.decode(&resp.table, resp.header_buf[0..resp.header_len], &headers, &arena) catch return short_fail;
    for (headers[0..decoded.headers]) |header| {
        if (std.ascii.eqlIgnoreCase(header.name, "grpc-status")) {
            if (header.value.len > resp.status_raw.len) return short_fail;
            @memcpy(resp.status_raw[0..header.value.len], header.value);
            resp.status_len = header.value.len;
            resp.saw_status = true;
        } else if (std.ascii.eqlIgnoreCase(header.name, "grpc-message")) {
            const n = @min(header.value.len, resp.message_raw.len);
            @memcpy(resp.message_raw[0..n], header.value[0..n]);
            resp.message_len = n;
        }
    }
    return null;
}

fn frameContents(fr: bolt.h2.Parsed) ?[]const u8 {
    var payload = fr.payload;
    if (fr.flags & 0x8 != 0) {
        if (fr.kind == .continuation or payload.len == 0) return null;
        const pad: usize = payload[0];
        if (payload.len < 1 + pad) return null;
        payload = payload[1 .. payload.len - pad];
    }
    if (fr.kind == .headers and fr.flags & 0x20 != 0) {
        if (payload.len < 5) return null;
        payload = payload[5..];
    }
    return payload;
}

fn finish(resp: *Resp, stdout: *std.Io.Writer, status_buf: *[160]u8) transfer.Exit {
    const message = decodeMessage(resp.body.writer.buffered());
    if (message) |bytes| {
        stdout.writeAll(bytes) catch return write_fail;
        stdout.flush() catch return write_fail;
    }
    if (!resp.saw_status) return if (message == null) short_fail else no_status;
    const code = std.fmt.parseInt(u32, resp.status_raw[0..resp.status_len], 10) catch return short_fail;
    if (code == 0) return if (message == null) short_fail else ok;
    const text = if (resp.message_len == 0)
        std.fmt.bufPrint(status_buf, "grpc status {d}", .{code}) catch "grpc status"
    else
        std.fmt.bufPrint(status_buf, "grpc status {d}: {s}", .{ code, resp.message_raw[0..resp.message_len] }) catch "grpc status";
    return .{ .code = 22, .reason = .{ .static = text } };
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

fn requestComplete(buf: []const u8) bool {
    if (buf.len < bolt.h2.preface.len) return false;
    if (!std.mem.eql(u8, buf[0..bolt.h2.preface.len], bolt.h2.preface)) return false;
    var i: usize = bolt.h2.preface.len;
    var saw_end = false;
    while (i < buf.len) {
        const frame = bolt.h2.nextFrame(buf, &i) orelse return false;
        const end = frame.flags & 0x1 != 0 and (frame.kind == .data or frame.kind == .headers);
        if (frame.stream_id != 0 and end) saw_end = true;
    }
    return saw_end;
}

fn acceptServe(io: std.Io, server: *std.Io.net.Server, handler: bolt.Handler) !void {
    const stream = try server.accept(io);
    defer stream.close(io);
    var socket_buf: [8192]u8 = undefined;
    var reader = stream.reader(io, &socket_buf);
    while (!requestComplete(reader.interface.buffered())) {
        reader.interface.fillMore() catch return error.RequestIncomplete;
    }
    var out: [16384]u8 = undefined;
    var body_buf: [1024]u8 = undefined;
    const got = try bolt.h2.serveBuffer(
        std.heap.page_allocator,
        reader.interface.buffered(),
        .{ .grpc = true },
        handler,
        &out,
        &body_buf,
    );
    reader.interface.tossBuffered();
    var write_buf: [4096]u8 = undefined;
    var writer = stream.writer(io, &write_buf);
    try writer.interface.writeAll(got.written);
    try writer.interface.flush();
    var discard: [256]u8 = undefined;
    while (true) {
        const n = reader.interface.readSliceShort(&discard) catch break;
        if (n == 0) break;
    }
}

fn roundTrip(
    io: std.Io,
    handler: bolt.Handler,
    payload: []const u8,
    body: []u8,
    status_buf: *[160]u8,
) !struct { transfer.Exit, usize } {
    const gpa = std.testing.allocator;
    var fixture = try Fixture.start(io);
    defer fixture.deinit();
    var serve = try io.concurrent(acceptServe, .{ io, &fixture.server, handler });
    var url_buf: [96]u8 = undefined;
    const url = std.fmt.bufPrint(&url_buf, "http://127.0.0.1:{d}/Greeter/SayHello", .{fixture.port}) catch unreachable;
    var stdout: std.Io.Writer = .fixed(body);
    const exit = call(io, gpa, url, payload, &stdout, status_buf);
    const len = stdout.buffered().len;
    try serve.await(io);
    return .{ exit, len };
}

fn statusHandler(_: *const bolt.Request, resp: *bolt.Response) void {
    resp.body = "x";
    resp.setHeader("grpc-status", "13") catch {};
    resp.setHeader("grpc-message", "nope") catch {};
}

test "grpc url checks happen before a socket" {
    const io = std.testing.io;
    const gpa = std.testing.allocator;
    var body: [8]u8 = undefined;
    var status_buf: [160]u8 = undefined;
    var stdout: std.Io.Writer = .fixed(&body);

    const https = call(io, gpa, "https://127.0.0.1/Greeter/SayHello", "", &stdout, &status_buf);
    try std.testing.expectEqual(@as(u8, 1), https.code);
    try std.testing.expectEqualStrings("grpc requires cleartext http", https.reason.static);

    const user = call(io, gpa, "http://user@127.0.0.1/Greeter/SayHello", "", &stdout, &status_buf);
    try std.testing.expectEqual(@as(u8, 3), user.code);
    try std.testing.expectEqualStrings("authentication in the URL is not supported", user.reason.static);

    const path = call(io, gpa, "http://127.0.0.1:1/not-a-call", "", &stdout, &status_buf);
    try std.testing.expectEqual(@as(u8, 3), path.code);
    try std.testing.expectEqualStrings("grpc path must be /Service/Method", path.reason.static);
    try std.testing.expectEqual(@as(usize, 0), stdout.buffered().len);
}

test "unary SayHello returns the handler message" {
    const io = std.testing.io;
    var body: [64]u8 = undefined;
    var status_buf: [160]u8 = undefined;
    const exit, const len = try roundTrip(io, bolt.benchmarkHandler, "", &body, &status_buf);
    try std.testing.expectEqual(@as(u8, 0), exit.code);
    try std.testing.expectEqualStrings(bolt.plaintext_body, body[0..len]);

    const again, const again_len = try roundTrip(io, bolt.benchmarkHandler, "ping", &body, &status_buf);
    try std.testing.expectEqual(@as(u8, 0), again.code);
    try std.testing.expectEqualStrings(bolt.plaintext_body, body[0..again_len]);
}

test "a non-zero grpc status is exit 22" {
    var body: [64]u8 = undefined;
    var status_buf: [160]u8 = undefined;
    const exit, const len = try roundTrip(std.testing.io, statusHandler, "", &body, &status_buf);
    try std.testing.expectEqual(@as(u8, 22), exit.code);
    try std.testing.expectEqualStrings("grpc status 13: nope", exit.reason.static);
    try std.testing.expectEqualStrings("x", body[0..len]);
}

test "payload file and an empty message" {
    const io = std.testing.io;
    const gpa = std.testing.allocator;
    const empty = try loadPayload(io, gpa, null);
    defer gpa.free(empty);
    try std.testing.expectEqual(@as(usize, 0), empty.len);

    try std.testing.expectError(error.PayloadRead, loadPayload(io, gpa, "no-such-zurl-grpc-body"));

    try std.Io.Dir.cwd().createDirPath(io, ".zig-cache");
    const rel = ".zig-cache/zurl-grpc-body.bin";
    try std.Io.Dir.cwd().writeFile(io, .{ .sub_path = rel, .data = "abc" });
    defer std.Io.Dir.cwd().deleteFile(io, rel) catch {};
    const loaded = try loadPayload(io, gpa, "@.zig-cache/zurl-grpc-body.bin");
    defer gpa.free(loaded);
    try std.testing.expectEqualStrings("abc", loaded);
}
