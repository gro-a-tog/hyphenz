//! Keeps the README's example the one that the tests compile and run.

const std = @import("std");

test "the README shows examples/readme.zig word for word" {
    const readme = @embedFile("README.md");
    const example = @embedFile("examples/readme.zig");
    try std.testing.expect(std.mem.find(u8, readme, example) != null);
}
