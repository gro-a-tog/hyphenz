//! Turns a language's patterns and exceptions, as the hyph-utf8 collection
//! of TeX keeps them, into the bytes of a `Table`.
//!
//! The build runs this for each language a program asks for, so that a
//! running program finds its tables ready. `docs/format.md` says what the
//! bytes are and why.
//!
//! Modelled on `std.zig.Ast.parse`, which also takes an allocator and a
//! source text and returns what it made of it, owned by the caller.

const std = @import("std");
const Allocator = std.mem.Allocator;
const assert = std.lang.assert;

const Table = @import("Table.zig");
const Class = Table.Class;
const case = @import("compiler/case.zig");
const isLetter = @import("letters.zig").isLetter;

pub const Source = struct {
    /// A pattern on each line, as in a `.pat.txt` file of hyph-utf8: letters
    /// with a digit wherever a level is not zero, and `.` for an end of the
    /// word.
    patterns: []const u8,
    /// A word on each line with `-` wherever it may break, as in a
    /// `.hyp.txt` file. Such a word breaks there and nowhere else.
    exceptions: []const u8 = "",
    /// The fewest letters TeX leaves before a break, `\lefthyphenmin`.
    min_before: u8,
    /// The fewest letters TeX leaves after a break, `\righthyphenmin`.
    min_after: u8,
    /// Whether the small letter of `I` is the dotless `ı`, as in Turkish,
    /// and not `i`.
    has_dotless_i: bool = false,
};

pub const Error = error{
    /// A line is no UTF-8, or it holds a character that no pattern can.
    InvalidPattern,
    /// A pattern has more letters than a window of `Table` can overlap by.
    PatternTooLong,
    /// An exception has more letters than one window of `Table` holds.
    ExceptionTooLong,
    /// The language has more letters, or its patterns more states, than a
    /// slot of four bytes can name.
    TableTooLarge,
} || Allocator.Error;

/// Returns the bytes of the table, which the caller frees with `gpa`.
pub fn compile(gpa: Allocator, source: Source) Error![]u8 {
    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();

    var words: Words = .empty;
    var max_pattern: usize = 1;
    var lines = std.mem.tokenizeAny(u8, source.patterns, "\r\n");
    while (lines.next()) |line| {
        const word = try parsePattern(arena, std.mem.trim(u8, line, " \t")) orelse continue;
        max_pattern = @max(max_pattern, word.letters.len);
        try words.add(arena, word);
    }
    if (max_pattern > Table.max_pattern_max) return error.PatternTooLong;
    lines = std.mem.tokenizeAny(u8, source.exceptions, "\r\n");
    while (lines.next()) |line| {
        const word = try parseException(arena, std.mem.trim(u8, line, " \t")) orelse continue;
        try words.add(arena, word);
    }

    const alphabet = try Alphabet.init(arena, words.list.items);
    const trie = try Trie.init(arena, words.list.items, &alphabet);
    const automaton = try Automaton.init(arena, &trie);
    const packed_slots = try Packing.init(arena, &automaton, alphabet.edge());
    const mapping = try Mapping.init(arena, &alphabet, source.has_dotless_i);

    const class_max = alphabet.edge();
    const class_bits = std.math.log2_int_ceil(u32, @as(u32, class_max) + 2);
    const class_bytes: usize = if (class_max > std.math.maxInt(u8)) 2 else 1;
    const width = packed_slots.width(class_bits) orelse return error.TableTooLarge;
    if (mapping.intervals.len > std.math.maxInt(u16)) return error.TableTooLarge;

    var bytes: std.ArrayList(u8) = .empty;
    errdefer bytes.deinit(gpa);
    try bytes.appendSlice(gpa, Table.magic);
    try bytes.appendSlice(gpa, &.{ source.min_before, source.min_after, @intCast(max_pattern), width });
    try bytes.appendSlice(gpa, &.{ class_bits, @intCast(class_bytes) });
    try appendInt(gpa, &bytes, u16, @intCast(mapping.intervals.len));
    try appendInt(gpa, &bytes, u32, @intCast(packed_slots.slots.len));
    try appendInt(gpa, &bytes, u32, packed_slots.root);
    try appendInt(gpa, &bytes, u32, @intCast(automaton.ops.items.len));
    try appendInt(gpa, &bytes, u32, @intCast(mapping.classes.len));
    try appendInt(gpa, &bytes, u16, class_max);
    try appendInt(gpa, &bytes, u16, 0);
    assert(bytes.items.len == Table.header_len);

    for (mapping.intervals) |interval| {
        try appendInt(gpa, &bytes, u32, interval.first);
        try appendInt(gpa, &bytes, u16, interval.len);
        try appendInt(gpa, &bytes, u16, interval.offset);
    }
    for (mapping.classes) |class| {
        if (class_bytes == 2) try appendInt(gpa, &bytes, u16, class) else try bytes.append(gpa, @intCast(class));
    }
    const class_mask = (@as(u32, 1) << @intCast(class_bits)) - 1;
    for (packed_slots.slots) |slot| {
        const value: u32 = switch (slot) {
            .empty => std.math.maxInt(u32),
            .holder => |offset| class_mask | (offset << @intCast(class_bits)),
            .edge => |edge| edge.class | (((edge.payload << 2) | edge.flags) << @intCast(class_bits)),
        };
        var buffer: [4]u8 = undefined;
        std.mem.writeInt(u32, &buffer, value, .little);
        try bytes.appendSlice(gpa, buffer[0..width]);
    }
    try bytes.appendNTimes(gpa, 0, 4 - @as(usize, width));
    try bytes.appendSlice(gpa, automaton.ops.items);
    try bytes.appendNTimes(gpa, 0, 8);
    return bytes.toOwnedSlice(gpa);
}

