//! Keeps the README's example the one that the tests compile and run, and
//! its table of languages the one that the build reads.

const std = @import("std");

const languages = @import("languages.zig");

test "the README shows examples/readme.zig word for word" {
    const readme = @embedFile("README.md");
    const example = @embedFile("examples/readme.zig");
    try std.testing.expect(std.mem.find(u8, readme, example) != null);
}

test "the README has the line of every language" {
    const readme = @embedFile("README.md");
    for (languages.all) |language| {
        var buffer: [256]u8 = undefined;
        const row = try std.fmt.bufPrint(&buffer, "| `{s}` | {s} | {s} | {d} | {d} |\n", .{
            language.tag,
            language.name,
            language.license,
            language.min_before,
            language.min_after,
        });
        std.testing.expect(std.mem.find(u8, readme, row) != null) catch |err| {
            std.debug.print("README.md lacks the line of languages.zig for {s}\n", .{language.tag});
            return err;
        };
    }
}
