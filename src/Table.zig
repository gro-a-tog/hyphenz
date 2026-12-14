//! One language's hyphenation patterns, compiled.
//!
//! A table is constant bytes that are searched where they lie, in the binary
//! or in a file the program maps. It holds the patterns and the exceptions
//! of a language as one automaton whose states share their common tails,
//! packed so that a step is one load and one comparison. `docs/format.md`
//! describes the bytes.
//!
//! Modelled on `std.unicode.Utf8View`, which also wraps bytes that are
//! checked once, by `init`, at compile time by `initComptime`, or not at all
//! by `initUnchecked`, and hands out an iterator over them.

const std = @import("std");
const assert = std.lang.assert;

const isLetter = @import("letters.zig").isLetter;

const Table = @This();

/// Each slot of the automaton, `slot_width` bytes wide and little-endian,
/// followed by padding that lets the last one be read as four bytes.
slots: []const u8,
/// The levels that reaching a state gives, as records of a head byte and up
/// to eight levels, followed by eight bytes of padding.
ops: []const u8,
/// The class of each character that an interval covers.
classes: []const u8,
/// Runs of characters, each eight bytes: the first character, how many
/// follow it, and where their classes start in `classes`.
intervals: []const u8,
/// The base of the state every match starts from.
root: u32,
slot_width: SlotWidth,
/// How many low bits of a slot hold the class it is for.
class_bits: u5,
/// Whether a class takes two bytes in `classes`.
has_wide_classes: bool,
/// The class that stands for either end of a word, TeX's `.`.
edge: Class,
/// The fewest letters TeX leaves before a break in this language.
min_before: u8,
/// The fewest letters TeX leaves after a break in this language.
min_after: u8,
/// The letters of the longest pattern, counting the ends of the word.
max_pattern: u8,

/// A letter of the language's alphabet. Zero is every character that is no
/// letter at all, and `other` every letter of another alphabet.
pub const Class = u16;

/// The class of a letter that the language's patterns do not have. It
/// stays a part of its word, and no pattern matches it, since no slot of a
/// table is for it.
pub const other: Class = 1;

pub const SlotWidth = enum(u8) { two = 2, three = 3, four = 4 };

/// What a compiled table starts with. The fourth byte is the version of the
/// format.
pub const magic = "hyz\x01";
pub const header_len = 32;
pub const interval_len = 8;
/// A word edge or a letter in each place, so 62 letters between two edges.
pub const window_len = 64;
/// The most letters one search takes. A longer run of letters is searched
/// in several windows that overlap.
pub const letters_max = window_len - 2;
/// A window must move on by a letter or more, and it moves on by
/// `letters_max` less the overlap, which is two patterns less a letter.
pub const max_pattern_max = 31;
/// How far past the start of a match a record of levels may write.
pub const op_reach_max = 64;
/// The level of a place where an exception forbids a break. TeX's patterns
/// stop at 9.
pub const exception_level_even = 10;
/// The level of a place where an exception allows a break.
pub const exception_level_odd = 11;

const ops_padding = 8;
const levels_len = window_len + op_reach_max + ops_padding;
const Levels = @Vector(8, u8);

/// `level_masks[n]` keeps the first `n` levels of the eight a record is read
/// as.
const level_masks: [9][8]u8 = blk: {
    var masks: [9][8]u8 = @splat(@splat(0));
    for (&masks, 0..) |*mask, n| {
        for (mask[0..n]) |*byte| byte.* = 0xff;
    }
    break :blk masks;
};

pub const InitError = error{
    /// The bytes are no table of this version of the format, or they are
    /// damaged.
    InvalidTable,
};

/// Checks every part of the table, so that no word can make a search read
/// or write out of bounds. It reads each byte once.
pub fn init(bytes: []const u8) InitError!Table {
    const table = try parse(bytes);
    try table.validate();
    return table;
}

/// Trusts `bytes` to be a table that this library's compiler wrote, and
/// checks the header alone. A table that is not reads out of bounds.
pub fn initUnchecked(bytes: []const u8) Table {
    return parse(bytes) catch unreachable;
}

/// For a table the build made, which the tests of this library check.
pub inline fn initComptime(comptime bytes: []const u8) Table {
    return comptime parse(bytes) catch @compileError("not a hyphenation table of this version");
}

