//! Liang's algorithm as his thesis states it, for the tests: every part of
//! a word is looked up among the patterns, each place takes the highest
//! level any of them gives it, and the word may break where that level is
//! odd. A word in the exception dictionary breaks as the dictionary says
//! and the patterns are not asked.
//!
//! It shares no code with `Table` and none with the compiler but the table
//! of capitals and the test for a letter, and it is slow: it allocates, and
//! it looks up every part of every word.
//!
//! Modelled on `std.hash_map`, whose `String` maps hold the two
//! dictionaries, and on `std.zig.Ast.parse` for how it takes its source.

const std = @import("std");
const Allocator = std.mem.Allocator;

const case = @import("compiler/case.zig");
const compiler = @import("compiler.zig");
const isLetter = @import("letters.zig").isLetter;
const Table = @import("Table.zig");

const Reference = @This();

/// From the letters of a pattern, with `.` for an end of the word, to the
/// level before each letter and after the last.
patterns: std.hash_map.String([]u8),
/// From the letters of a word to whether it may break before each letter.
exceptions: std.hash_map.String([]const bool),
alphabet: std.hash_map.Auto(u32, void),
/// The letters of the longest pattern. No longer part of a word can be one,
/// so none is looked up.
longest: usize,
min_before: u8,
min_after: u8,
has_dotless_i: bool,

pub fn init(arena: Allocator, source: compiler.Source) !Reference {
    var reference: Reference = .{
        .patterns = .empty,
        .exceptions = .empty,
        .alphabet = .empty,
        .longest = 0,
        .min_before = source.min_before,
        .min_after = source.min_after,
        .has_dotless_i = source.has_dotless_i,
    };

    var lines = std.mem.tokenizeAny(u8, source.patterns, "\r\n");
    while (lines.next()) |line| {
        var letters: std.ArrayList(u32) = .empty;
        var levels: std.ArrayList(u8) = .empty;
        try levels.append(arena, 0);
        var characters = (try std.unicode.Utf8View.init(line)).iterator();
        while (characters.nextCodepoint()) |character| {
            if (character >= '0' and character <= '9') {
                levels.items[levels.items.len - 1] = @intCast(character - '0');
                continue;
            }
            const letter = lower(character);
            if (letter != '.') try reference.alphabet.put(arena, letter, {});
            try letters.append(arena, letter);
            try levels.append(arena, 0);
        }
        reference.longest = @max(reference.longest, letters.items.len);
        const gop = try reference.patterns.getOrPut(arena, std.mem.sliceAsBytes(letters.items));
        if (gop.found_existing) {
            for (gop.value_ptr.*, levels.items) |*have, level| have.* = @max(have.*, level);
        } else gop.value_ptr.* = levels.items;
    }

    lines = std.mem.tokenizeAny(u8, source.exceptions, "\r\n");
    while (lines.next()) |line| {
        var letters: std.ArrayList(u32) = .empty;
        var may_break: std.ArrayList(bool) = .empty;
        var after_hyphen = false;
        var characters = (try std.unicode.Utf8View.init(line)).iterator();
        while (characters.nextCodepoint()) |character| {
            if (character == '-') {
                after_hyphen = letters.items.len != 0;
                continue;
            }
            const letter = lower(character);
            try reference.alphabet.put(arena, letter, {});
            try letters.append(arena, letter);
            try may_break.append(arena, after_hyphen);
            after_hyphen = false;
        }
        const gop = try reference.exceptions.getOrPut(arena, std.mem.sliceAsBytes(letters.items));
        if (gop.found_existing) {
            const merged = try arena.dupe(bool, gop.value_ptr.*);
            for (merged, may_break.items) |*have, other| have.* = have.* or other;
            gop.value_ptr.* = merged;
        } else gop.value_ptr.* = may_break.items;
    }
    return reference;
}

/// Appends the byte offset of each place where `word`, which is UTF-8, may
/// break.
pub fn hyphenate(
    reference: *const Reference,
    arena: Allocator,
    word: []const u8,
    options: Table.Options,
    breaks: *std.ArrayList(usize),
) !void {
    const min_before = @max(1, options.min_before orelse reference.min_before);
    const min_after = @max(1, options.min_after orelse reference.min_after);

    var letters: std.ArrayList(u32) = .empty;
    var offsets: std.ArrayList(usize) = .empty;
    var characters = (try std.unicode.Utf8View.init(word)).iterator();
    while (true) {
        const offset = characters.i;
        const character = characters.nextCodepoint();
        const letter = if (character) |c| reference.letterOf(c) else null;
        if (letter) |l| {
            try letters.append(arena, l);
            try offsets.append(arena, offset);
            continue;
        }
        // The run of letters before this character is a word.
        const count = letters.items.len;
        if (count != 0 and count >= options.min_letters) {
            const may_break = try reference.breaksOf(arena, letters.items);
            for (1..count) |before| {
                if (may_break[before] and before >= min_before and count - before >= min_after) {
                    try breaks.append(arena, offsets.items[before]);
                }
            }
        }
        letters.clearRetainingCapacity();
        offsets.clearRetainingCapacity();
        if (character == null) return;
    }
}

/// Returns whether the word of these letters may break before each of
/// them.
fn breaksOf(reference: *const Reference, arena: Allocator, letters: []const u32) ![]const bool {
    if (reference.exceptions.get(std.mem.sliceAsBytes(letters))) |may_break| return may_break;

    const dotted = try arena.alloc(u32, letters.len + 2);
    dotted[0] = '.';
    @memcpy(dotted[1..][0..letters.len], letters);
    dotted[letters.len + 1] = '.';
    const levels = try arena.alloc(u8, dotted.len + 1);
    @memset(levels, 0);
    for (0..dotted.len) |start| {
        for (start + 1..@min(dotted.len, start + reference.longest) + 1) |end| {
            const of_pattern = reference.patterns.get(std.mem.sliceAsBytes(dotted[start..end])) orelse continue;
            for (levels[start..][0..of_pattern.len], of_pattern) |*have, level| have.* = @max(have.*, level);
        }
    }
    // The level before the letter `before` of the word stands one further
    // on, behind the end of the word that the patterns see as `.`.
    const may_break = try arena.alloc(bool, letters.len);
    for (may_break, 0..) |*one, before| one.* = levels[before + 1] % 2 == 1;
    return may_break;
}

/// A letter that no pattern has. It is no character, so no pattern can
/// hold it.
const stranger: u32 = std.math.maxInt(u32);

/// Returns the letter of the language that a character is, `stranger` for a
/// letter of another alphabet, or null for what is no letter.
fn letterOf(reference: *const Reference, character: u21) ?u32 {
    if (reference.alphabet.contains(character)) return character;
    const small: u32 = if (reference.has_dotless_i and character == 'I') 'ı' else lower(character);
    if (small != character and reference.alphabet.contains(small)) return small;
    return if (isLetter(character)) stranger else null;
}

fn lower(character: u21) u21 {
    const index = std.sort.binarySearch(case.Pair, &case.pairs, character, struct {
        fn order(wanted: u21, pair: case.Pair) std.math.Order {
            return std.math.order(wanted, pair.upper);
        }
    }.order) orelse return character;
    return case.pairs[index].lower;
}

/// Returns a capital of a letter, or the letter where it has none.
pub fn upper(character: u21) u21 {
    for (case.pairs) |pair| {
        if (pair.lower == character) return pair.upper;
    }
    return character;
}
