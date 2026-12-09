const std = @import("std");
const options = @import("options.zig");
const transfer = @import("transfer.zig");
const grpc = @import("grpc.zig");

test {
    _ = options;
    _ = transfer;
    _ = grpc;
}

pub fn main(init: std.process.Init) void {
    const args = init.minimal.args.toSlice(init.arena.allocator()) catch std.process.exit(1);
    var out_buf: [8192]u8 = undefined;
    var err_buf: [512]u8 = undefined;
    var stdout_file = std.Io.File.stdout().writerStreaming(init.io, &out_buf);
    var stderr_file = std.Io.File.stderr().writerStreaming(init.io, &err_buf);
    const code = execute(init.io, init.gpa, args, &stdout_file.interface, &stderr_file.interface);
    stdout_file.interface.flush() catch {};
    stderr_file.interface.flush() catch {};
    std.process.exit(code);
}

pub fn execute(
    io: std.Io,
    gpa: std.mem.Allocator,
    args: []const []const u8,
    stdout: *std.Io.Writer,
    stderr: *std.Io.Writer,
) u8 {
    switch (options.parse(args)) {
        .help => {
            stdout.writeAll(options.help_text) catch return writeError(stderr);
            stdout.flush() catch return writeError(stderr);
            return 0;
        },
        .version => {
            stdout.writeAll(options.version_line) catch return writeError(stderr);
            stdout.flush() catch return writeError(stderr);
            return 0;
        },
        .usage => |usage| {
            var buf: [256]u8 = undefined;
            const line = options.writeUsage(usage, &buf);
            stderr.writeAll(line) catch return 2;
            stderr.flush() catch return 2;
            return 2;
        },
        .url => |url| {
            const exit = transfer.fetch(io, gpa, url, stdout);
            return report(exit, stderr);
        },
        .grpc => |grpc_call| {
            const payload = grpc.loadPayload(io, gpa, grpc_call.body) catch |err| {
                const line: []const u8 = switch (err) {
                    error.OutOfMemory => "zurl: out of memory\n",
                    error.PayloadRead => "zurl: failed to read payload\n",
                };
                const code: u8 = switch (err) {
                    error.OutOfMemory => 1,
                    error.PayloadRead => 26,
                };
                stderr.writeAll(line) catch return code;
                stderr.flush() catch return code;
                return code;
            };
            defer gpa.free(payload);
            var status_buf: [160]u8 = undefined;
            const exit = grpc.call(io, gpa, grpc_call.url, payload, stdout, &status_buf);
            return report(exit, stderr);
        },
    }
}

fn report(exit: transfer.Exit, stderr: *std.Io.Writer) u8 {
    var buf: [256]u8 = undefined;
    const line = formatExit(exit, &buf);
    if (line.len != 0) {
        stderr.writeAll(line) catch return exit.code;
        stderr.flush() catch return exit.code;
    }
    return exit.code;
}

fn writeError(stderr: *std.Io.Writer) u8 {
    stderr.writeAll("zurl: write error\n") catch return 23;
    stderr.flush() catch return 23;
    return 23;
}

fn formatExit(exit: transfer.Exit, buf: []u8) []const u8 {
    return switch (exit.reason) {
        .none => "",
        .static => |reason| std.fmt.bufPrint(buf, "zurl: {s}\n", .{reason}) catch "zurl: transfer closed early\n",
        .scheme => |scheme| std.fmt.bufPrint(buf, "zurl: unsupported scheme: {s}\n", .{scheme}) catch "zurl: unsupported scheme\n",
    };
}

test "version help and unknown flags" {
    const io = std.testing.io;
    const gpa = std.testing.allocator;
    var out_buf: [1024]u8 = undefined;
    var err_buf: [256]u8 = undefined;

    var stdout: std.Io.Writer = .fixed(&out_buf);
    var stderr: std.Io.Writer = .fixed(&err_buf);
    try std.testing.expectEqual(@as(u8, 0), execute(io, gpa, &.{ "zurl", "--version" }, &stdout, &stderr));
    try std.testing.expectEqualStrings("zurl 0.0.0\n", stdout.buffered());
    try std.testing.expectEqual(@as(usize, 0), stderr.buffered().len);

    stdout = .fixed(&out_buf);
    stderr = .fixed(&err_buf);
    try std.testing.expectEqual(@as(u8, 0), execute(io, gpa, &.{ "zurl", "--help" }, &stdout, &stderr));
    try std.testing.expect(std.mem.indexOf(u8, stdout.buffered(), "zurl") != null);
    try std.testing.expect(std.mem.indexOf(u8, stdout.buffered(), "--help") != null);
    try std.testing.expect(std.mem.indexOf(u8, stdout.buffered(), "--version") != null);
    try std.testing.expect(std.mem.indexOf(u8, stdout.buffered(), "URL") != null);
    try std.testing.expect(std.mem.indexOf(u8, stdout.buffered(), "--grpc") != null);
    try std.testing.expectEqual(@as(usize, 0), stderr.buffered().len);

    stdout = .fixed(&out_buf);
    stderr = .fixed(&err_buf);
    try std.testing.expectEqual(@as(u8, 2), execute(io, gpa, &.{ "zurl", "--compressed", "http://127.0.0.1:1/" }, &stdout, &stderr));
    try std.testing.expectEqualStrings("zurl: unknown option: --compressed\n", stderr.buffered());
    try std.testing.expectEqual(@as(usize, 0), stdout.buffered().len);

    stdout = .fixed(&out_buf);
    stderr = .fixed(&err_buf);
    try std.testing.expectEqual(@as(u8, 2), execute(io, gpa, &.{"zurl"}, &stdout, &stderr));
    try std.testing.expectEqualStrings("zurl: no URL\n", stderr.buffered());

    stdout = .fixed(&out_buf);
    stderr = .fixed(&err_buf);
    try std.testing.expectEqual(@as(u8, 2), execute(io, gpa, &.{ "zurl", "--grpc" }, &stdout, &stderr));
    try std.testing.expectEqualStrings("zurl: no URL\n", stderr.buffered());

    stdout = .fixed(&out_buf);
    stderr = .fixed(&err_buf);
    try std.testing.expectEqual(@as(u8, 2), execute(io, gpa, &.{ "zurl", "--grpc-body", "a", "http://127.0.0.1/" }, &stdout, &stderr));
    try std.testing.expectEqualStrings("zurl: --grpc-body requires --grpc\n", stderr.buffered());
}
