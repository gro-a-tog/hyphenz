# hyphenz

A Zig hyphenation library. It finds the places where a word may break at
the end of a line, using Liang's algorithm and TeX's hyph-utf8 patterns
for 81 languages.

The build compiles the patterns of the languages you choose into constant
tables, so a program does no setup before its first word. A search
allocates no memory, reads the word in place, and returns the breaks as
byte offsets, one at a time. hyphenz has no dependencies.

hyphenz follows Zig master. This version is tested with 0.18.0-dev.1936
([x86_64 Linux](https://ziglang.org/builds/zig-x86_64-linux-0.18.0-dev.1936+475c4cee8.tar.xz)),
the newest build on ziglang.org on 2026-12-22. Builds from
0.18.0-dev.1977 on renamed `std.lang.assert`, so this version does
not build with them yet.

## Features

- **81 languages.** Every language that has patterns in TeX's hyph-utf8
  collection. The pattern files are unmodified, and 20 languages also
  have TeX's lists of exceptions.
- **Compiled at build time.** You name the languages in your build. Each
  one becomes a field of the enum `hyphenz.Language`, and naming a
  language you left out is a compile error.
- **Small tables.** Each language compiles to one automaton in one array.
  English takes 25,954 bytes and German 156,711.
- **Safe on any input.** A search never fails. Invalid UTF-8 and words of
  any length are fine.
- **Tables from files.** A program can also ship tables as files and load
  them at run time. `Table.init` validates every byte, so a damaged file
  cannot make a search read out of bounds.
- **Language tags.** `hyphenz.lookup` finds a language from a BCP 47 tag
  such as `de-CH`, the way a browser does.
- **CSS limits.** Options set the minimum number of letters before and
  after a break, and the minimum word length. They are the three values of
  CSS's `hyphenate-limit-chars`.

## Install

```sh
zig fetch --save git+https://github.com/gro-a-tog/hyphenz#<commit>
```

```zig
// build.zig
const hyphenz = b.dependency("hyphenz", .{
    .target = target,
    .optimize = optimize,
    .languages = @as([]const []const u8, &.{ "en-us", "de-1996" }),
});
exe.root_module.addImport("hyphenz", hyphenz.module("hyphenz"));
```

The `languages` option lists the languages to embed, by their tags in the
[table of languages](#languages), or `all` for every one. A build that
names none embeds none.

`hyphenz.Language` then has one field for each language you named: its
tag with `_` for `-`, such as `.en_us` and `.de_1996`. To remove a
language from every build of the library, delete its line in
`languages.zig`.

## Usage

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

`hyphenz.table` returns the table of an embedded language, and
`Table.hyphenate` returns an iterator over a word's breaks. Each call to
`next` returns the byte offset of the letter that follows a break, in
increasing order, and null at the end.

This example is `examples/readme.zig`. `zig build test` runs it and checks
that this README shows it unchanged.

## Loading tables at run time

A program that ships its languages as files gets them from the same
dependency. This installs the English table beside the program:

```zig
// build.zig
const en_us = hyphenz.namedLazyPath("en-us.hyz");
b.getInstallStep().dependOn(&b.addInstallFile(en_us, "share/hyphenz/en-us.hyz").step);
```

Only the languages in the `languages` option have such a file. In this
repository, `zig build -Dlanguages=en-us` installs the same file as
`zig-out/share/hyphenz/en-us.hyz`.

The program loads the bytes with `Table.init`, which checks every byte
once. After that check, no table can make a search read out of bounds.
`Table.initUnchecked` checks only the header, for bytes the program
trusts. [docs/format.md](docs/format.md) describes the table format.

`zig build` also installs `hyphenz-compile`, the program that turns a
pattern file into a table. A project with patterns of its own can run it:

```sh
hyphenz-compile [--exceptions <file>] [--dotless-i] --min-before <n> --min-after <n> <patterns> <table>
```

## Build and test

| Command | What it does |
|---|---|
| `zig build test` | Runs the tests. They check every language against the plain implementation of Liang's algorithm in `src/reference.zig`, check words whose TeX hyphenation is known, run the fuzz tests, and run the README example. |
| `zig build test --fuzz` | Fuzzes the search, the table compiler and `Table.init` until stopped. |
| `zig build test -Dtest-filter=<text>` | Runs only the tests whose name contains `<text>`. |
| `zig build -Dlanguages=<tag>` | Installs `hyphenz-compile`, and the table of each named language as `share/hyphenz/<tag>.hyz`. |
| `zig build hyphenate -- <tag> <word>...` | Prints each word with its breaks. The program embeds every language. |
| `zig build unicode -- <UnicodeData.txt>` | Generates `src/compiler/case.zig` and `src/letters/bounds.zig` again from the Unicode Character Database. |
| `bench/run.sh [runs]` | Runs the benchmark. See [docs/benchmarks.md](docs/benchmarks.md). |

## How words are split

`Table.hyphenate` takes UTF-8 text. It splits the text into words by
these rules.

- **A word is a run of letters.** A letter is any character in Unicode's
  general categories L and M, letters and marks. Any other character ends
  the word, such as a digit, a bracket, a comma or a space. Each run is
  hyphenated on its own, and the minimum number of letters before and
  after a break counts within the run. So you can pass text as it stands
  between two spaces, such as `(hyphenation),`, without stripping
  punctuation. TeX splits words the same way.
- **Capitals break like their lowercase letters.** The table maps capitals
  itself, by Unicode's simple lowercase mapping, so the word is never
  copied. In Turkish, `I` maps to the dotless `ı`.
- **Letters from outside the language stay in the word.** English
  patterns have no `è`, so no pattern matches it in "ampère". It still
  counts as a letter, and the word breaks as `am-père`. TeX, libhyphen and
  mapped_hyph do the same.
- **A hyphen ends a word in most languages.** Each part of `well-known` is
  hyphenated on its own, and a break after the hyphen is for the line
  breaker to decide. The patterns for Afrikaans, Belarusian, Kazakh,
  Portuguese, Russian, Turkmen and Ukrainian contain `-` as a letter.
  In those languages the patterns decide where such a word breaks, and a
  break may fall next to the hyphen. If you draw a hyphen at each break,
  skip it where the text already has one.
- **An apostrophe is a letter where the patterns contain one.** This holds
  for `'` and `’` in French, Italian, Greek, Afrikaans, Albanian,
  Belarusian, Friulan, Occitan, Piedmontese and Ukrainian, where
  `l'apostrophe` is one word. In other languages an apostrophe ends the
  word, so `hyphenation's` breaks like `hyphenation`.
- **A soft hyphen ends a word.** Like a digit or a space, it is not a
  letter. In CSS, a word that contains a soft hyphen may break only at its
  soft hyphens, so a caller that follows CSS does not pass such a word to
  hyphenz.
- **Invalid UTF-8 is not an error.** Invalid bytes count as non-letters.
  So do characters outside the Basic Multilingual Plane, since no language
  in the collection uses one. No input makes a search fail, and a word may
  be any length.
- **The patterns use Unicode's composed form, NFC.** A letter written in
  decomposed form, as a base letter and a combining mark, counts as two
  letters, and the patterns, which hold the composed letter, do not match
  it. Normalize text to NFC first.

## Options

`Table.Options` has three fields. Together they are the three values of
CSS's `hyphenate-limit-chars`.

| Field | Default | Meaning |
|---|---|---|
| `min_before` | the language's own, TeX's `\lefthyphenmin` | The minimum number of letters before a break. |
| `min_after` | the language's own, TeX's `\righthyphenmin` | The minimum number of letters after a break. |
| `min_letters` | 0 | The minimum number of letters a word needs to break at all. |

The [table of languages](#languages) lists each language's own minimums.

## Language tags

`hyphenz.lookup` takes a BCP 47 tag, as HTML's `lang` attribute gives it,
and finds a language as a browser does. It ignores case and accepts `_` in
place of `-`. It tries the whole tag first. Then it removes the last part
and tries again, until a tag matches. Before it removes a region, it also
tries the tag without the region, so `de-AT-1901` finds `de-1901`. It
returns null when the program embeds no matching language.

Where TeX has several sets of patterns for a language, the plain tag means
the current one: `en` is `en-us`, `de` and `de-CH` are `de-1996`, `el` is
`el-monoton`, `no` is `nb`, and `sr` is `sr-cyrl`. When the program does
not embed that one, the tag finds another that it does embed, so `en`
finds `en-gb` in a program that embeds only British English. `src/root.zig`
has the full list.

## Performance

`bench/run.sh` compares hyphenz with hypher 0.1.8, mapped_hyph 0.4.3 and
libhyphen 2.8.9 on English, German and Russian words. In the run of
2026-12-13, hyphenz took the least time and the fewest instructions per
word on all six word lists. The other libraries took 1.7 to 4.8 times as
long. hyphenz's tables for the three languages were also the smallest.

hyphenz loses in two places:

- `Table.init` checks a table loaded from a file before the first word,
  which took 15 to 269 microseconds. mapped_hyph reads only the headers of
  its file. An embedded table needs no check.
- hypher's tables are smaller for 24 of its 48 languages, by 4 to 2,911
  bytes. All of those but Bulgarian and Polish are under 5,000 bytes.
  Over all 48, hyphenz's tables take 14 percent fewer bytes.

[docs/benchmarks.md](docs/benchmarks.md) has the tables, the method and
the reasons.

## Unicode data

Two files come from `UnicodeData.txt` of Unicode 17.0.0, generated by
`tools/unicode.zig`:

- `src/compiler/case.zig`, the lowercase mapping that the table compiler
  uses.
- `src/letters/bounds.zig`, which says which characters are letters. It is
  the one table that every program carries, 1,620 bytes.

Both files are in the repository, so building the library reads no
Unicode data. `zig build unicode -- UnicodeData.txt` generates them again
from a newer release. Each file records the SHA-256 of the file it came
from.

## Languages

The patterns are TeX's hyph-utf8 files, unmodified, under `patterns/`.
`patterns/README.md` names the commit they come from.

Each language has its own license, which `patterns/tex/hyph-<tag>.tex`
states in full. A program that embeds a language's patterns, even
compiled, must follow that language's license. Where a row names several
licenses, the file offers a choice.

The last two columns are the minimum number of letters TeX leaves before
and after a break.

| Tag | Language | License | Before | After |
|---|---|---|---|---|
| `af` | Afrikaans | MIT | 1 | 2 |
| `as` | Assamese | MIT, LGPL 3 or later, or GPL 3 or later | 1 | 1 |
| `be` | Belarusian | MIT | 2 | 2 |
| `bg` | Bulgarian | BSD-like, in the file | 2 | 2 |
| `bn` | Bengali | MIT, LGPL 3 or later, or GPL 3 or later | 1 | 1 |
| `ca` | Catalan | LPPL 1 or later | 2 | 2 |
| `cop` | Coptic | MIT | 1 | 1 |
| `cs` | Czech | GPL 2 or later | 2 | 3 |
| `cu` | Church Slavonic | MIT | 1 | 2 |
| `cy` | Welsh | LPPL 1.0 or later, or MIT | 2 | 3 |
| `da` | Danish | LPPL 1.3 or later, or MIT | 2 | 2 |
| `de-1901` | German, traditional spelling | MIT | 2 | 2 |
| `de-1996` | German, reformed spelling | MIT | 2 | 2 |
| `de-ch-1901` | German, traditional Swiss spelling | MIT | 2 | 2 |
| `el-monoton` | Modern Greek, monotonic spelling | LPPL or MIT | 1 | 1 |
| `el-polyton` | Modern Greek, polytonic spelling | LPPL or MIT | 1 | 1 |
| `en-gb` | English, British spelling | MIT | 2 | 3 |
| `en-us` | English, American spelling | all-permissive, in the file | 2 | 3 |
| `eo` | Esperanto | LPPL 1 or later | 2 | 2 |
| `es` | Spanish | MIT | 2 | 2 |
| `et` | Estonian | MIT or LPPL 1.3 or later | 2 | 3 |
| `eu` | Basque | Unicode-style data licence, in the file | 2 | 2 |
| `fi-x-school` | Finnish, school hyphenation | MIT | 1 | 1 |
| `fi` | Finnish | "Patterns may be freely distributed" | 2 | 2 |
| `fr` | French | MIT | 2 | 2 |
| `fur` | Friulan | MIT or LPPL 1.3 or later | 2 | 2 |
| `ga` | Irish | GPL 2 or later, or MIT | 2 | 3 |
| `gl` | Galician | Unlicense | 2 | 2 |
| `grc` | Ancient Greek | LPPL or MIT | 1 | 1 |
| `gu` | Gujarati | MIT, LGPL 3 or later, or GPL 3 or later | 1 | 1 |
| `hi` | Hindi | MIT, LGPL 3 or later, or GPL 3 or later | 1 | 1 |
| `hr` | Croatian | LPPL 1 or later, or a Unicode-style data licence in the file | 2 | 2 |
| `hsb` | Upper Sorbian | LPPL 1.3 or later | 2 | 2 |
| `hu` | Hungarian | MPL 1.1, GPL 2.0 or LGPL 2.1 | 2 | 2 |
| `hy` | Armenian | LGPL, linked as version 3 | 1 | 2 |
| `ia` | Interlingua | LPPL 1.3 | 2 | 2 |
| `id` | Bahasa Indonesia, Indonesian | GPL 2 | 2 | 2 |
| `is` | Icelandic | LPPL 1.2 or later | 2 | 2 |
| `it` | Italian | LPPL 1.3 or later, or MIT | 2 | 2 |
| `ka` | Georgian | MIT | 1 | 2 |
| `kk` | Kazakh | public domain | 2 | 2 |
| `kmr` | Kurmanji, Northern Kurdish | LPPL 1.3 | 2 | 2 |
| `kn` | Kannada | MIT, LGPL 3 or later, or GPL 3 or later | 1 | 1 |
| `la-x-classic` | Classical Latin | MIT | 2 | 2 |
| `la-x-liturgic` | Liturgical Latin | MIT | 2 | 2 |
| `la` | Latin | MIT or LPPL 1 or later | 2 | 2 |
| `lt` | Lithuanian | MIT | 2 | 2 |
| `lv` | Latvian | LGPL 2.1, or GPL 2 or later | 2 | 2 |
| `mk` | Macedonian | GPL | 2 | 2 |
| `ml` | Malayalam | MIT, LGPL 3 or later, or GPL 3 or later | 1 | 1 |
| `mn-cyrl` | Mongolian, Cyrillic script | LPPL 1.3 or later, or MIT | 2 | 2 |
| `mr` | Marathi | MIT, LGPL 3 or later, or GPL 3 or later | 1 | 1 |
| `mul-ethi` | Multiple languages using the Ethiopic script | MIT | 1 | 1 |
| `nb` | Norwegian Bokmål, bokmål, norsk bokmål | all-permissive, in the file | 2 | 2 |
| `nl` | Dutch | MIT | 2 | 2 |
| `nn` | Norwegian Nynorsk, nynorsk | all-permissive, in the file | 2 | 2 |
| `oc` | Occitan | MIT or LPPL 1 or later | 2 | 2 |
| `or` | Odia, Oriya | MIT, LGPL 3 or later, or GPL 3 or later | 1 | 1 |
| `pa` | Panjabi, Punjabi | MIT, LGPL 3 or later, or GPL 3 or later | 1 | 1 |
| `pi` | Pāli | MIT | 1 | 2 |
| `pl` | Polish | MIT, or public domain under Knuth's condition in the file | 2 | 2 |
| `pms` | Piedmontese | MIT or LPPL 1.3 or later | 2 | 2 |
| `pt` | Portuguese | BSD 3-clause | 2 | 3 |
| `rm` | Romansh | MIT or LPPL 1.3 or later | 2 | 2 |
| `ro` | Romanian | none stated | 2 | 2 |
| `ru` | Russian | LPPL 1.2 or later | 2 | 2 |
| `sa` | Sanskrit | "You may freely use, copy, modify and/or distribute this file" | 1 | 3 |
| `sh-cyrl` | Serbocroatian, Cyrillic script | LPPL 1 or later | 2 | 2 |
| `sh-latn` | Serbocroatian, Latin script | LPPL 1 or later | 2 | 2 |
| `sk` | Slovak | MIT | 2 | 3 |
| `sl` | Slovenian | LPPL 1 or later, or MIT | 2 | 2 |
| `sq` | Albanian | MIT | 2 | 2 |
| `sr-cyrl` | Serbian, Cyrillic script | GPL | 2 | 2 |
| `sv` | Swedish | LPPL 1.2 or later | 2 | 2 |
| `ta` | Tamil | MIT, LGPL 3 or later, or GPL 3 or later | 1 | 1 |
| `te` | Telugu | MIT, LGPL 3 or later, or GPL 3 or later | 1 | 1 |
| `th` | Thai | LPPL 1.3 or later | 2 | 3 |
| `tk` | Turkmen | MIT | 2 | 2 |
| `tr` | Turkish | LPPL 1 or later | 2 | 2 |
| `uk` | Ukrainian | MIT or LPPL | 2 | 2 |
| `zh-latn-pinyin` | Mandarin Chinese, pinyin transliteration | MIT | 1 | 2 |
## License

hyphenz is under the MIT license. See [LICENSE](LICENSE). The patterns
keep their own licenses, listed in the [table of languages](#languages).
