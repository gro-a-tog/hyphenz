//! Which characters a word is made of, in any script. A letter that the
//! language's patterns lack, such as the `è` of "ampère" in English, stays
//! part of its word, as it does for TeX. Any other character ends the word.

const std = @import("std");

const bounds = @import("letters/bounds.zig").bounds;

/// Returns whether a character is a letter or a mark: a Unicode general
/// category that starts with L or M. No character outside the Basic
/// Multilingual Plane counts, since no language of the collection has one.
pub fn isLetter(character: u21) bool {
    if (character < 0x80) return std.ascii.isAlphabetic(@intCast(character));
    const in_plane = std.math.cast(u16, character) orelse return false;
    // Each run of letters gives two bounds, so a character inside a run has
    // an odd number of them at or before it.
    const passed = std.sort.upperBound(u16, &bounds, in_plane, order);
    return passed % 2 == 1;
}

fn order(character: u16, bound: u16) std.math.Order {
    return std.math.order(character, bound);
}

test isLetter {
    const expect = std.testing.expect;
    try expect(isLetter('a'));
    try expect(isLetter('Z'));
    try expect(!isLetter('1'));
    try expect(!isLetter('-'));
    try expect(!isLetter('\''));
    try expect(isLetter('è'));
    try expect(!isLetter('×'));
    try expect(!isLetter(0x00AD));
    try expect(isLetter(0x0301));
    try expect(!isLetter('’'));
    try expect(isLetter('я'));
    try expect(isLetter('中'));
    try expect(!isLetter(0xFFFF));
    try expect(!isLetter(0x1F600));
}

test "the bounds rise" {
    for (bounds[0 .. bounds.len - 1], bounds[1..]) |a, b| try std.testing.expect(a < b);
}
