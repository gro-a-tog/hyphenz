//! The tests of the library, which hold every language of `languages.zig`
//! and the text of its patterns.

const std = @import("std");
const testing = std.testing;

const sources = @import("sources");
const tables = @import("tables");

const compiler = @import("compiler.zig");
const hyphenz = @import("root.zig");
const Reference = @import("reference.zig");
const Table = hyphenz.Table;

/// Expects `table` to break the word as the hyphens in `hyphenated` show.
/// A `=` there is a hyphen of the word itself.
fn expectHyphenation(table: *const Table, hyphenated: []const u8, options: Table.Options) !void {
    var word_buffer: [256]u8 = undefined;
    var wanted_buffer: [64]usize = undefined;
    var word: std.ArrayList(u8) = .initBuffer(&word_buffer);
    var wanted: std.ArrayList(usize) = .initBuffer(&wanted_buffer);
    var parts = std.mem.splitScalar(u8, hyphenated, '-');
    word.appendSliceAssumeCapacity(parts.first());
    while (parts.next()) |part| {
        wanted.appendAssumeCapacity(word.items.len);
        word.appendSliceAssumeCapacity(part);
    }
    std.mem.replaceScalar(u8, word.items, '=', '-');

    var found_buffer: [64]usize = undefined;
    var found: std.ArrayList(usize) = .initBuffer(&found_buffer);
    var breaks = table.hyphenate(word.items, options);
    while (breaks.next()) |offset| found.appendAssumeCapacity(offset);
    testing.expectEqualSlices(usize, wanted.items, found.items) catch |err| {
        std.debug.print("the word was {s}\n", .{hyphenated});
        return err;
    };
}

test "the words TeX is known for break as TeX breaks them" {
    const english = hyphenz.table(.en_us);
    // The TeXbook, appendix H.
    try expectHyphenation(english, "hy-phen-ation", .{});
    try expectHyphenation(english, "con-cate-na-tion", .{});
    try expectHyphenation(english, "su-per-cal-ifrag-ilis-tic-ex-pi-ali-do-cious", .{});
    // Liang's thesis is named after this one.
    try expectHyphenation(english, "com-puter", .{});
    try expectHyphenation(english, "al-go-rithm", .{});
    try expectHyphenation(english, "type-set-ting", .{});
}

test "an exception breaks as its dictionary says and nowhere else" {
    const english = hyphenz.table(.en_us);
    // Every word of hyphen.tex's \hyphenation list.
    try expectHyphenation(english, "as-so-ciate", .{});
    try expectHyphenation(english, "as-so-ciates", .{});
    try expectHyphenation(english, "dec-li-na-tion", .{});
    try expectHyphenation(english, "oblig-a-tory", .{});
    try expectHyphenation(english, "phil-an-thropic", .{});
    try expectHyphenation(english, "present", .{});
    try expectHyphenation(english, "presents", .{});
    try expectHyphenation(english, "project", .{});
    try expectHyphenation(english, "projects", .{});
    try expectHyphenation(english, "reci-procity", .{});
    try expectHyphenation(english, "re-cog-ni-zance", .{});
    try expectHyphenation(english, "ref-or-ma-tion", .{});
    try expectHyphenation(english, "ret-ri-bu-tion", .{});
    try expectHyphenation(english, "ta-ble", .{});
    // The patterns alone would give "pre-sent" and "ta-ble" a break more
    // or fewer, and a longer word is no exception.
    try expectHyphenation(english, "pre-sen-ta-tion", .{});
    try expectHyphenation(english, "ta-bles", .{});
}