fn parse(bytes: []const u8) InitError!Table {
    if (bytes.len < header_len) return error.InvalidTable;
    if (!std.mem.eql(u8, bytes[0..magic.len], magic)) return error.InvalidTable;
    const slot_width = std.enums.fromInt(SlotWidth, bytes[7]) orelse return error.InvalidTable;
    const class_bits = bytes[8];
    const class_bytes = bytes[9];
    const intervals_count: usize = std.mem.readInt(u16, bytes[10..12], .little);
    const slots_count: usize = std.mem.readInt(u32, bytes[12..16], .little);
    const root = std.mem.readInt(u32, bytes[16..20], .little);
    const ops_len: usize = std.mem.readInt(u32, bytes[20..24], .little);
    const classes_count: usize = std.mem.readInt(u32, bytes[24..28], .little);
    const edge = std.mem.readInt(u16, bytes[28..30], .little);

    if (class_bytes != 1 and class_bytes != 2) return error.InvalidTable;
    const slot_bits = 8 * @as(usize, @backingInt(slot_width));
    // A slot holds its class, two flags and a base or an offset.
    if (class_bits == 0 or class_bits > 16 or class_bits + 3 > slot_bits) return error.InvalidTable;

    const intervals_len = intervals_count * interval_len;
    const classes_len = classes_count * class_bytes;
    const slots_len = slots_count * @backingInt(slot_width) + (4 - @backingInt(slot_width));
    const total = header_len + intervals_len + classes_len + slots_len + ops_len + ops_padding;
    if (bytes.len != total) return error.InvalidTable;

    var rest: []const u8 = bytes[header_len..];
    const intervals = rest[0..intervals_len];
    rest = rest[intervals_len..];
    const classes = rest[0..classes_len];
    rest = rest[classes_len..];
    const slots = rest[0..slots_len];
    rest = rest[slots_len..];
    return .{
        .slots = slots,
        .ops = rest,
        .classes = classes,
        .intervals = intervals,
        .root = root,
        .slot_width = slot_width,
        .class_bits = @intCast(class_bits),
        .has_wide_classes = class_bytes == 2,
        .edge = edge,
        .min_before = bytes[4],
        .min_after = bytes[5],
        .max_pattern = bytes[6],
    };
}

fn validate(table: *const Table) InitError!void {
    if (table.max_pattern == 0 or table.max_pattern > max_pattern_max) return error.InvalidTable;

    // No class is all ones, which marks a slot that belongs to no letter.
    const class_mask = table.classMask();
    var class_max: u32 = table.edge;
    if (table.edge <= other) return error.InvalidTable;
    for (0..table.classCount()) |index| class_max = @max(class_max, table.classAt(index));
    if (class_max >= class_mask) return error.InvalidTable;

    var at: usize = 0;
    while (at < table.intervals.len) : (at += interval_len) {
        const interval = table.intervalAt(at);
        if (@as(usize, interval.offset) + interval.len > table.classCount()) return error.InvalidTable;
    }

    switch (table.slot_width) {
        inline else => |width| {
            const count = table.slotCount();
            if (@as(usize, table.root) + class_max >= count) return error.InvalidTable;
            for (0..count) |index| {
                const slot = table.slotAt(@backingInt(width), index);
                const class = slot & class_mask;
                // A word ends at zero, and no pattern has a letter of
                // another alphabet.
                if (class == 0 or class == other) return error.InvalidTable;
                if (class == class_mask) continue;
                const rest = slot >> table.class_bits;
                const payload = rest >> 2;
                if (rest & flag_leaf != 0) {
                    if (rest & flag_op != 0) return error.InvalidTable;
                    try table.validateOp(payload);
                } else {
                    // Every class may be looked up from every base.
                    if (@as(usize, payload) + class_max >= count) return error.InvalidTable;
                    if (rest & flag_op != 0) {
                        const holder = table.slotAt(@backingInt(width), payload);
                        if (holder & class_mask != class_mask) return error.InvalidTable;
                        try table.validateOp(holder >> table.class_bits);
                    }
                }
            }
        },
    }
}