fn appendInt(gpa: Allocator, bytes: *std.ArrayList(u8), comptime T: type, value: T) Allocator.Error!void {
    var buffer: [@sizeOf(T)]u8 = undefined;
    std.mem.writeInt(T, &buffer, value, .little);
    try bytes.appendSlice(gpa, &buffer);
}

/// A character of a pattern. It is as wide as a character is in memory, so
/// that the letters of a word are also the bytes of a key.
const Letter = u32;

/// The letter that stands for an end of the word in a pattern.
const edge_mark = '.';

/// A pattern or an exception: its letters, small, and the level before
/// each letter and after the last.
const Word = struct {
    letters: []const Letter,
    levels: []u8,
};

const Words = struct {
    list: std.ArrayList(Word),
    /// The index in `list` of the word with these letters.
    by_letters: std.hash_map.String(usize),

    const empty: Words = .{ .list = .empty, .by_letters = .empty };

    /// Two words of the same letters become one that holds the higher level
    /// in each place, as both would give it.
    fn add(words: *Words, arena: Allocator, word: Word) Allocator.Error!void {
        const gop = try words.by_letters.getOrPut(arena, std.mem.sliceAsBytes(word.letters));
        if (gop.found_existing) {
            for (words.list.items[gop.value_ptr.*].levels, word.levels) |*have, level| have.* = @max(have.*, level);
            return;
        }
        gop.value_ptr.* = words.list.items.len;
        try words.list.append(arena, word);
    }
};

fn parsePattern(arena: Allocator, line: []const u8) Error!?Word {
    if (line.len == 0) return null;
    var letters: std.ArrayList(Letter) = .empty;
    var levels: std.ArrayList(u8) = .empty;
    try levels.append(arena, 0);
    var characters = (std.unicode.Utf8View.init(line) catch return error.InvalidPattern).iterator();
    while (characters.nextCodepoint()) |character| {
        switch (character) {
            '0'...'9' => levels.items[levels.items.len - 1] = @intCast(character - '0'),
            ' ', '\t' => return error.InvalidPattern,
            else => {
                try letters.append(arena, toLower(character));
                try levels.append(arena, 0);
            },
        }
    }
    if (letters.items.len == 0) return error.InvalidPattern;
    return .{ .letters = letters.items, .levels = levels.items };
}

fn parseException(arena: Allocator, line: []const u8) Error!?Word {
    if (line.len == 0) return null;
    var letters: std.ArrayList(Letter) = .empty;
    var levels: std.ArrayList(u8) = .empty;
    // Nothing breaks before the first letter or after the last, so the
    // levels around the two ends stay zero.
    try letters.append(arena, edge_mark);
    try levels.appendSlice(arena, &.{ 0, 0 });
    var characters = (std.unicode.Utf8View.init(line) catch return error.InvalidPattern).iterator();
    while (characters.nextCodepoint()) |character| {
        switch (character) {
            '-' => if (letters.items.len > 1) {
                levels.items[levels.items.len - 1] = Table.exception_level_odd;
            },
            ' ', '\t', edge_mark => return error.InvalidPattern,
            else => {
                try letters.append(arena, toLower(character));
                try levels.append(arena, Table.exception_level_even);
            },
        }
    }
    const count = letters.items.len - 1;
    if (count == 0) return error.InvalidPattern;
    if (count > Table.letters_max) return error.ExceptionTooLong;
    levels.items[levels.items.len - 1] = 0;
    try letters.append(arena, edge_mark);
    try levels.append(arena, 0);
    return .{ .letters = letters.items, .levels = levels.items };
}