test "a word in capitals or mixed case breaks as its lowercase does" {
    const english = hyphenz.table(.en_us);
    try expectHyphenation(english, "HY-PHEN-ATION", .{});
    try expectHyphenation(english, "Hy-phEn-aTion", .{});
    try expectHyphenation(english, "TA-BLE", .{});

    const german = hyphenz.table(.de_1996);
    try expectHyphenation(german, "Sil-ben-tren-nung", .{});
    try expectHyphenation(german, "SIL-BEN-TREN-NUNG", .{});
    try expectHyphenation(german, "grö-ßer", .{});
    try expectHyphenation(german, "GRÖ-ẞER", .{});
    try expectHyphenation(german, "Über-set-zung", .{});
    try expectHyphenation(german, "ÜBER-SET-ZUNG", .{});

    const russian = hyphenz.table(.ru);
    try expectHyphenation(russian, "пе-ре-нос", .{});
    try expectHyphenation(russian, "ПЕ-РЕ-НОС", .{});

    const greek = hyphenz.table(.el_monoton);
    try expectHyphenation(greek, "συλ-λα-βι-σμός", .{});
    try expectHyphenation(greek, "ΣΥΛ-ΛΑ-ΒΙ-ΣΜΌΣ", .{});
}

test "the small letter of I is the dotless one in Turkish" {
    const turkish = hyphenz.table(.tr);
    try expectHyphenation(turkish, "kır-mı-zı", .{});
    try expectHyphenation(turkish, "KIR-MI-ZI", .{});
    try expectHyphenation(turkish, "ışık-lar", .{});
    try expectHyphenation(turkish, "IŞIK-LAR", .{});
    try expectHyphenation(turkish, "is-tan-bul", .{});
    try expectHyphenation(turkish, "İS-TAN-BUL", .{});
    try testing.expectEqual(turkish.classOf('ı'), turkish.classOf('I'));
    try testing.expectEqual(turkish.classOf('i'), turkish.classOf('İ'));
    // In another language the same capitals are the dotted letter.
    const english = hyphenz.table(.en_us);
    try testing.expectEqual(english.classOf('i'), english.classOf('I'));
    try expectHyphenation(english, "KIR-MIZI", .{});
}

test "the fewest letters before and after a break are the language's own or the caller's" {
    const english = hyphenz.table(.en_us);
    // TeX leaves two letters before a break in English and three after.
    try expectHyphenation(english, "ex-am-ple", .{});
    try expectHyphenation(english, "ex-am-ple", .{ .min_before = 2, .min_after = 3 });
    try expectHyphenation(english, "exam-ple", .{ .min_before = 3 });
    try expectHyphenation(english, "ex-ample", .{ .min_after = 5 });
    try expectHyphenation(english, "example", .{ .min_before = 5, .min_after = 4 });
    try expectHyphenation(english, "example", .{ .min_before = 200, .min_after = 200 });
    // Zero counts as one: no break stands before the first letter or
    // after the last.
    for ([_][]const u8{ "able", "idea", "area", "radio", "anemia" }) |word| {
        var with_zero = english.hyphenate(word, .{ .min_before = 0, .min_after = 0 });
        var with_one = english.hyphenate(word, .{ .min_before = 1, .min_after = 1 });
        while (with_one.next()) |offset| try testing.expectEqual(offset, with_zero.next());
        try testing.expectEqual(null, with_zero.next());
    }
    // CSS's hyphenate-limit-chars gives the fewest letters of a word too.
    try expectHyphenation(english, "ex-am-ple", .{ .min_letters = 7 });
    try expectHyphenation(english, "example", .{ .min_letters = 8 });

    // A run longer than one window is one word for these limits too: no
    // later window of it is taken for a word of its own.
    const long = "hyphenation" ++ "hyphenation" ++ "hyphenation" ++ "hyphenation" ++ "hyphenation" ++
        "hyphenation" ++ "hyphenation" ++ "hyphenation" ++ "hyphenation";
    for ([_]Table.Options{
        .{ .min_before = 60, .min_after = 60 },
        .{ .min_before = 200 },
        .{ .min_letters = 100 },
    }) |options| {
        var breaks = english.hyphenate(long ++ " " ++ long, options);
        try testing.expectEqual(null, breaks.next());
    }
    // Ninety-nine letters with forty-nine on each side leave two places.
    var breaks = english.hyphenate(long, .{ .min_before = 49, .min_after = 49 });
    var count: usize = 0;
    while (breaks.next()) |offset| : (count += 1) try testing.expect(offset == 49 or offset == 50);
    var all = english.hyphenate(long, .{});
    var wanted: usize = 0;
    while (all.next()) |offset| wanted += @intFromBool(offset == 49 or offset == 50);
    try testing.expect(wanted != 0);
    try testing.expectEqual(wanted, count);
}

