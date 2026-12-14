# hyphenz

```zig
const std = @import("std");
const hyphenz = @import("hyphenz");

test "where a word may break" {
    // A language the build embeds is a field of `hyphenz.Language`, and its
    // table is constant data.
    const english = hyphenz.table(.en_us);
    var breaks = english.hyphenate("hyphenation", .{});
    try std.testing.expectEqual(2, breaks.next()); // hy-phenation
    try std.testing.expectEqual(6, breaks.next()); // hyphen-ation
    try std.testing.expectEqual(null, breaks.next());
}

test "a language from the tag of a document" {
    // `lang="de-CH"` finds German, as it does in a browser.
    const language = hyphenz.lookup("de-CH") orelse return error.NoPatterns;
    try std.testing.expectEqual(.de_1996, language);

    const word = "Silbentrennung";
    var buffer: [32]u8 = undefined;
    var shown: std.ArrayList(u8) = .initBuffer(&buffer);
    var start: usize = 0;
    var breaks = hyphenz.table(language).hyphenate(word, .{});
    while (breaks.next()) |offset| {
        shown.appendSliceAssumeCapacity(word[start..offset]);
        shown.appendAssumeCapacity('-');
        start = offset;
    }
    shown.appendSliceAssumeCapacity(word[start..]);
    try std.testing.expectEqualStrings("Sil-ben-tren-nung", shown.items);
}

test "the fewest letters around a break" {
    // CSS's `hyphenate-limit-chars: 5 3 3`.
    const english = hyphenz.table(.en_us);
    var breaks = english.hyphenate("example", .{ .min_letters = 5, .min_before = 3, .min_after = 3 });
    try std.testing.expectEqual(4, breaks.next()); // exam-ple, and not ex-ample
    try std.testing.expectEqual(null, breaks.next());
}

test "a table read at run time" {
    // A program that ships its languages as files maps one and checks it
    // once. Here the bytes come from the build.
    const bytes = @embedFile("en-us.hyz");
    const table: hyphenz.Table = try .init(bytes);
    var breaks = table.hyphenate("table", .{});
    try std.testing.expectEqual(2, breaks.next()); // ta-ble, an exception of TeX's
    try std.testing.expectEqual(null, breaks.next());
}
```