fn toLower(character: Letter) Letter {
    const index = std.sort.binarySearch(case.Pair, &case.pairs, character, struct {
        fn order(wanted: Letter, pair: case.Pair) std.math.Order {
            return std.math.order(wanted, pair.upper);
        }
    }.order) orelse return character;
    return case.pairs[index].lower;
}

/// The letters of the language in the order of their characters, each with
/// its class. The classes start at `first_class`, since zero is no letter
/// and `Table.other` a letter of another alphabet.
const Alphabet = struct {
    letters: []const Letter,
    /// How often each letter stands in the patterns.
    counts: []const u32,
    /// The class of each letter. The letter the patterns use most has the
    /// lowest: the states of the automaton then have their edges near their
    /// bases, and fit into each other's gaps where an alphabet in the order
    /// of its characters leaves stripes that nothing fills.
    classes: []const Class,

    const first_class = Table.other + 1;

    fn init(arena: Allocator, words: []const Word) Error!Alphabet {
        var counts: std.hash_map.Auto(Letter, u32) = .empty;
        for (words) |word| {
            for (word.letters) |letter| {
                if (letter == edge_mark) continue;
                const gop = try counts.getOrPut(arena, letter);
                if (!gop.found_existing) gop.value_ptr.* = 0;
                gop.value_ptr.* += 1;
            }
        }
        const letters = try arena.alloc(Letter, counts.count());
        var keys = counts.keyIterator();
        for (letters) |*letter| letter.* = keys.next().?.*;
        std.mem.sort(Letter, letters, {}, std.sort.asc(Letter));
        const sorted_counts = try arena.alloc(u32, letters.len);
        for (sorted_counts, letters) |*count, letter| count.* = counts.get(letter).?;
        // One class more for the end of a word, and all ones in a slot is
        // no class.
        if (letters.len + first_class + 1 > std.math.maxInt(Class)) return error.TableTooLarge;

        const by_count = try arena.alloc(u32, letters.len);
        for (by_count, 0..) |*index, at| index.* = @intCast(at);
        std.mem.sort(u32, by_count, sorted_counts, struct {
            fn lessThan(all: []const u32, a: u32, b: u32) bool {
                if (all[a] != all[b]) return all[a] > all[b];
                return a < b;
            }
        }.lessThan);
        const classes = try arena.alloc(Class, letters.len);
        for (by_count, first_class..) |index, class| classes[index] = @intCast(class);
        return .{ .letters = letters, .counts = sorted_counts, .classes = classes };
    }

    fn classOf(alphabet: *const Alphabet, letter: Letter) ?Class {
        if (letter == edge_mark) return alphabet.edge();
        const index = std.sort.binarySearch(Letter, alphabet.letters, letter, struct {
            fn order(wanted: Letter, have: Letter) std.math.Order {
                return std.math.order(wanted, have);
            }
        }.order) orelse return null;
        return alphabet.classes[index];
    }

    fn edge(alphabet: *const Alphabet) Class {
        return @intCast(alphabet.letters.len + first_class);
    }
};

/// Every pattern as a path of classes from the root, with its levels where
/// the path ends.
const Trie = struct {
    nodes: std.ArrayList(Node),

    const Node = struct {
        edges: std.ArrayList(Edge) = .empty,
        /// The levels from the start of the pattern to its last one that is
        /// not zero, or nothing where no pattern ends.
        levels: []const u8 = &.{},
    };

    const Edge = struct { class: Class, target: u32 };

    fn init(arena: Allocator, words: []const Word, alphabet: *const Alphabet) Error!Trie {
        var nodes: std.ArrayList(Node) = .empty;
        try nodes.append(arena, .{});
        for (words) |word| {
            const levels = std.mem.trimEnd(u8, word.levels, &.{0});
            if (levels.len == 0) continue;
            var node: u32 = 0;
            for (word.letters) |letter| {
                const class = alphabet.classOf(letter).?;
                node = for (nodes.items[node].edges.items) |edge| {
                    if (edge.class == class) break edge.target;
                } else blk: {
                    const target: u32 = @intCast(nodes.items.len);
                    try nodes.append(arena, .{});
                    try nodes.items[node].edges.append(arena, .{ .class = class, .target = target });
                    break :blk target;
                };
            }
            nodes.items[node].levels = levels;
        }
        for (nodes.items) |*node| std.mem.sort(Edge, node.edges.items, {}, struct {
            fn lessThan(_: void, a: Edge, b: Edge) bool {
                return a.class < b.class;
            }
        }.lessThan);
        return .{ .nodes = nodes };
    }
};