test "what is no letter of the language ends a word" {
    const english = hyphenz.table(.en_us);
    // Each run of letters breaks as a word of its own, with its own first
    // and last letters.
    try expectHyphenation(english, "hy-phen-ation=ex-am-ple", .{});
    try expectHyphenation(english, "hy-phen-ation2ex-am-ple", .{});
    try expectHyphenation(english, "hy-phen-ation\u{ad}ex-am-ple", .{});
    try expectHyphenation(english, "hy-phen-ation's", .{});
    try expectHyphenation(english, "hy-phen-ation\u{2019}s", .{});
    try expectHyphenation(english, "(hy-phen-ation)", .{});
    try expectHyphenation(english, "..hy-phen-ation..", .{});
    try expectHyphenation(english, "1234567890", .{});
    try expectHyphenation(english, "", .{});
    // A letter of another script is no letter of English.
    try expectHyphenation(english, "перенос", .{});
    try expectHyphenation(english, "hy-phen-ationпереносex-am-ple", .{});

    // An apostrophe is a letter where the patterns have one.
    const french = hyphenz.table(.fr);
    try testing.expect(french.classOf('\'') != 0);
    try testing.expectEqual(0, english.classOf('\''));
    try expectHyphenation(french, "au-jour-d'hui", .{});
    try expectHyphenation(french, "au-jour-d\u{2019}hui", .{});
}

test "a letter of another alphabet stays in its word and matches no pattern" {
    const english = hyphenz.table(.en_us);
    try testing.expectEqual(Table.other, english.classOf('è'));
    try testing.expectEqual(Table.other, english.classOf('я'));
    try testing.expectEqual(0, english.classOf('7'));
    try testing.expectEqual(0, english.classOf(0xad));
    // TeX breaks these so, and so do libhyphen and mapped_hyph. Were `è` the
    // end of a word, "megal" would break as a word of its own.
    try expectHyphenation(english, "am-père", .{});
    try expectHyphenation(english, "megalè", .{});
    try expectHyphenation(english, "me-gal7è", .{});
    // It counts as a letter before and after a break.
    try expectHyphenation(english, "naïve", .{});
    try expectHyphenation(english, "en-cy-clopæ-dia", .{});

    // Turkish has no x, and a capital of another alphabet is a letter too.
    const turkish = hyphenz.table(.tr);
    try testing.expectEqual(Table.other, turkish.classOf('x'));
    try testing.expectEqual(Table.other, turkish.classOf('X'));
    try expectHyphenation(turkish, "ta-xi", .{});
    const german = hyphenz.table(.de_1996);
    try expectHyphenation(german, "Łó-dź", .{});
    try expectHyphenation(german, "croû-ton", .{});
}

test "bytes that are no UTF-8 are no letters" {
    const english = hyphenz.table(.en_us);
    try expectHyphenation(english, "\xff", .{});
    try expectHyphenation(english, "hy-phen-ation\xffex-am-ple", .{});
    try expectHyphenation(english, "hy-phen-ation\xc3", .{});
    try expectHyphenation(english, "\x80hy-phen-ation", .{});
    // A letter spelled with more bytes than it takes is no letter.
    try expectHyphenation(english, "hy-phen\xc1\xa1tion", .{});
    try expectHyphenation(english, "hy-phen\xe0\x81\xa1tion", .{});
    try expectHyphenation(english, "ex-am-ple\xf0\x9f\x98\x80ex-am-ple", .{});
    try expectHyphenation(english, "ex-am-ple\xf0\x9f\x98", .{});
}