fn validateOp(table: *const Table, offset: u32) InitError!void {
    const ops_len = table.ops.len - ops_padding;
    var at: usize = 0;
    var index: usize = offset;
    while (true) {
        if (index >= ops_len) return error.InvalidTable;
        const head = table.ops[index];
        const count: usize = (head & op_count_mask) + 1;
        at += head >> op_skip_shift;
        if (at + count > op_reach_max) return error.InvalidTable;
        if (index + 1 + count > ops_len) return error.InvalidTable;
        if (head & op_more == 0) return;
        at += count;
        index += 1 + count;
    }
}

pub const Options = struct {
    /// The fewest letters a break leaves before it, counted from the start
    /// of the run of letters it is in. Null takes the language's own, which
    /// is TeX's `\lefthyphenmin`. CSS's `hyphenate-limit-chars` sets it.
    min_before: ?u8 = null,
    /// The fewest letters a break leaves after it, up to the end of its run
    /// of letters. Null takes the language's own, TeX's `\righthyphenmin`.
    min_after: ?u8 = null,
    /// A run of fewer letters than this gets no break.
    min_letters: u8 = 0,
};

/// Returns an iterator over the places where `word` may break, each the
/// byte offset of the letter a break stands before, in rising order.
///
/// A capital breaks as its small letter does. A character that is no
/// letter, such as a digit, ends a run of letters, and each run breaks as a
/// word of its own. A letter that the language's patterns do not have stays
/// in its run, as it does for TeX, and no pattern matches it. Bytes that
/// are no UTF-8 are no letters.
pub fn hyphenate(table: *const Table, word: []const u8, options: Options) Iterator {
    return .{
        .table = table,
        .word = word,
        .min_before = @max(1, options.min_before orelse table.min_before),
        .min_after = @max(1, options.min_after orelse table.min_after),
        .min_letters = options.min_letters,
        .index = 0,
        .origin = 0,
        .pending = 0,
        .starts = undefined,
        .run_first = 0,
        .run_len = 0,
    };
}

pub const Iterator = struct {
    table: *const Table,
    word: []const u8,
    min_before: u8,
    min_after: u8,
    min_letters: u8,
    /// Where the next window starts.
    index: usize,
    /// Where the window that `pending` and `starts` describe starts.
    origin: usize,
    /// One bit for each letter of the window that a break may stand before
    /// and that `next` has not returned.
    pending: u64,
    /// Where each letter of the window starts, in bytes after `origin`.
    /// A letter is three bytes at most, so the last starts before 186.
    starts: [letters_max]u8,
    /// How many letters of the run lie before the window, when the run
    /// takes more than one window.
    run_first: usize,
    /// The letters of the run, or zero for a run that fits one window.
    run_len: usize,

    /// Returns the byte offset of the next place the word may break, or
    /// null when there is none left.
    pub fn next(it: *Iterator) ?usize {
        while (it.pending == 0) {
            if (!it.search()) return null;
        }
        const letter = @ctz(it.pending);
        it.pending &= it.pending - 1;
        return it.origin + it.starts[letter];
    }

    /// Starts again from the first break of the word.
    pub fn reset(it: *Iterator) void {
        it.index = 0;
        it.pending = 0;
        it.run_first = 0;
        it.run_len = 0;
    }

    /// Searches the next window of letters and returns whether there was
    /// one.
    fn search(it: *Iterator) bool {
        const table = it.table;
        const word = it.word;
        var index = it.index;
        const first = it.run_first;
        var run_len = it.run_len;

        if (run_len == 0) {
            while (true) {
                if (index >= word.len) {
                    it.index = index;
                    return false;
                }
                const decoded = table.decode(word[index..]);
                if (decoded.class != 0) break;
                index += decoded.len;
            }
        }
        it.origin = index;

        // The window with an edge or nothing before it, the same after it,
        // and a zero that stops every match.
        var classes: [window_len + 1]Class = undefined;
        var count: usize = 0;
        while (count < letters_max and index < word.len) {
            const decoded = table.decode(word[index..]);
            if (decoded.class == 0) break;
            classes[count + 1] = decoded.class;
            it.starts[count] = @intCast(index - it.origin);
            count += 1;
            index += decoded.len;
        }

        // Where the run of letters ends, when this window starts it.
        var run_end = index;
        if (run_len == 0 and count == letters_max) {
            var more: usize = 0;
            while (run_end < word.len) {
                const decoded = table.decode(word[run_end..]);
                if (decoded.class == 0) break;
                more += 1;
                run_end += decoded.len;
            }
            if (more != 0) run_len = count + more;
        }
        const letters = if (run_len != 0) run_len else count;
        const is_last = first + count == letters;

        // Most words of a text are too short to break anywhere, and they
        // are not searched. Only the first window of a run comes here, since
        // every window of a run has the same answer.
        if (letters < it.min_letters or letters < @as(usize, it.min_before) + it.min_after) {
            it.pending = 0;
            it.index = run_end;
            return true;
        }

        classes[0] = if (first == 0) table.edge else 0;
        classes[count + 1] = if (is_last) table.edge else 0;
        classes[count + 2] = 0;

        var levels: [levels_len]u8 = @splat(0);
        switch (table.slot_width) {
            inline else => |width| table.match(@backingInt(width), &classes, count + 2, &levels),
        }

        // A break before the letter `q` of the window is the odd level
        // between the places `q` and `q + 1`, which hold that letter's
        // neighbor and the letter, since the edge takes place 0.
        const odd: @Vector(window_len, u8) = @splat(1);
        const found: u64 = @bitCast((@as(@Vector(window_len, u8), levels[0..window_len].*) & odd) == odd);
        var breaks = found >> 1;

        // A pattern reaches `max_pattern` letters to each side, so a window
        // that does not hold an end of its run knows the levels only that
        // far from its own end.
        const reach = table.max_pattern;
        const low = @max(it.min_before, if (first == 0) 1 else first + reach);
        const high_of_window = if (is_last) letters - 1 else first + count - reach;
        if (low > high_of_window or low > letters - it.min_after) {
            breaks = 0;
        } else {
            const high = @min(high_of_window, letters - it.min_after);
            const ones: u64 = std.math.maxInt(u64);
            breaks &= ones << @intCast(low - first);
            breaks &= ones >> @intCast(63 - (high - first));
        }
        it.pending = breaks;

        if (is_last) {
            it.index = index;
            it.run_first = 0;
            it.run_len = 0;
        } else {
            const step = letters_max - (2 * @as(usize, reach) - 1);
            it.index = it.origin + it.starts[step];
            it.run_first = first + step;
            it.run_len = run_len;
        }
        return true;
    }
};

