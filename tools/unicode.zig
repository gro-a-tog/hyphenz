//! hyphenz-unicode, the program that makes the two tables hyphenz takes
//! from the Unicode Character Database: `src/compiler/case.zig`, which the
//! table compiler reads to give a capital the class of its small letter,
//! and `src/letters/bounds.zig`, which says what a letter is.
//!
//!     zig build unicode -- <UnicodeData.txt>
//!
//! runs it and puts both files where they belong. The build of the library
//! never runs it: the two files are in the repository, and they change
//! when Unicode does. UnicodeData.txt is
//! https://www.unicode.org/Public/<version>/ucd/UnicodeData.txt. The step
//! runs
//!
//!     hyphenz-unicode --case <file> --letters <file> <UnicodeData.txt>
//!
//! The reading follows `Iterator` of std/tar.zig, whose `next` gives the
//! next entry, null at the end, and an error for bytes that are no entry.

const std = @import("std");
const Io = std.Io;

const usage =
    \\usage: hyphenz-unicode --case <file> --letters <file> <UnicodeData.txt>
    \\
;

/// The characters of UnicodeData.txt in the order the file has them, which
/// is the order of their numbers.
pub const Iterator = struct {
    lines: std.mem.SplitIterator(u8, .scalar),
    /// The number of the line read last, counted from one, which is the
    /// line an error of `next` speaks of. An empty line is read past and
    /// is never that line.
    line: usize = 0,
    /// How many lines were read or read past.
    passed: usize = 0,
    /// The first character after the entry given last.
    end: u21 = 0,

    pub const Error = error{
        /// A line ends before its field 13.
        TooFewFields,
        /// The number of a character, or of its small letter, is no
        /// hexadecimal number of a character.
        InvalidCharacter,
        /// A character comes at or before one the file had already.
        OutOfOrder,
        /// A line names the first character of a range and the next line
        /// does not name its last.
        RangeWithoutLast,
        /// A line names the last character of a range and the line before
        /// it did not name its first.
        RangeWithoutFirst,
    };

    /// A character, or a range of characters that the file gives in two
    /// lines, its first and its last, such as the ideographs of Han.
    pub const Entry = struct {
        first: u21,
        last: u21,
        /// Field 2, the general category, such as `Lu` for a capital.
        category: []const u8,
        /// Field 13, the simple lowercase mapping, where the character has
        /// one.
        lower: ?u21,

        /// Returns whether the entry is a letter or a mark that joins one:
        /// a general category that starts with L or M.
        pub fn isLetter(entry: Entry) bool {
            if (entry.category.len == 0) return false;
            return entry.category[0] == 'L' or entry.category[0] == 'M';
        }
    };

    pub fn init(data: []const u8) Iterator {
        return .{ .lines = std.mem.splitScalar(u8, data, '\n') };
    }

    pub fn next(it: *Iterator) Error!?Entry {
        const line = try it.readLine() orelse return null;
        const first = line.character;
        var last = line;
        if (std.mem.endsWith(u8, line.name, ", First>")) {
            last = try it.readLine() orelse return error.RangeWithoutLast;
            if (!std.mem.endsWith(u8, last.name, ", Last>")) return error.RangeWithoutLast;
        } else if (std.mem.endsWith(u8, line.name, ", Last>")) {
            return error.RangeWithoutFirst;
        }
        if (first < it.end or last.character < first) return error.OutOfOrder;
        it.end = last.character + 1;
        return .{ .first = first, .last = last.character, .category = last.category, .lower = last.lower };
    }

    const Line = struct {
        character: u21,
        name: []const u8,
        category: []const u8,
        lower: ?u21,
    };

    fn readLine(it: *Iterator) Error!?Line {
        const text = while (it.lines.next()) |text| {
            it.passed += 1;
            const trimmed = std.mem.trimEnd(u8, text, "\r");
            if (trimmed.len == 0) continue;
            it.line = it.passed;
            break trimmed;
        } else return null;
        var line: Line = undefined;
        var fields = std.mem.splitScalar(u8, text, ';');
        var index: usize = 0;
        while (fields.next()) |field| : (index += 1) switch (index) {
            0 => line.character = try parseCharacter(field),
            1 => line.name = field,
            2 => line.category = field,
            13 => {
                line.lower = if (field.len == 0) null else try parseCharacter(field);
                return line;
            },
            else => {},
        };
        return error.TooFewFields;
    }

    fn parseCharacter(field: []const u8) Error!u21 {
        for (field) |digit| if (!std.ascii.isHex(digit)) return error.InvalidCharacter;
        const character = std.fmt.parseInt(u21, field, 16) catch return error.InvalidCharacter;
        if (character > 0x10FFFF) return error.InvalidCharacter;
        return character;
    }
};