test "a word of a megabyte" {
    const gpa = testing.allocator;
    const english = hyphenz.table(.en_us);
    const unit = "hyphenation";
    const word = try gpa.alloc(u8, 1 << 20);
    defer gpa.free(word);
    for (word, 0..) |*byte, index| byte.* = unit[index % unit.len];

    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const source = sourceOf("en-us");
    const reference: Reference = try .init(arena, .{
        .patterns = source.patterns,
        .exceptions = source.exceptions,
        .min_before = source.min_before,
        .min_after = source.min_after,
    });
    var wanted: std.ArrayList(usize) = .empty;
    // The plain implementation looks up every part of a word, so it gets
    // the first thousand letters, which is sixteen windows.
    const head = 1000;
    try reference.hyphenate(arena, word[0..head], .{}, &wanted);

    var breaks = english.hyphenate(word, .{});
    var count: usize = 0;
    var last: usize = 0;
    while (breaks.next()) |offset| {
        try testing.expect(offset > last and offset < word.len);
        // Far from the end of the word, the breaks of its start are those
        // of the whole.
        if (offset < head - Table.window_len) try testing.expectEqual(wanted.items[count], offset);
        last = offset;
        count += 1;
    }
    // Each "hyphenation" breaks at least once.
    try testing.expect(count > word.len / unit.len);

    // A megabyte that holds no letter has no break.
    @memset(word, '7');
    breaks = english.hyphenate(word, .{});
    try testing.expectEqual(null, breaks.next());
    @memset(word, 0xff);
    breaks = english.hyphenate(word, .{});
    try testing.expectEqual(null, breaks.next());
}

test "an iterator starts again after reset" {
    const english = hyphenz.table(.en_us);
    var breaks = english.hyphenate("hyphenation", .{});
    try testing.expectEqual(2, breaks.next());
    try testing.expectEqual(6, breaks.next());
    breaks.reset();
    try testing.expectEqual(2, breaks.next());
    try testing.expectEqual(6, breaks.next());
    try testing.expectEqual(null, breaks.next());
    try testing.expectEqual(null, breaks.next());
}

test "a language is found from a tag as a browser finds it" {
    const expect = struct {
        fn expect(wanted: ?hyphenz.Language, tag: []const u8) !void {
            testing.expectEqual(wanted, hyphenz.lookup(tag)) catch |err| {
                std.debug.print("the tag was {s}\n", .{tag});
                return err;
            };
        }
    }.expect;
    try expect(.en_us, "en-US");
    try expect(.en_us, "en_US");
    try expect(.en_us, "en");
    try expect(.en_us, "EN");
    try expect(.en_gb, "en-GB");
    try expect(.en_us, "en-AU");
    try expect(.en_us, "en-Latn-US");
    try expect(.en_us, "en-US-u-ca-gregory");
    try expect(.de_1996, "de");
    try expect(.de_1996, "de-DE");
    try expect(.de_1996, "de-AT");
    try expect(.de_1996, "de-CH");
    try expect(.de_1996, "de-1996");
    try expect(.de_1996, "de-DE-1996");
    try expect(.de_1901, "de-1901");
    try expect(.de_1901, "de-AT-1901");
    try expect(.de_ch_1901, "de-CH-1901");
    try expect(.el_monoton, "el");
    try expect(.el_monoton, "el-GR");
    try expect(.el_polyton, "el-polyton");
    try expect(.grc, "grc");
    try expect(.nb, "nb-NO");
    try expect(.nb, "no");
    try expect(.nn, "nn");
    try expect(.sr_cyrl, "sr");
    try expect(.sr_cyrl, "sr-Cyrl-RS");
    try expect(.sh_latn, "sr-Latn");
    try expect(.sh_latn, "sr-Latn-RS");
    try expect(.hr, "hr-HR");
    try expect(.pt, "pt-BR");
    try expect(.zh_latn_pinyin, "zh-Latn-pinyin");
    try expect(.mul_ethi, "am");
    try expect(.la, "la");
    try expect(.la_x_classic, "la-x-classic");
    try expect(.ru, "ru-RU");
    try expect(null, "");
    try expect(null, "zh");
    try expect(null, "zh-CN");
    try expect(null, "ja");
    try expect(null, "x-private");
    try expect(null, "-");
    try expect(null, "e");
    try expect(null, "en-abcdefgh-abcdefgh-abcdefgh-abcdefgh-abcdefgh-abcdefgh-abcdefgh-abcdefgh");

    try testing.expectEqualStrings("de-ch-1901", hyphenz.tag(.de_ch_1901));
    inline for (@typeInfo(hyphenz.Language).@"enum".field_names) |name| {
        const language = @field(hyphenz.Language, name);
        try expect(language, hyphenz.tag(language));
    }
}