const flag_leaf = 1;
const flag_op = 2;
const op_count_mask = 7;
const op_more = 8;
const op_skip_shift = 4;

/// Gives every level of every pattern that matches in `classes[0..len]` to
/// `levels`, whose place `g` is the level between the classes `g - 1` and
/// `g`. `classes[len]` is zero.
fn match(
    table: *const Table,
    comptime width: comptime_int,
    classes: *const [window_len + 1]Class,
    len: usize,
    levels: *[levels_len]u8,
) void {
    // Copies, so that a store to `levels`, which may be any byte for all
    // the compiler knows, makes it load no field of the table again.
    const slots = table.slots;
    const ops = table.ops;
    const root: usize = table.root;
    const class_mask = table.classMask();
    const class_bits = table.class_bits;
    for (0..len) |start| {
        var base = root;
        var index = start;
        while (true) {
            const class = classes[index];
            const slot = slotIn(slots, width, base + class);
            if (slot & class_mask != class) break;
            const rest = slot >> class_bits;
            if (rest & flag_leaf != 0) {
                apply(ops, rest >> 2, levels[start..]);
                break;
            }
            base = rest >> 2;
            if (rest & flag_op != 0) {
                apply(ops, slotIn(slots, width, base) >> class_bits, levels[start..]);
            }
            index += 1;
        }
    }
}

/// Raises the levels after the start of a match to those of the record at
/// `offset` and of the records chained to it.
inline fn apply(ops: []const u8, offset: u32, levels: []u8) void {
    var at: usize = 0;
    var index: usize = offset;
    while (true) {
        const head = ops[index];
        const count: usize = (head & op_count_mask) + 1;
        at += head >> op_skip_shift;
        const mask: Levels = level_masks[count];
        const wanted = @as(Levels, ops[index + 1 ..][0..8].*) & mask;
        const have: Levels = levels[at..][0..8].*;
        levels[at..][0..8].* = @max(have, wanted);
        if (head & op_more == 0) return;
        at += count;
        index += 1 + count;
    }
}