/// The SHA-256 of the file a table was made from, as its header prints it.
pub const Digest = [std.crypto.hash.sha2.Sha256.digest_length * 2]u8;

pub fn digestOf(data: []const u8) Digest {
    var digest: [std.crypto.hash.sha2.Sha256.digest_length]u8 = undefined;
    std.crypto.hash.sha2.Sha256.hash(data, &digest, .{});
    return std.fmt.bytesToHex(digest, .lower);
}

/// Writes `src/compiler/case.zig`: each character that has a simple
/// lowercase mapping, with that mapping, which is what TeX's `\lccode`
/// holds. Nothing of it reaches a program that hyphenates.
pub fn writeCase(writer: *Io.Writer, entries: *Iterator, digest: *const Digest) (Iterator.Error || Io.Writer.Error)!void {
    try writer.print(
        \\//! Each character that has a simple lowercase mapping in the Unicode
        \\//! Character Database, with that mapping, in the order of the characters.
        \\//!
        \\//! Made by tools/unicode.zig from UnicodeData.txt, whose SHA-256 is
        \\//! {s}.
        \\//! Change that program and run `zig build unicode` again, never this file.
        \\
        \\pub const Pair = struct {{ upper: u21, lower: u21 }};
        \\
        \\pub const pairs = [_]Pair{{
        \\
    , .{digest});
    while (try entries.next()) |entry| {
        const lower = entry.lower orelse continue;
        try writer.print("    .{{ .upper = 0x{X:0>4}, .lower = 0x{X:0>4} }},\n", .{ entry.last, lower });
    }
    try writer.writeAll("};\n");
}

pub const LettersError = Iterator.Error || Io.Writer.Error || error{
    /// A run of letters ends at the last character of the Basic
    /// Multilingual Plane, and the table holds each bound in sixteen bits.
    BoundTooLarge,
};

/// Writes `src/letters/bounds.zig`: where each run of letters and marks of
/// the Basic Multilingual Plane starts and ends. Only that plane goes in,
/// since no language of the collection has a letter outside it.
pub fn writeLetters(writer: *Io.Writer, entries: *Iterator, digest: *const Digest) LettersError!void {
    try writer.print(
        \\//! Where each run of letters and marks of the Basic Multilingual Plane
        \\//! starts and where it ends: its first character, then the first one after
        \\//! it, in rising order.
        \\//!
        \\//! Made by tools/unicode.zig from UnicodeData.txt, whose SHA-256 is
        \\//! {s}.
        \\//! Change that program and run `zig build unicode` again, never this file.
        \\
        \\pub const bounds = [_]u16{{
        \\
    , .{digest});
    // The run that is open, which is empty while its bounds are the same.
    var first: u21 = 0;
    var end: u21 = 0;
    while (try entries.next()) |entry| {
        if (!entry.isLetter() or entry.first > 0xFFFF) continue;
        if (entry.first != end) {
            if (first != end) try writeRun(writer, first, end);
            first = entry.first;
        }
        end = entry.last + 1;
    }
    if (first != end) try writeRun(writer, first, end);
    try writer.writeAll("};\n");
}

fn writeRun(writer: *Io.Writer, first: u21, end: u21) LettersError!void {
    const bound = std.math.cast(u16, end) orelse return error.BoundTooLarge;
    try writer.print("    0x{X:0>4}, 0x{X:0>4},\n", .{ first, bound });
}

pub fn main(init: std.process.Init) !void {
    const arena = init.arena.allocator();
    const io = init.io;
    const args = try init.minimal.args.toSlice(arena);

    var case_path: ?[]const u8 = null;
    var letters_path: ?[]const u8 = null;
    var data_path: ?[]const u8 = null;
    var index: usize = 1;
    while (index < args.len) : (index += 1) {
        const arg = args[index];
        if (std.mem.startsWith(u8, arg, "--")) {
            index += 1;
            if (index == args.len) fatal("{s} needs a value\n{s}", .{ arg, usage });
            if (std.mem.eql(u8, arg, "--case")) {
                case_path = args[index];
            } else if (std.mem.eql(u8, arg, "--letters")) {
                letters_path = args[index];
            } else fatal("unknown option {s}\n{s}", .{ arg, usage });
        } else {
            if (data_path != null) fatal("{s}", .{usage});
            data_path = arg;
        }
    }
    const path = data_path orelse fatal("{s}", .{usage});
    if (case_path == null or letters_path == null) fatal("{s}", .{usage});

    const cwd = Io.Dir.cwd();
    const data = cwd.readFileAlloc(io, path, arena, .unlimited) catch |err| fatal("{s}: {t}", .{ path, err });
    const digest = digestOf(data);

    var case: Io.Writer.Allocating = .init(arena);
    var entries: Iterator = .init(data);
    writeCase(&case.writer, &entries, &digest) catch |err| switch (err) {
        error.WriteFailed => return error.OutOfMemory,
        else => fatal("{s}:{d}: {t}", .{ path, entries.line, err }),
    };
    cwd.writeFile(io, .{ .sub_path = case_path.?, .data = case.written() }) catch |err|
        fatal("{s}: {t}", .{ case_path.?, err });

    var letters: Io.Writer.Allocating = .init(arena);
    entries = .init(data);
    writeLetters(&letters.writer, &entries, &digest) catch |err| switch (err) {
        error.WriteFailed => return error.OutOfMemory,
        else => fatal("{s}:{d}: {t}", .{ path, entries.line, err }),
    };
    cwd.writeFile(io, .{ .sub_path = letters_path.?, .data = letters.written() }) catch |err|
        fatal("{s}: {t}", .{ letters_path.?, err });
}

fn fatal(comptime format: []const u8, args: anytype) noreturn {
    std.debug.print("hyphenz-unicode: " ++ format ++ "\n", args);
    std.process.exit(1);
}

const testing = std.testing;

/// Lines as UnicodeData.txt has them: two capitals with their small
/// letters, a digit between letters, a mark that follows a letter, a range
/// inside the Basic Multilingual Plane, and a capital and a range outside
/// it.
const sample =
    \\0041;LATIN CAPITAL LETTER A;Lu;0;L;;;;;N;;;;0061;
    \\0042;LATIN CAPITAL LETTER B;Lu;0;L;;;;;N;;;;0062;
    \\0043;LATIN CAPITAL LETTER C;Lu;0;L;;;;;N;;;;0063;
    \\0044;DIGIT, MOVED HERE FOR THE TEST;Nd;0;EN;;0;0;0;N;;;;;
    \\0045;LATIN CAPITAL LETTER E;Lu;0;L;;;;;N;;;;0065;
    \\0061;LATIN SMALL LETTER A;Ll;0;L;;;;;N;;;0041;;0041
    \\02FF;MODIFIER LETTER LOW LEFT ARROW;Sk;0;ON;;;;;N;;;;;
    \\0300;COMBINING GRAVE ACCENT;Mn;230;NSM;;;;;N;NON-SPACING GRAVE;;;;
    \\0301;COMBINING ACUTE ACCENT;Mn;230;NSM;;;;;N;NON-SPACING ACUTE;;;;
    \\33FF;SQUARE GAL;So;0;L;<square> 0067 0061 006C;;;;N;SQUARED GAL;;;;
    \\3400;<CJK Ideograph Extension A, First>;Lo;0;L;;;;;N;;;;;
    \\4DBF;<CJK Ideograph Extension A, Last>;Lo;0;L;;;;;N;;;;;
    \\4DC0;HEXAGRAM FOR THE CREATIVE HEAVEN;So;0;ON;;;;;N;;;;;
    \\10400;DESERET CAPITAL LETTER LONG I;Lu;0;L;;;;;N;;;;10428;
    \\20000;<CJK Ideograph Extension B, First>;Lo;0;L;;;;;N;;;;;
    \\2A6DF;<CJK Ideograph Extension B, Last>;Lo;0;L;;;;;N;;;;;
    \\
;

const zeros: Digest = @splat('0');

test "the case table holds each character with a small letter, also outside the first plane" {
    var buffer: [2048]u8 = undefined;
    var writer: Io.Writer = .fixed(&buffer);
    var entries: Iterator = .init(sample);
    try writeCase(&writer, &entries, &zeros);
    const written = writer.buffered();
    const table = written[std.mem.indexOf(u8, written, "pub const pairs").?..];
    try testing.expectEqualStrings(
        \\pub const pairs = [_]Pair{
        \\    .{ .upper = 0x0041, .lower = 0x0061 },
        \\    .{ .upper = 0x0042, .lower = 0x0062 },
        \\    .{ .upper = 0x0043, .lower = 0x0063 },
        \\    .{ .upper = 0x0045, .lower = 0x0065 },
        \\    .{ .upper = 0x10400, .lower = 0x10428 },
        \\};
        \\
    , table);
}

test "the letters table joins neighbours into a run, takes a range whole, and stops at the first plane" {
    var buffer: [2048]u8 = undefined;
    var writer: Io.Writer = .fixed(&buffer);
    var entries: Iterator = .init(sample);
    try writeLetters(&writer, &entries, &zeros);
    const written = writer.buffered();
    const table = written[std.mem.indexOf(u8, written, "pub const bounds").?..];
    try testing.expectEqualStrings(
        \\pub const bounds = [_]u16{
        \\    0x0041, 0x0044,
        \\    0x0045, 0x0046,
        \\    0x0061, 0x0062,
        \\    0x0300, 0x0302,
        \\    0x3400, 0x4DC0,
        \\};
        \\
    , table);
}

test "a table names the file it was made from" {
    var buffer: [2048]u8 = undefined;
    var writer: Io.Writer = .fixed(&buffer);
    var entries: Iterator = .init(sample);
    const digest = digestOf("abc");
    try writeLetters(&writer, &entries, &digest);
    try testing.expect(std.mem.indexOf(u8, writer.buffered(), "//! ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad.\n") != null);
}

test "a file that is no UnicodeData.txt is refused at its line" {
    const cases = [_]struct { data: []const u8, err: Iterator.Error, line: usize }{
        .{ .data = "0041;LATIN CAPITAL LETTER A;Lu;0;L\n", .err = error.TooFewFields, .line = 1 },
        .{ .data = "\n004G;A;Lu;0;L;;;;;N;;;;0061;\n", .err = error.InvalidCharacter, .line = 2 },
        .{ .data = "110000;A;Lu;0;L;;;;;N;;;;;\n", .err = error.InvalidCharacter, .line = 1 },
        .{ .data = "0041;A;Lu;0;L;;;;;N;;;;+61;\n", .err = error.InvalidCharacter, .line = 1 },
        .{ .data = "0042;B;Lu;0;L;;;;;N;;;;;\n0041;A;Lu;0;L;;;;;N;;;;;\n", .err = error.OutOfOrder, .line = 2 },
        .{ .data = "0041;A;Lu;0;L;;;;;N;;;;;\n0041;A;Lu;0;L;;;;;N;;;;;\n", .err = error.OutOfOrder, .line = 2 },
        .{ .data = "3400;<Han, First>;Lo;0;L;;;;;N;;;;;\n", .err = error.RangeWithoutLast, .line = 1 },
        .{ .data = "3400;<Han, First>;Lo;0;L;;;;;N;;;;;\n4DBF;HAN;Lo;0;L;;;;;N;;;;;\n", .err = error.RangeWithoutLast, .line = 2 },
        .{ .data = "4DBF;<Han, Last>;Lo;0;L;;;;;N;;;;;\n", .err = error.RangeWithoutFirst, .line = 1 },
        .{ .data = "4DBF;<Han, First>;Lo;0;L;;;;;N;;;;;\n3400;<Han, Last>;Lo;0;L;;;;;N;;;;;\n", .err = error.OutOfOrder, .line = 2 },
    };
    for (cases) |case| {
        errdefer std.debug.print("for {s}", .{case.data});
        var entries: Iterator = .init(case.data);
        const result = while (true) {
            const entry = entries.next() catch |err| break err;
            if (entry == null) return error.TestExpectedError;
        };
        try testing.expectEqual(case.err, result);
        try testing.expectEqual(case.line, entries.line);
    }
}

test "a run of letters that reaches the end of the first plane is refused" {
    var buffer: [2048]u8 = undefined;
    var writer: Io.Writer = .fixed(&buffer);
    var entries: Iterator = .init("FFFF;A LETTER THAT UNICODE HAS NOT;Lo;0;L;;;;;N;;;;;\n");
    try testing.expectError(error.BoundTooLarge, writeLetters(&writer, &entries, &zeros));
}
