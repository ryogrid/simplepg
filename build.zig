const std = @import("std");

// simplepg build: Zig executable + flex/bison-generated parser C code
// (design/07 section 4). Generated sources live in the build cache,
// never in the source tree.
//
// flex/bison are located via $SIMPLEPG_FLEX / $SIMPLEPG_BISON, else
// "flex"/"bison" on PATH. With -Dparser-gen=false the committed
// generated sources under src/backend/parser/generated/ are used
// instead (for machines without flex/bison); regenerate and commit
// them whenever gram.y/scan.l change.

fn toolPath(b: *std.Build, env_name: []const u8, default: []const u8) []const u8 {
    return b.graph.environ_map.get(env_name) orelse default;
}

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const parser_gen = b.option(bool, "parser-gen", "Generate parser C sources with flex/bison (default: true; false uses committed generated sources)") orelse true;

    var gram_c: std.Build.LazyPath = undefined;
    var scan_c: std.Build.LazyPath = undefined;
    var gram_dir: std.Build.LazyPath = undefined;
    var scan_dir: std.Build.LazyPath = undefined;

    if (parser_gen) {
        const flex = toolPath(b, "SIMPLEPG_FLEX", "flex");
        const bison = toolPath(b, "SIMPLEPG_BISON", "bison");

        // --- bison: gram.y -> gram.tab.c + gram.tab.h (in output dir) ---
        const bison_run = std.Build.Step.Run.create(b, "bison gram.y");
        bison_run.addArgs(&.{ bison, "-d", "-o" });
        gram_c = bison_run.addOutputFileArg("gram.tab.c");
        bison_run.addFileArg(b.path("src/backend/parser/gram.y"));
        // gram.tab.h is written next to gram.tab.c by bison -d; declare
        // the directory as an include path so scan.l/gram.y can include it.
        gram_dir = gram_c.dirname();

        // --- flex: scan.l -> scan.c + scan.h ---
        const flex_run = std.Build.Step.Run.create(b, "flex scan.l");
        flex_run.addArgs(&.{flex});
        scan_c = flex_run.addPrefixedOutputFileArg("--outfile=", "scan.c");
        const scan_h = flex_run.addPrefixedOutputFileArg("--header-file=", "scan.h");
        flex_run.addFileArg(b.path("src/backend/parser/scan.l"));
        scan_dir = scan_h.dirname();
    } else {
        gram_c = b.path("src/backend/parser/generated/gram.tab.c");
        scan_c = b.path("src/backend/parser/generated/scan.c");
        gram_dir = b.path("src/backend/parser/generated");
        scan_dir = gram_dir;
    }

    const c_flags = &[_][]const u8{
        "-std=gnu11",
        "-Wno-unused-function",
        "-Wno-unused-parameter",
        "-Wno-sign-compare",
    };

    const root_module = b.createModule(.{
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = optimize,
        .link_libc = true,
    });
    root_module.addIncludePath(gram_dir);
    root_module.addIncludePath(scan_dir);
    root_module.addCSourceFile(.{ .file = gram_c, .flags = c_flags });
    root_module.addCSourceFile(.{ .file = scan_c, .flags = c_flags });

    const exe = b.addExecutable(.{
        .name = "simplepg",
        .root_module = root_module,
    });
    b.installArtifact(exe);

    const run_cmd = b.addRunArtifact(exe);
    run_cmd.step.dependOn(b.getInstallStep());
    const run_step = b.step("run", "Run simplepg");
    run_step.dependOn(&run_cmd.step);

    // Test root imports every module (src/all_tests.zig) so the test
    // step covers the whole tree, not just main.zig's imports. It
    // needs the same parser C sources (parser.zig externs).
    const test_module = b.createModule(.{
        .root_source_file = b.path("src/all_tests.zig"),
        .target = target,
        .optimize = optimize,
        .link_libc = true,
    });
    test_module.addIncludePath(gram_dir);
    test_module.addIncludePath(scan_dir);
    test_module.addCSourceFile(.{ .file = gram_c, .flags = c_flags });
    test_module.addCSourceFile(.{ .file = scan_c, .flags = c_flags });

    const unit_tests = b.addTest(.{ .root_module = test_module });
    const run_unit_tests = b.addRunArtifact(unit_tests);
    const test_step = b.step("test", "Run unit tests");
    test_step.dependOn(&run_unit_tests.step);
}