inline fn classMask(table: *const Table) u32 {
    return (@as(u32, 1) << table.class_bits) - 1;
}

inline fn slotAt(table: *const Table, comptime width: comptime_int, index: usize) u32 {
    return slotIn(table.slots, width, index);
}

inline fn slotIn(slots: []const u8, comptime width: comptime_int, index: usize) u32 {
    const bytes = slots[index * width ..];
    return switch (width) {
        2 => std.mem.readInt(u16, bytes[0..2], .little),
        3 => std.mem.readInt(u32, bytes[0..4], .little) & 0xff_ffff,
        4 => std.mem.readInt(u32, bytes[0..4], .little),
        else => comptime unreachable,
    };
}

fn slotCount(table: *const Table) usize {
    const width: usize = @backingInt(table.slot_width);
    return (table.slots.len - (4 - width)) / width;
}

fn classCount(table: *const Table) usize {
    return if (table.has_wide_classes) table.classes.len / 2 else table.classes.len;
}

inline fn classAt(table: *const Table, index: usize) Class {
    return if (table.has_wide_classes)
        std.mem.readInt(u16, table.classes[index * 2 ..][0..2], .little)
    else
        table.classes[index];
}

const Interval = struct { first: u32, len: u16, offset: u16 };

inline fn intervalAt(table: *const Table, at: usize) Interval {
    const record = std.mem.readInt(u64, table.intervals[at..][0..interval_len], .little);
    return .{
        .first = @truncate(record),
        .len = @truncate(record >> 32),
        .offset = @truncate(record >> 48),
    };
}

/// Returns the class of a character: zero when it is no letter, and
/// `other` when it is a letter that the language's patterns do not have.
pub fn classOf(table: *const Table, character: u21) Class {
    return table.classOfScalar(character);
}

inline fn classOfScalar(table: *const Table, character: u32) Class {
    var at: usize = 0;
    while (at < table.intervals.len) : (at += interval_len) {
        const interval = table.intervalAt(at);
        const index = character -% interval.first;
        if (index < interval.len) return table.classAt(interval.offset + index);
    }
    return classOfStranger(character);
}

/// The class of a character that no interval of the table covers. Kept out
/// of line, since a word of the language never comes here.
noinline fn classOfStranger(character: u32) Class {
    @branchHint(.cold);
    return if (isLetter(@intCast(character))) other else 0;
}

const Decoded = struct { class: Class, len: usize };

/// Reads the character that `bytes` starts with. A byte that starts no
/// well-formed character is a character of its own and no letter.
inline fn decode(table: *const Table, bytes: []const u8) Decoded {
    const lead = bytes[0];
    if (lead < 0x80) return .{ .class = table.classOfScalar(lead), .len = 1 };
    // 0xC0 and 0xC1 would start a character that one byte holds.
    if (lead < 0xc2) return .{ .class = 0, .len = 1 };
    if (lead < 0xe0) {
        if (bytes.len < 2 or !isContinuation(bytes[1])) return .{ .class = 0, .len = 1 };
        const character = (@as(u32, lead & 0x1f) << 6) | (bytes[1] & 0x3f);
        return .{ .class = table.classOfScalar(character), .len = 2 };
    }
    if (lead < 0xf0) {
        if (bytes.len < 3 or !isContinuation(bytes[1]) or !isContinuation(bytes[2])) return .{ .class = 0, .len = 1 };
        const character = (@as(u32, lead & 0x0f) << 12) | (@as(u32, bytes[1] & 0x3f) << 6) | (bytes[2] & 0x3f);
        // Under 0x800 two bytes hold the character, and a letter has one
        // spelling.
        if (character < 0x800) return .{ .class = 0, .len = 3 };
        return .{ .class = table.classOfScalar(character), .len = 3 };
    }
    // No language of the collection has a letter outside the Basic
    // Multilingual Plane, and `starts` counts on three bytes at most.
    if (lead < 0xf5 and bytes.len >= 4 and isContinuation(bytes[1]) and isContinuation(bytes[2]) and isContinuation(bytes[3])) {
        return .{ .class = 0, .len = 4 };
    }
    return .{ .class = 0, .len = 1 };
}

inline fn isContinuation(byte: u8) bool {
    return byte & 0xc0 == 0x80;
}
