// simplepg entry point.
//
// Mirrors PostgreSQL's src/backend/main/main.c dispatch (postmaster /
// single-user / initdb modes). Phase 0: --help/--version and a
// placeholder server entry; real modes land in later phases
// (design/07 section 6).

const std = @import("std");
const parser = @import("backend/parser/parser.zig");

pub const version_string = "simplepg 19.0-compatible development build";

const usage =
    \\Usage: simplepg [OPTION]...
    \\
    \\Options:
    \\  --help       show this help, then exit
    \\  --version    output version information, then exit
    \\
    \\simplepg is a port of the PostgreSQL 19.0 core to Zig.
    \\The server proper is not implemented yet (Phase 0 skeleton).
    \\
;

pub fn main(init: std.process.Init) !void {
    var args = init.minimal.args.iterate();
    _ = args.skip(); // argv[0]

    var stdout_buffer: [4096]u8 = undefined;
    var stdout_writer = std.Io.File.stdout().writer(init.io, &stdout_buffer);
    const stdout = &stdout_writer.interface;
    defer stdout.flush() catch {};

    while (args.next()) |arg| {
        if (std.mem.eql(u8, arg, "--version") or std.mem.eql(u8, arg, "-V")) {
            try stdout.print("{s}\n", .{version_string});
            return;
        } else if (std.mem.eql(u8, arg, "--help") or std.mem.eql(u8, arg, "-h") or std.mem.eql(u8, arg, "-?")) {
            try stdout.writeAll(usage);
            return;
        } else {
            var stderr_buffer: [1024]u8 = undefined;
            var stderr_writer = std.Io.File.stderr().writer(init.io, &stderr_buffer);
            const stderr = &stderr_writer.interface;
            try stderr.print("simplepg: unrecognized option: {s}\nTry \"simplepg --help\" for more information.\n", .{arg});
            try stderr.flush();
            std.process.exit(1);
        }
    }

    // Placeholder server entry (postmaster lands in Phase 2/5).
    // Exercise the flex/bison pipeline so a broken parser fails loudly.
    const probe = parser.parse("SELECT 1;") catch {
        try stdout.print("{s}\nparser self-check failed\n", .{version_string});
        std.process.exit(1);
    };
    std.debug.assert(probe == 1);
    try stdout.print("{s}\nserver not implemented yet (Phase 0 skeleton)\n", .{version_string});
}

test {
    _ = parser;
}
