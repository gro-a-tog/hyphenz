//! hyphenz-compile, the program the build runs for each language: it reads
//! a file of patterns, and one of exceptions where the language has one,
//! and writes the table that `hyphenz.Table` searches.
//!
//!     hyphenz-compile [--exceptions <file>] [--dotless-i]
//!         --min-before <n> --min-after <n> <patterns> <table>
//!
//! A project that has patterns of its own runs it the same way, as the
//! artifact `hyphenz-compile` of this package.

const std = @import("std");

const compiler = @import("compiler.zig");

const usage =
    \\usage: hyphenz-compile [--exceptions <file>] [--dotless-i]
    \\           --min-before <n> --min-after <n> <patterns> <table>
    \\
;

pub fn main(init: std.process.Init) !void {
    const arena = init.arena.allocator();
    const io = init.io;
    const args = try init.minimal.args.toSlice(arena);

    var exceptions_path: ?[]const u8 = null;
    var min_before: ?u8 = null;
    var min_after: ?u8 = null;
    var has_dotless_i = false;
    var paths: [2][]const u8 = undefined;
    var paths_len: usize = 0;
    var index: usize = 1;
    while (index < args.len) : (index += 1) {
        const arg = args[index];
        if (std.mem.eql(u8, arg, "--dotless-i")) {
            has_dotless_i = true;
        } else if (std.mem.startsWith(u8, arg, "--")) {
            index += 1;
            if (index == args.len) fatal("{s} needs a value\n{s}", .{ arg, usage });
            const value = args[index];
            if (std.mem.eql(u8, arg, "--exceptions")) {
                exceptions_path = value;
            } else if (std.mem.eql(u8, arg, "--min-before")) {
                min_before = std.fmt.parseInt(u8, value, 10) catch fatal("{s} is no count of letters", .{value});
            } else if (std.mem.eql(u8, arg, "--min-after")) {
                min_after = std.fmt.parseInt(u8, value, 10) catch fatal("{s} is no count of letters", .{value});
            } else fatal("unknown option {s}\n{s}", .{ arg, usage });
        } else {
            if (paths_len == paths.len) fatal("{s}", .{usage});
            paths[paths_len] = arg;
            paths_len += 1;
        }
    }
    if (paths_len != paths.len or min_before == null or min_after == null) fatal("{s}", .{usage});

    const cwd = std.Io.Dir.cwd();
    const patterns = cwd.readFileAlloc(io, paths[0], arena, .unlimited) catch |err|
        fatal("{s}: {t}", .{ paths[0], err });
    const exceptions = if (exceptions_path) |path|
        cwd.readFileAlloc(io, path, arena, .unlimited) catch |err| fatal("{s}: {t}", .{ path, err })
    else
        "";

    const table = compiler.compile(arena, .{
        .patterns = patterns,
        .exceptions = exceptions,
        .min_before = min_before.?,
        .min_after = min_after.?,
        .has_dotless_i = has_dotless_i,
    }) catch |err| fatal("{s}: {t}", .{ paths[0], err });
    cwd.writeFile(io, .{ .sub_path = paths[1], .data = table }) catch |err|
        fatal("{s}: {t}", .{ paths[1], err });
}

fn fatal(comptime format: []const u8, args: anytype) noreturn {
    std.debug.print("hyphenz-compile: " ++ format ++ "\n", args);
    std.process.exit(1);
}
