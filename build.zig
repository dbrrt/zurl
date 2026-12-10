const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const strip = b.option(bool, "strip", "Omit debug information");

    const bolt_dep = b.dependency("bolt", .{
        .target = target,
        .optimize = optimize,
    });

    const exe = b.addExecutable(.{
        .name = "zurl",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/main.zig"),
            .target = target,
            .optimize = optimize,
            .strip = strip,
            .imports = &.{
                .{ .name = "bolt", .module = bolt_dep.module("bolt") },
            },
        }),
    });

    b.installArtifact(exe);

    const run_cmd = b.addRunArtifact(exe);
    run_cmd.step.dependOn(b.getInstallStep());
    if (b.args) |args| run_cmd.addArgs(args);
    const run_step = b.step("run", "Run zurl");
    run_step.dependOn(&run_cmd.step);

    const tests = b.addTest(.{
        .root_module = exe.root_module,
    });
    const run_tests = b.addRunArtifact(tests);
    const test_step = b.step("test", "Run tests");
    test_step.dependOn(&run_tests.step);

    // kcov writes one report under kcov-output/. The null slot is the test binary.
    // The self-hosted x86_64 backend emits debug info kcov cannot map, so this
    // binary uses LLVM. The other steps keep the default backend.
    const covered = b.addTest(.{
        .root_module = exe.root_module,
        .use_llvm = true,
    });
    covered.setExecCmd(&.{
        "kcov",
        "--include-pattern=/zurl/src/",
        "--exclude-pattern=/lib/std",
        "kcov-output",
        null,
    });
    const coverage_step = b.step("coverage", "Run tests under kcov and write kcov-output/");
    coverage_step.dependOn(&b.addRunArtifact(covered).step);
}
