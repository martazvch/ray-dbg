const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const mod = b.createModule(.{
        .root_source_file = b.path("src/raydbg.zig"),
        .target = target,
        .optimize = optimize,
    });

    const exe = b.addExecutable(.{
        .name = "raydbg",
        .root_module = mod,
    });

    const dvui_dep = b.dependency("dvui", .{ .target = target, .optimize = optimize, .backend = .sdl3 });
    const ray = b.dependency("ray", .{ .target = target, .optimize = optimize });
    const clarg = b.dependency("clarg", .{ .target = target, .optimize = optimize });

    exe.root_module.addImport("dvui", dvui_dep.module("dvui_sdl3"));
    exe.root_module.addImport("ray", ray.module("ray"));
    exe.root_module.addImport("clarg", clarg.module("clarg"));

    b.installArtifact(exe);
    const run_step = b.step("run", "Run the app");

    const run_cmd = b.addRunArtifact(exe);
    run_step.dependOn(&run_cmd.step);

    run_cmd.step.dependOn(b.getInstallStep());

    if (b.args) |args| {
        run_cmd.addArgs(args);
    }

    // --------
    // For ZLS
    // --------
    const exe_check = b.addExecutable(.{
        .name = "foo",
        .root_module = mod,
    });
    exe_check.root_module.addImport("dvui", dvui_dep.module("dvui_sdl3"));
    exe_check.root_module.addImport("backend", dvui_dep.module("sdl3"));
    exe_check.root_module.addImport("ray", ray.module("ray"));
    exe_check.root_module.addImport("clarg", clarg.module("clarg"));

    const check = b.step("check", "Check if foo compiles");
    check.dependOn(&exe_check.step);

    const exe_tests = b.addTest(.{
        .root_module = exe.root_module,
    });

    const run_exe_tests = b.addRunArtifact(exe_tests);

    const test_step = b.step("test", "Run tests");
    test_step.dependOn(&run_exe_tests.step);
}
