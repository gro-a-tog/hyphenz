//! hyphenz says where a word may break at the end of a line, by Liang's
//! patterns as TeX uses them.
//!
//!     const table = hyphenz.table(.en_us);
//!     var breaks = table.hyphenate("hyphenation", .{});
//!     while (breaks.next()) |offset| { ... } // 2, 6, 7: hy-phen-a-tion
//!
//! A program names the languages it embeds when it builds, and `Language`
//! has those and no other, so a language that is not there fails to
//! compile. `lookup` finds one from a tag such as CSS's `lang` gives.
//! A table can also be read from bytes at run time, with `Table.init`.

const std = @import("std");

const tables = @import("tables");

pub const Table = @import("Table.zig");

/// The languages this build embeds, each named after its tag in hyph-utf8
/// with `_` for `-`, such as `en_us` and `de_1996`.
pub const Language = tables.Language;

const embedded: [tables.bytes.len]Table = blk: {
    @setEvalBranchQuota(1000 * (tables.bytes.len + 1));
    var all: [tables.bytes.len]Table = undefined;
    for (&all, tables.bytes) |*one, bytes| one.* = .initComptime(bytes);
    break :blk all;
};

/// Returns the table of a language, which is constant data of the program.
pub fn table(language: Language) *const Table {
    return &embedded[@backingInt(language)];
}

/// Returns the tag hyph-utf8 files the language under, such as `en-us`.
pub fn tag(language: Language) []const u8 {
    return tables.tags[@backingInt(language)];
}

/// A tag that names no patterns of its own, with the patterns a browser
/// takes for it.
const Alias = struct { []const u8, []const u8 };

/// The first that this build embeds wins, so a program that embeds British
/// English alone still hyphenates `en`.
const aliases = [_]Alias{
    .{ "en", "en-us" },
    .{ "en", "en-gb" },
    .{ "de", "de-1996" },
    .{ "de", "de-1901" },
    .{ "el", "el-monoton" },
    .{ "el", "el-polyton" },
    .{ "no", "nb" },
    .{ "no", "nn" },
    .{ "sr", "sr-cyrl" },
    .{ "sr", "sh-cyrl" },
    .{ "sr-latn", "sh-latn" },
    .{ "sr-cyrl", "sh-cyrl" },
    .{ "sh", "sh-latn" },
    .{ "bs", "sh-latn" },
    .{ "bs-cyrl", "sh-cyrl" },
    .{ "hr", "sh-latn" },
    .{ "mn", "mn-cyrl" },
    .{ "ku", "kmr" },
    .{ "zh-latn", "zh-latn-pinyin" },
    .{ "am", "mul-ethi" },
    .{ "ti", "mul-ethi" },
    .{ "gez", "mul-ethi" },
    .{ "la", "la-x-liturgic" },
    .{ "la", "la-x-classic" },
    .{ "fi", "fi-x-school" },
};

/// A tag of BCP 47 is this long at most in what a document can sensibly
/// say; a longer one finds nothing.
const tag_len_max = 64;

/// Returns the language whose patterns hyphenate text in `language_tag`,
/// which is a tag of BCP 47 in any case, such as `en-US`, `de-CH` or
/// `sr-Latn-RS`, or null when this build embeds none for it.
///
/// It looks the tag up as RFC 4647 does: the whole tag first, then the tag
/// with its last part taken off, again and again. Before a region is taken
/// off, the tag is tried without it, so that `de-AT-1901` finds `de-1901`.
/// A tag that no patterns are filed under finds those a browser takes for
/// it, as `en` finds American English and `no` finds Bokmål.
pub fn lookup(language_tag: []const u8) ?Language {
    if (language_tag.len == 0 or language_tag.len > tag_len_max) return null;
    var buffer: [tag_len_max]u8 = undefined;
    for (buffer[0..language_tag.len], language_tag) |*small, byte| {
        small.* = if (byte == '_') '-' else std.ascii.toLower(byte);
    }
    var wanted: []const u8 = buffer[0..language_tag.len];

    while (true) {
        if (find(wanted)) |language| return language;
        if (withoutRegion(wanted)) |shorter| {
            var without: [tag_len_max]u8 = undefined;
            if (find(std.mem.print(&without, "{s}{s}", .{ shorter[0], shorter[1] }) catch unreachable)) |language| return language;
        }
        const cut = std.mem.findScalarLast(u8, wanted, '-') orelse return null;
        wanted = wanted[0..cut];
        // A part of one letter starts an extension or a private use, and
        // goes with what follows it.
        if (std.mem.findScalarLast(u8, wanted, '-')) |before| {
            if (wanted.len - before == 2) wanted = wanted[0..before];
        }
    }
}

/// Returns the language filed under exactly this tag, or the one a browser
/// takes for it.
fn find(wanted: []const u8) ?Language {
    for (tables.tags, 0..) |have, index| {
        if (std.mem.eql(u8, have, wanted)) return @fromBackingInt(@intCast(index));
    }
    for (aliases) |alias| {
        if (!std.mem.eql(u8, alias[0], wanted)) continue;
        for (tables.tags, 0..) |have, index| {
            if (std.mem.eql(u8, have, alias[1])) return @fromBackingInt(@intCast(index));
        }
    }
    return null;
}

/// Returns what stands before and after the region of a tag that has
/// something after its region, such as a variant.
fn withoutRegion(wanted: []const u8) ?[2][]const u8 {
    var parts = std.mem.splitScalar(u8, wanted, '-');
    _ = parts.first();
    while (parts.next()) |part| {
        // A region is two letters or three digits, and a single letter
        // ends the parts that name the language.
        if (part.len == 1) return null;
        const is_region = (part.len == 2 and std.ascii.isAlphabetic(part[0]) and std.ascii.isAlphabetic(part[1])) or
            (part.len == 3 and std.ascii.isDigit(part[0]) and std.ascii.isDigit(part[1]) and std.ascii.isDigit(part[2]));
        if (!is_region) continue;
        const start = @intFromPtr(part.ptr) - @intFromPtr(wanted.ptr);
        const end = start + part.len;
        if (end == wanted.len) return null;
        return .{ wanted[0 .. start - 1], wanted[end..] };
    }
    return null;
}

test {
    _ = @import("tests.zig");
    _ = @import("letters.zig");
}