/// The trie with every two nodes made one that give the same levels and
/// lead the same way from there on, and the levels as the records a table
/// holds.
const Automaton = struct {
    states: std.ArrayList(State),
    root: u32,
    /// The records of levels, each kind once.
    ops: std.ArrayList(u8),

    const State = struct {
        edges: []const Trie.Edge,
        /// Where the state's record starts in `ops`, or null for none.
        op: ?u32,
    };

    fn init(arena: Allocator, trie: *const Trie) Error!Automaton {
        var automaton: Automaton = .{ .states = .empty, .root = 0, .ops = .empty };
        var op_by_levels: std.hash_map.String(u32) = .empty;
        var state_by_key: std.hash_map.String(u32) = .empty;
        const state_of = try arena.alloc(u32, trie.nodes.items.len);

        // A node's targets come after it in the trie, so going backwards
        // meets every target before the node that leads to it.
        var index = trie.nodes.items.len;
        while (index > 0) {
            index -= 1;
            const node = &trie.nodes.items[index];
            const op: ?u32 = if (node.levels.len == 0) null else blk: {
                const gop = try op_by_levels.getOrPut(arena, node.levels);
                if (!gop.found_existing) gop.value_ptr.* = try automaton.addOp(arena, node.levels);
                break :blk gop.value_ptr.*;
            };
            const edges = try arena.alloc(Trie.Edge, node.edges.items.len);
            for (edges, node.edges.items) |*edge, of_node| edge.* = .{ .class = of_node.class, .target = state_of[of_node.target] };

            var key: std.ArrayList(u8) = .empty;
            const op_or_none: u32 = op orelse std.math.maxInt(u32);
            try key.appendSlice(arena, std.mem.asBytes(&op_or_none));
            for (edges) |edge| {
                try key.appendSlice(arena, std.mem.asBytes(&edge.class));
                try key.appendSlice(arena, std.mem.asBytes(&edge.target));
            }
            const gop = try state_by_key.getOrPut(arena, key.items);
            if (!gop.found_existing) {
                gop.value_ptr.* = @intCast(automaton.states.items.len);
                try automaton.states.append(arena, .{ .edges = edges, .op = op });
            }
            state_of[index] = gop.value_ptr.*;
        }
        automaton.root = state_of[0];
        return automaton;
    }

    /// Appends the levels as records, each a head byte and one to eight
    /// levels. The head says how many places lie between the last record
    /// and this one, how many levels follow, and whether another record
    /// does.
    fn addOp(automaton: *Automaton, arena: Allocator, levels: []const u8) Error!u32 {
        const offset: u32 = @intCast(automaton.ops.items.len);
        var at: usize = 0;
        while (true) {
            var skip: usize = 0;
            while (levels[at + skip] == 0 and skip < 15) skip += 1;
            const first = at + skip;
            // After fifteen places with no level, a record of one zero
            // moves on.
            const count = if (levels[first] == 0) 1 else @min(8, levels.len - first);
            const more = first + count < levels.len;
            // A pattern and an exception are short enough for this by
            // the limits on their letters.
            assert(first + count <= Table.op_reach_max);
            try automaton.ops.append(arena, @intCast((skip << 4) | (@as(usize, @intFromBool(more)) << 3) | (count - 1)));
            try automaton.ops.appendSlice(arena, levels[first..][0..count]);
            if (!more) return offset;
            at = first + count;
        }
    }
};

