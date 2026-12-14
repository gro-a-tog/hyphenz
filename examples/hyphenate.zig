//! Prints each word with a hyphen wherever it may break.
//!
//!     zig build hyphenate -- en-US hyphenation example
//!     hy-phen-ation
//!     ex-am-ple

const std = @import("std");

const hyphenz = @import("hyphenz");

pub fn main(init: std.process.Init) !void {
    const args = try init.minimal.args.toSlice(init.arena.allocator());
    if (args.len < 3) {
        std.debug.print("usage: hyphenate <language tag> <word>...\n", .{});
        std.process.exit(1);
    }
    const language = hyphenz.lookup(args[1]) orelse {
        std.debug.print("hyphenate: no patterns for the language {s}\n", .{args[1]});
        std.process.exit(1);
    };

    var buffer: [4096]u8 = undefined;
    var stdout = std.Io.File.stdout().writer(init.io, &buffer);
    const out = &stdout.interface;
    for (args[2..]) |word| {
        var start: usize = 0;
        var breaks = hyphenz.table(language).hyphenate(word, .{});
        while (breaks.next()) |offset| {
            try out.print("{s}-", .{word[start..offset]});
            start = offset;
        }
        try out.print("{s}\n", .{word[start..]});
    }
    try out.flush();
}