fn sourceOf(tag: []const u8) sources.Source {
    for (sources.all) |source| {
        if (std.mem.eql(u8, source.tag, tag)) return source;
    }
    unreachable;
}

fn compilerSource(source: sources.Source) compiler.Source {
    return .{
        .patterns = source.patterns,
        .exceptions = source.exceptions,
        .min_before = source.min_before,
        .min_after = source.min_after,
        .has_dotless_i = source.has_dotless_i,
    };
}

test "the build's table of every language is what the compiler makes, and it is valid" {
    const gpa = testing.allocator;
    for (sources.all, 0..) |source, index| {
        const language: hyphenz.Language = @fromBackingInt(@intCast(index));
        try testing.expectEqualStrings(source.tag, hyphenz.tag(language));
        const bytes = try compiler.compile(gpa, compilerSource(source));
        defer gpa.free(bytes);
        const checked: Table = try .init(bytes);
        const embedded = hyphenz.table(language);
        try testing.expectEqualSlices(u8, checked.slots, embedded.slots);
        try testing.expectEqualSlices(u8, checked.ops, embedded.ops);
        try testing.expectEqualSlices(u8, checked.classes, embedded.classes);
        try testing.expectEqualSlices(u8, checked.intervals, embedded.intervals);
        try testing.expectEqual(source.min_before, embedded.min_before);
        try testing.expectEqual(source.min_after, embedded.min_after);
    }
}

/// Makes the words that one language is checked with: each exception, the
/// letters of each pattern, and runs of patterns one after another, some of
/// them longer than a window, some in capitals and some with a character
/// between them that is no letter.
const WordList = struct {
    arena: std.mem.Allocator,
    random: std.Random,
    /// The letters of each pattern and exception, with no `.` and no digit.
    pieces: std.ArrayList([]const u8),

    fn init(arena: std.mem.Allocator, random: std.Random, source: sources.Source) !WordList {
        var pieces: std.ArrayList([]const u8) = .empty;
        for ([_][]const u8{ source.patterns, source.exceptions }) |text| {
            var lines = std.mem.tokenizeAny(u8, text, "\r\n");
            while (lines.next()) |line| {
                var piece: std.ArrayList(u8) = .empty;
                for (line) |byte| switch (byte) {
                    '0'...'9', '.', '-' => {},
                    else => try piece.append(arena, byte),
                };
                if (piece.items.len != 0) try pieces.append(arena, piece.items);
            }
        }
        return .{ .arena = arena, .random = random, .pieces = pieces };
    }

    /// Returns the word for `index`, which is a piece for each of the first
    /// indices and made of several after them.
    fn word(list: *WordList, index: usize) ![]const u8 {
        const pieces = list.pieces.items;
        if (index < pieces.len) return pieces[index];
        var made: std.ArrayList(u8) = .empty;
        const random = list.random;
        const count: usize = switch (random.uintLessThan(u8, 16)) {
            0 => random.intRangeAtMost(usize, 20, 60),
            1...3 => random.intRangeAtMost(usize, 6, 20),
            else => random.intRangeAtMost(usize, 1, 5),
        };
        const style = random.uintLessThan(u8, 8);
        for (0..count) |_| {
            const piece = pieces[random.uintLessThan(usize, pieces.len)];
            if (style == 0 or (style == 1 and made.items.len == 0)) {
                var characters = (try std.unicode.Utf8View.init(piece)).iterator();
                var first = true;
                while (characters.nextCodepoint()) |character| {
                    var buffer: [4]u8 = undefined;
                    const capital = if (style == 0 or first) Reference.upper(character) else character;
                    try made.appendSlice(list.arena, buffer[0..try std.unicode.utf8Encode(capital, &buffer)]);
                    first = false;
                }
            } else try made.appendSlice(list.arena, piece);
            if (random.uintLessThan(u8, 24) == 0) {
                // What is no letter, and letters that few alphabets have.
                const between = [_][]const u8{ "-", "7", "\u{ad}", "'", " ", "\u{2019}", "😀", ".", "è", "я", "q", "Ω", "\u{301}", "中" };
                try made.appendSlice(list.arena, between[random.uintLessThan(usize, between.len)]);
            }
        }
        return made.items;
    }
};

