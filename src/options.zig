const std = @import("std");

pub const version = "0.0.0";

pub const version_line = "zurl " ++ version ++ "\n";

pub const help_text =
    \\zurl [--help] [--version] [--grpc] [--grpc-body FILE] [--] URL
    \\
    \\  --help       show this help and exit
    \\  --version    print the version and exit
    \\  --grpc       one unary gRPC call over cleartext HTTP/2
    \\  --grpc-body  protobuf message from FILE, @FILE, or -
    \\  --           end of options
    \\  URL          one http or https address
    \\
;

pub const Usage = union(enum) {
    no_url,
    extra_argument,
    unknown_option: []const u8,
    missing_grpc_body,
    grpc_body_requires_grpc,
};

pub const GrpcCall = struct {
    url: []const u8,
    /// Null sends an empty message. `-` reads standard input. `@file` and a bare path read that file.
    body: ?[]const u8,
};

pub const Invocation = union(enum) {
    help,
    version,
    url: []const u8,
    grpc: GrpcCall,
    usage: Usage,
};

pub fn parse(args: []const []const u8) Invocation {
    var help = false;
    var version_flag = false;
    var grpc = false;
    var grpc_body: ?[]const u8 = null;
    var url: ?[]const u8 = null;
    var ended = false;

    var i: usize = 1;
    while (i < args.len) : (i += 1) {
        const arg = args[i];
        if (!ended and std.mem.eql(u8, arg, "--")) {
            ended = true;
            continue;
        }
        if (!ended and (std.mem.eql(u8, arg, "--help") or std.mem.eql(u8, arg, "--version"))) {
            if (help or version_flag or grpc or url != null) return .{ .usage = .extra_argument };
            if (std.mem.eql(u8, arg, "--help")) help = true else version_flag = true;
            continue;
        }
        if (!ended and std.mem.eql(u8, arg, "--grpc")) {
            if (grpc or help or version_flag or url != null) return .{ .usage = .extra_argument };
            grpc = true;
            continue;
        }
        if (!ended and std.mem.eql(u8, arg, "--grpc-body")) {
            i += 1;
            if (i >= args.len) return .{ .usage = .missing_grpc_body };
            if (grpc_body != null) return .{ .usage = .extra_argument };
            grpc_body = args[i];
            continue;
        }
        if (!ended and arg.len > 1 and arg[0] == '-') {
            return .{ .usage = .{ .unknown_option = arg } };
        }
        if (url != null or help or version_flag) return .{ .usage = .extra_argument };
        url = arg;
    }

    if (grpc_body != null and !grpc) return .{ .usage = .grpc_body_requires_grpc };
    if (help) return .help;
    if (version_flag) return .version;
    const text = url orelse return .{ .usage = .no_url };
    if (grpc) return .{ .grpc = .{ .url = text, .body = grpc_body } };
    return .{ .url = text };
}

pub fn writeUsage(usage: Usage, buf: []u8) []const u8 {
    return switch (usage) {
        .no_url => std.fmt.bufPrint(buf, "zurl: no URL\n", .{}) catch "zurl: no URL\n",
        .extra_argument => "zurl: extra argument\n",
        .unknown_option => |option| std.fmt.bufPrint(buf, "zurl: unknown option: {s}\n", .{option}) catch "zurl: unknown option\n",
        .missing_grpc_body => "zurl: --grpc-body requires a file\n",
        .grpc_body_requires_grpc => "zurl: --grpc-body requires --grpc\n",
    };
}

test "help and version stand alone" {
    try std.testing.expectEqual(.help, parse(&.{ "zurl", "--help" }));
    try std.testing.expectEqual(.version, parse(&.{ "zurl", "--version" }));
    const dashed = parse(&.{ "zurl", "--", "--help" });
    try std.testing.expectEqualStrings("--help", dashed.url);
}

test "usage exits before a transfer would start" {
    try std.testing.expectEqual(.no_url, parse(&.{"zurl"}).usage);
    try std.testing.expectEqual(.extra_argument, parse(&.{ "zurl", "http://a", "http://b" }).usage);
    try std.testing.expectEqualStrings("--compressed", parse(&.{ "zurl", "--compressed" }).usage.unknown_option);
    try std.testing.expectEqualStrings("--compressed", parse(&.{ "zurl", "http://127.0.0.1/", "--compressed" }).usage.unknown_option);
    try std.testing.expectEqualStrings("http://127.0.0.1/", parse(&.{ "zurl", "--", "http://127.0.0.1/" }).url);
    try std.testing.expectEqualStrings("-http://127.0.0.1/", parse(&.{ "zurl", "--", "-http://127.0.0.1/" }).url);
}

test "grpc invocation" {
    const call = parse(&.{ "zurl", "--grpc", "http://127.0.0.1:8080/Greeter/SayHello" });
    try std.testing.expectEqualStrings("http://127.0.0.1:8080/Greeter/SayHello", call.grpc.url);
    try std.testing.expect(call.grpc.body == null);

    const with_body = parse(&.{ "zurl", "--grpc", "--grpc-body", "@msg.pb", "http://127.0.0.1:8080/Greeter/SayHello" });
    try std.testing.expectEqualStrings("@msg.pb", with_body.grpc.body.?);
    try std.testing.expectEqual(.missing_grpc_body, parse(&.{ "zurl", "--grpc", "--grpc-body" }).usage);
    try std.testing.expectEqual(.grpc_body_requires_grpc, parse(&.{ "zurl", "--grpc-body", "a", "http://127.0.0.1/" }).usage);
}