/// Where each state's edges lie in the one array of slots: the edge for a
/// class lies that many slots after the state's base, and no two states
/// share a base, so a slot that holds the class it was looked up with
/// belongs to the state it was looked up from.
const Packing = struct {
    slots: []const Slot,
    root: u32,
    /// The largest base or offset that a slot of an edge holds.
    payload_max: u32,
    /// The largest offset that a slot of a state with levels holds.
    holder_max: u32,

    const Slot = union(enum) {
        empty,
        /// At the base of a state that has both edges and levels: where
        /// its record starts.
        holder: u32,
        edge: struct { class: Class, flags: u2, payload: u32 },
    };

    const flag_leaf = 1;
    const flag_op = 2;

    fn init(arena: Allocator, automaton: *const Automaton, class_max: Class) Error!Packing {
        const states = automaton.states.items;
        const bases = try arena.alloc(u32, states.len);

        // The states with the most edges first, while the array is empty
        // enough to take them, and those with one edge last, into the gaps.
        const order = try arena.alloc(u32, states.len);
        for (order, 0..) |*state, index| state.* = @intCast(index);
        std.mem.sort(u32, order, states, struct {
            fn lessThan(all: []const Automaton.State, a: u32, b: u32) bool {
                if (all[a].edges.len != all[b].edges.len) return all[a].edges.len > all[b].edges.len;
                return a < b;
            }
        }.lessThan);

        var used: std.ArrayList(bool) = .empty;
        var is_base: std.ArrayList(bool) = .empty;
        // For each slot, a free slot at or after it, or a slot nearer to
        // one: the array fills up from its start, and a search that went
        // over the full part slot by slot would take the square of its
        // length.
        var next_free: std.ArrayList(u32) = .empty;
        // The root goes last and gets the highest base. A lookup from a
        // base may read a whole alphabet past it, the root has an edge for
        // nearly every class, and so the array ends where the root does,
        // with no slots after it that only a failed lookup would read.
        std.mem.swap(u32, &order[std.mem.findScalar(u32, order, automaton.root).?], &order[order.len - 1]);
        var base_max: usize = 0;
        for (order) |state_index| {
            const state = &states[state_index];
            if (state.edges.len == 0) continue;
            const needs_holder = state.op != null;
            const lowest: usize = if (needs_holder) 0 else state.edges[0].class;
            // The state's lowest slot must be free, so only the free slots
            // are tried for it.
            var slot: usize = if (state_index == automaton.root) base_max + lowest else lowest;
            const base = search: while (true) : (slot += 1) {
                slot = nextFree(next_free.items, slot);
                // A lookup from a base may read a whole alphabet past it.
                const reach = slot - lowest + class_max + 1;
                if (reach > used.items.len) {
                    const old_len = used.items.len;
                    try used.appendNTimes(arena, false, reach - old_len);
                    try is_base.appendNTimes(arena, false, reach - old_len);
                    try next_free.ensureTotalCapacity(arena, reach);
                    for (old_len..reach) |index| next_free.appendAssumeCapacity(@intCast(index));
                }
                const base = slot - lowest;
                if (is_base.items[base]) continue;
                for (state.edges) |edge| {
                    if (used.items[base + edge.class]) continue :search;
                }
                break base;
            };
            is_base.items[base] = true;
            base_max = @max(base_max, base);
            if (needs_holder) take(used.items, next_free.items, base);
            for (state.edges) |edge| take(used.items, next_free.items, base + edge.class);
            bases[state_index] = @intCast(base);
        }

        // A whole alphabet past the highest base, which is how far a lookup
        // from there may read.
        const slots = try arena.alloc(Slot, if (used.items.len == 0) 0 else base_max + class_max + 1);
        @memset(slots, .empty);
        var payload_max: u32 = 0;
        var holder_max: u32 = 0;
        for (states, bases) |state, base| {
            if (state.edges.len == 0) continue;
            if (state.op) |op| {
                slots[base] = .{ .holder = op };
                holder_max = @max(holder_max, op);
            }
            for (state.edges) |edge| {
                const target = &states[edge.target];
                const is_leaf = target.edges.len == 0;
                const payload = if (is_leaf) target.op.? else bases[edge.target];
                const flags: u2 = if (is_leaf) flag_leaf else if (target.op != null) flag_op else 0;
                slots[base + edge.class] = .{ .edge = .{ .class = edge.class, .flags = flags, .payload = payload } };
                payload_max = @max(payload_max, payload);
            }
        }
        const root = &states[automaton.root];
        if (root.edges.len == 0) {
            // No pattern at all: a root whose every lookup finds an empty
            // slot.
            const empty = try arena.alloc(Slot, @as(usize, class_max) + 1);
            @memset(empty, .empty);
            return .{ .slots = empty, .root = 0, .payload_max = 0, .holder_max = 0 };
        }
        return .{ .slots = slots, .root = bases[automaton.root], .payload_max = payload_max, .holder_max = holder_max };
    }

    fn take(used: []bool, next_free: []u32, slot: usize) void {
        used[slot] = true;
        next_free[slot] = @intCast(slot + 1);
    }

    /// Returns the first free slot at or after `slot`, or the length of the
    /// array when none is, and shortens the way there for the next search.
    fn nextFree(next_free: []u32, slot: usize) usize {
        var found = slot;
        while (found < next_free.len and next_free[found] != found) found = next_free[found];
        var at = slot;
        while (at < next_free.len and next_free[at] != at) {
            const next = next_free[at];
            next_free[at] = @intCast(found);
            at = next;
        }
        return found;
    }

    /// Returns the fewest bytes a slot can take, or null when four are too
    /// few.
    fn width(packing: *const Packing, class_bits: u32) ?u8 {
        const edge_bits = class_bits + 2 + bitsFor(packing.payload_max);
        const holder_bits = class_bits + bitsFor(packing.holder_max);
        const bits = @max(edge_bits, holder_bits);
        for ([_]u8{ 2, 3, 4 }) |bytes| {
            if (bits <= @as(u32, bytes) * 8) return bytes;
        }
        return null;
    }

    fn bitsFor(value: u32) u32 {
        return 32 - @clz(value | 1);
    }
};