/// Checks the table of one language against the plain implementation on
/// `extra` made words and on every pattern and exception.
fn expectLikeReference(gpa: std.mem.Allocator, source: sources.Source, table: *const Table, extra: usize) !void {
    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var word_arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer word_arena_state.deinit();

    const reference: Reference = try .init(arena, compilerSource(source));
    var prng: std.Random.DefaultPrng = .init(std.hash.Wyhash.hash(0, source.tag));
    var list: WordList = try .init(arena, prng.random(), source);
    const all_options = [_]Table.Options{
        .{},
        .{ .min_before = 1, .min_after = 1 },
        .{ .min_before = 3, .min_after = 4, .min_letters = 9 },
    };
    for (0..list.pieces.items.len + extra) |index| {
        defer _ = word_arena_state.reset(.retain_capacity);
        const word_arena = word_arena_state.allocator();
        list.arena = word_arena;
        const word = try list.word(index);
        const options = all_options[index % all_options.len];

        var wanted: std.ArrayList(usize) = .empty;
        try reference.hyphenate(word_arena, word, options, &wanted);
        var found: std.ArrayList(usize) = .empty;
        var breaks = table.hyphenate(word, options);
        while (breaks.next()) |offset| try found.append(word_arena, offset);
        testing.expectEqualSlices(usize, wanted.items, found.items) catch |err| {
            std.debug.print("the language was {s} and the word {s}\n", .{ source.tag, word });
            return err;
        };
    }
}

test "the fast implementation breaks every word of every language's list as the plain one does" {
    for (sources.all, 0..) |source, index| {
        try expectLikeReference(testing.allocator, source, hyphenz.table(@fromBackingInt(@intCast(index))), 1500);
    }
}

test "a damaged table is refused or searched within its bounds" {
    const gpa = testing.allocator;
    const good = try compiler.compile(gpa, compilerSource(sourceOf("en-us")));
    defer gpa.free(good);
    try testing.expectError(error.InvalidTable, Table.init(good[0 .. good.len - 1]));
    try testing.expectError(error.InvalidTable, Table.init(good[0..10]));
    try testing.expectError(error.InvalidTable, Table.init(""));

    const bytes = try gpa.dupe(u8, good);
    defer gpa.free(bytes);
    var prng: std.Random.DefaultPrng = .init(1);
    const random = prng.random();
    var refused: usize = 0;
    for (0..2000) |_| {
        @memcpy(bytes, good);
        for (0..random.intRangeAtMost(usize, 1, 4)) |_| {
            bytes[random.uintLessThan(usize, bytes.len)] = random.int(u8);
        }
        const table = Table.init(bytes) catch {
            refused += 1;
            continue;
        };
        for ([_][]const u8{ "hyphenation", "supercalifragilisticexpialidocious", "a", "zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz" }) |word| {
            var breaks = table.hyphenate(word, .{});
            var last: usize = 0;
            while (breaks.next()) |offset| {
                try testing.expect(offset > last and offset < word.len);
                last = offset;
            }
        }
    }
    try testing.expect(refused > 0);
}

test "no bytes crash a search" {
    try testing.fuzz({}, fuzzWord, .{});
}