/// From a character to its class: the letters and, for each, the capitals
/// that Unicode's simple lowercase mapping turns into it.
const Mapping = struct {
    intervals: []const Interval,
    classes: []const Class,

    const Interval = struct { first: u32, len: u16, offset: u16, weight: u64 };
    const Entry = struct { character: Letter, class: Class, weight: u32 };

    /// Two characters this near go into one interval, which also holds the
    /// characters between them, each as no letter or as a letter of another
    /// alphabet. An interval costs eight bytes and a comparison for each
    /// character that comes before it.
    const gap_max = 16;

    fn init(arena: Allocator, alphabet: *const Alphabet, has_dotless_i: bool) Error!Mapping {
        var entries: std.ArrayList(Entry) = .empty;
        for (alphabet.letters, alphabet.counts, alphabet.classes) |letter, count, class| {
            try entries.append(arena, .{ .character = letter, .class = class, .weight = count });
        }
        for (case.pairs) |pair| {
            // A letter of the language is itself, whatever Unicode maps it
            // to.
            if (alphabet.classOf(pair.upper) != null) continue;
            const lower: Letter = if (has_dotless_i and pair.upper == 'I') 'ı' else pair.lower;
            const class = alphabet.classOf(lower) orelse continue;
            try entries.append(arena, .{ .character = pair.upper, .class = class, .weight = 0 });
        }
        std.mem.sort(Entry, entries.items, {}, struct {
            fn lessThan(_: void, a: Entry, b: Entry) bool {
                return a.character < b.character;
            }
        }.lessThan);

        var intervals: std.ArrayList(Interval) = .empty;
        var classes: std.ArrayList(Class) = .empty;
        for (entries.items) |entry| {
            const last: ?*Interval = if (intervals.items.len == 0) null else &intervals.items[intervals.items.len - 1];
            if (last != null and entry.character - (last.?.first + last.?.len - 1) <= gap_max and
                entry.character - last.?.first < std.math.maxInt(u16))
            {
                const interval = last.?;
                for (interval.first + interval.len..entry.character) |between| {
                    try classes.append(arena, if (isLetter(@intCast(between))) Table.other else 0);
                }
                interval.len = @intCast(entry.character - interval.first + 1);
                interval.weight += entry.weight;
            } else {
                if (classes.items.len > std.math.maxInt(u16)) return error.TableTooLarge;
                try intervals.append(arena, .{
                    .first = entry.character,
                    .len = 1,
                    .offset = @intCast(classes.items.len),
                    .weight = entry.weight,
                });
            }
            try classes.append(arena, entry.class);
        }
        // The letters that the patterns use most are found first.
        std.mem.sort(Interval, intervals.items, {}, struct {
            fn lessThan(_: void, a: Interval, b: Interval) bool {
                return a.weight > b.weight;
            }
        }.lessThan);
        return .{ .intervals = intervals.items, .classes = classes.items };
    }
};