fn fuzzWord(_: void, smith: *testing.Smith) !void {
    var buffer: [4096]u8 = undefined;
    const word = buffer[0..smith.slice(&buffer)];
    const language: hyphenz.Language = smith.value(hyphenz.Language);
    const table = hyphenz.table(language);
    const options: Table.Options = .{
        .min_before = smith.value(?u8),
        .min_after = smith.value(?u8),
        .min_letters = smith.value(u8),
    };
    var breaks = table.hyphenate(word, options);
    var last: usize = 0;
    var count: usize = 0;
    while (breaks.next()) |offset| {
        // A break stands inside the word, after the break before it, and
        // before a byte that starts a character.
        try testing.expect(offset > last and offset < word.len);
        try testing.expect(word[offset] & 0xc0 != 0x80);
        last = offset;
        count += 1;
    }
    try testing.expect(count <= word.len);

    // Where the bytes are UTF-8, the plain implementation agrees.
    if (!std.unicode.utf8ValidateSlice(word)) return;
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    // The smallest languages, since the plain implementation reads the
    // whole of a language's patterns before its first word.
    const small = [_][]const u8{ "eu", "fi", "la", "it", "tr", "hi", "el-monoton" };
    const source = sourceOf(small[smith.index(small.len)]);
    const reference: Reference = try .init(arena, compilerSource(source));
    var wanted: std.ArrayList(usize) = .empty;
    try reference.hyphenate(arena, word, options, &wanted);
    var found: std.ArrayList(usize) = .empty;
    breaks = hyphenz.table(hyphenz.lookup(source.tag).?).hyphenate(word, options);
    while (breaks.next()) |offset| try found.append(arena, offset);
    try testing.expectEqualSlices(usize, wanted.items, found.items);
}

test "no patterns crash the compiler, and its table breaks as the plain implementation does" {
    try testing.fuzz({}, fuzzPatterns, .{});
}

fn fuzzPatterns(_: void, smith: *testing.Smith) !void {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();

    // Patterns and words over few letters, so that the words meet the
    // patterns often.
    const letters = [_][]const u8{ "a", "b", "c", "é", "я", "ก", "A", "É" };
    var patterns: std.ArrayList(u8) = .empty;
    var exceptions: std.ArrayList(u8) = .empty;
    while (!smith.eos()) {
        const is_exception = smith.valueRangeAtMost(u8, 0, 7) == 0;
        const text = if (is_exception) &exceptions else &patterns;
        if (!is_exception and smith.value(bool)) try text.append(arena, '.');
        for (0..smith.valueRangeAtMost(u8, 1, 12)) |_| {
            if (smith.value(bool)) try text.append(arena, if (is_exception) '-' else '0' + smith.valueRangeAtMost(u8, 0, 9));
            try text.appendSlice(arena, letters[smith.index(letters.len)]);
        }
        if (!is_exception and smith.value(bool)) try text.append(arena, '.');
        try text.append(arena, '\n');
    }
    const source: compiler.Source = .{
        .patterns = patterns.items,
        .exceptions = exceptions.items,
        .min_before = smith.valueRangeAtMost(u8, 0, 3),
        .min_after = smith.valueRangeAtMost(u8, 0, 3),
    };
    const bytes = try compiler.compile(arena, source);
    const table: Table = try .init(bytes);
    const reference: Reference = try .init(arena, source);

    var word: std.ArrayList(u8) = .empty;
    for (0..smith.valueRangeAtMost(u8, 0, 200)) |_| {
        const all = letters ++ [_][]const u8{ "-", "z" };
        try word.appendSlice(arena, all[smith.index(all.len)]);
    }
    var wanted: std.ArrayList(usize) = .empty;
    try reference.hyphenate(arena, word.items, .{}, &wanted);
    var found: std.ArrayList(usize) = .empty;
    var breaks = table.hyphenate(word.items, .{});
    while (breaks.next()) |offset| try found.append(arena, offset);
    try testing.expectEqualSlices(usize, wanted.items, found.items);
}

test "no bytes crash the reading of a table" {
    try testing.fuzz({}, fuzzTable, .{});
}

fn fuzzTable(_: void, smith: *testing.Smith) !void {
    // A small table with a few of its bytes changed gets past the checks
    // far more often than bytes from nowhere do.
    const good = tables.bytes[@backingInt(hyphenz.Language.fi)];
    var buffer: [8192]u8 = undefined;
    const bytes = buffer[0..good.len];
    @memcpy(bytes, good);
    while (!smith.eos()) bytes[smith.index(bytes.len)] = smith.value(u8);
    const table = Table.init(bytes) catch return;

    var word_buffer: [256]u8 = undefined;
    const word = word_buffer[0..smith.slice(&word_buffer)];
    var breaks = table.hyphenate(word, .{});
    var last: usize = 0;
    while (breaks.next()) |offset| {
        try testing.expect(offset > last and offset < word.len);
        last = offset;
    }
}
