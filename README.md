# hyphenz

hyphenz finds the places where a word may break at the end of a line. It is Liang's algorithm with the patterns of TeX, 81 languages of them, in Zig, with no dependency.

The build compiles the patterns of the languages a program names into constant tables, so a running program does nothing before its first word. A search allocates nothing, reads the word where it lies, and hands back byte offsets one by one.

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

## In a build

Fetch the package, and name the languages to embed where the build asks for it. A build that names none embeds none.

```zig
const hyphenz = b.dependency("hyphenz", .{
    .target = target,
    .optimize = optimize,
    .languages = @as([]const []const u8, &.{ "en-us", "de-1996" }),
});
exe.root_module.addImport("hyphenz", hyphenz.module("hyphenz"));
```

`hyphenz.Language` is then an enum of those languages, `hyphenz.table(.en_us)` is the table of one, and a language the build left out fails to compile. `hyphenz.lookup` finds a language from a tag at run time and returns null for one the program does not embed.

A program that ships its languages as files beside itself takes them from the same dependency, as `hyphenz.namedLazyPath("en-us.hyz")`, or from `zig build -Dlanguages=en-us`, which installs `share/hyphenz/en-us.hyz`. It reads one with `Table.init`, which checks every byte once, so that no table from a file can make a search read out of bounds. `Table.initUnchecked` skips the check for bytes the program trusts.

The tags are those of `languages.zig`, and `-Dlanguages=all` takes every one. To leave a language out of the library for good, delete its line there.

## What a word is

`Table.hyphenate` takes UTF-8 and returns an iterator. Each `next` gives the byte offset of a letter that a break may stand before, in rising order.

- **A run of letters is a word.** A character that is no letter ends it: a digit, a bracket, a comma, a space. Each run breaks as a word of its own, and the fewest letters before and after a break count within it. So a caller passes what stands between two spaces as it is, such as `(hyphenation),`, and strips nothing. TeX reads a word the same way.
- **A capital breaks as its small letter.** The table maps capitals itself, by Unicode's simple lowercase mapping, and the word is never copied. In Turkish, `I` is the capital of `ı`.
- **A letter the language does not have stays in its word.** The `è` of "ampère" is no letter of English. No pattern matches it, it counts as a letter, and the word breaks as `am-père`, as it does for TeX, libhyphen and mapped_hyph.
- **A hyphen ends a run** in most languages, so each part of `well-known` breaks by itself, and the place after the hyphen is the line breaker's to offer. The patterns of Afrikaans, Belarusian, Kazakh, Portuguese, Russian, Turkmen and Ukrainian hold `-` as a letter and say themselves where such a word breaks, which may be next to the hyphen. A caller that draws a hyphen at a break draws none where a hyphen already stands.
- **An apostrophe**, `'` or `’`, is a letter where the patterns hold one: in French, Italian, Greek, Afrikaans, Albanian, Belarusian, Friulian, Occitan, Piedmontese and Ukrainian, where `l'apostrophe` is one word. Elsewhere it ends a run, and `hyphenation's` breaks as `hyphenation`.
- **A soft hyphen** ends a run like any character that is no letter. CSS lets a word with a soft hyphen break only there, so a caller that follows CSS does not ask about such a word.
- **Bytes that are no UTF-8** are no letters. No input makes a search fail, and a word may be of any length.
- **The patterns are in Unicode's composed form.** A letter that comes as a base letter and a combining mark is a letter and a letter the language does not have.

`Table.Options` sets the fewest letters before and after a break, which default to the language's own, TeX's `\lefthyphenmin` and `\righthyphenmin`, and the fewest letters of a word that breaks at all. They are the three numbers of CSS's `hyphenate-limit-chars`.

## A language from a tag

`hyphenz.lookup` takes a tag as HTML's `lang` gives it and finds a language as a browser does: the tag as it is, in any case and with `_` for `-`, then the same without its last part, until one names a language. Where TeX has several sets of patterns for a language, the plain tag means the current one: `en` is `en-us`, `de` and `de-CH` are `de-1996`, `el` is `el-monoton`, `no` is `nb`, `sr` is `sr-cyrl`. `src/root.zig` has the whole list.

## The table, and why it is fast

A table holds the patterns and the exceptions of a language as one automaton whose states share their common tails, packed into one array so that a step is one load and one comparison. `docs/format.md` describes the bytes.

- A letter becomes a small number once, and the automaton walks those numbers. hypher walks the bytes of UTF-8 and scans each state's list of edges.
- The levels a pattern gives are added eight at a time with one vector operation.
- An exception is a pattern of the whole word that outranks every other, so it costs no lookup of its own.
- Capitals are in the table, so no word is copied to change its case.
- A word too short to break is not searched.

## Beside the rivals

`bench/run.sh` runs hyphenz, hypher, mapped_hyph and libhyphen over the same words: running text of four Wikipedia articles and 100,000 words of a dictionary, in English, German and Russian. `bench/results/2026-12-13.md` has what it printed, with the commands, the versions and the words. The machine is a Ryzen 9 3950X that ran other builds meanwhile, with a load of 13 before and 5 after.

Time for a word in nanoseconds: the median of 9 runs, the range, and how many times hyphenz's median it is.

| words | hyphenz | hypher 0.1.8 | mapped_hyph 0.4.3 | libhyphen 2.8.9 |
|---|---|---|---|---|
| en-us, running text, 53,665 | 96 (94–112) | 343 (339–421), 3.59× | 174 (173–204), 1.82× | 426 (418–481), 4.46× |
| en-us, dictionary, 100,000 | 187 (186–230) | 544 (538–650), 2.91× | 346 (340–368), 1.85× | 554 (551–592), 2.96× |
| de-1996, running text, 85,149 | 150 (149–180) | 533 (529–608), 3.54× | 264 (262–265), 1.76× | 613 (591–631), 4.07× |
| de-1996, dictionary, 100,000 | 260 (259–262) | 826 (822–828), 3.17× | 434 (429–474), 1.67× | 813 (766–856), 3.12× |
| ru, running text, 64,713 | 133 (132–164) | 635 (634–685), 4.78× | 333 (331–346), 2.50× | 604 (597–645), 4.54× |
| ru, dictionary, 100,000 | 200 (199–201) | 929 (918–987), 4.64× | 476 (467–491), 2.38× | 730 (722–738), 3.65× |

Instructions for a word.

| words | hyphenz | hypher 0.1.8 | mapped_hyph 0.4.3 | libhyphen 2.8.9 |
|---|---|---|---|---|
| en-us, running text, 53,665 | 793 (793–793) | 3,461 (3,461–3,461), 4.37× | 1,656 (1,656–1,656), 2.09× | 3,591 (3,591–3,592), 4.53× |
| en-us, dictionary, 100,000 | 1,512 (1,512–1,512) | 5,801 (5,801–5,801), 3.84× | 3,536 (3,536–3,536), 2.34× | 4,574 (4,573–4,574), 3.02× |
| de-1996, running text, 85,149 | 1,099 (1,099–1,099) | 4,988 (4,988–4,988), 4.54× | 2,304 (2,304–2,304), 2.10× | 3,986 (3,985–3,987), 3.63× |
| de-1996, dictionary, 100,000 | 1,994 (1,994–1,994) | 8,559 (8,559–8,559), 4.29× | 4,261 (4,261–4,261), 2.14× | 5,137 (5,135–5,138), 2.58× |
| ru, running text, 64,713 | 1,152 (1,152–1,152) | 6,480 (6,480–6,480), 5.62× | 3,486 (3,486–3,486), 3.03× | 4,489 (4,489–4,489), 3.90× |
| ru, dictionary, 100,000 | 1,886 (1,886–1,886) | 10,797 (10,797–10,797), 5.72× | 5,659 (5,659–5,659), 3.00× | 6,002 (6,002–6,003), 3.18× |

Bytes a language takes.

| language | hyphenz | hypher | mapped_hyph | libhyphen, file | libhyphen, in memory |
|---|---|---|---|---|---|
| en-us | 25,954 | 26,947, 1.04× | 99,352, 3.83× | 44,086, 1.70× | 1,058,336, 40.78× |
| de-1996 | 156,711 | 206,263, 1.32× | 630,428, 4.02× | 395,630, 2.52× | 5,317,584, 33.93× |
| ru | 26,812 | 33,344, 1.24× | 147,728, 5.51× | 90,986, 3.39× | 1,285,520, 47.95× |

hyphenz loses two measures, and `bench/results/2026-12-13.md` says why. A table read from a file is checked by `Table.init` before its first word, which took 15 to 269 microseconds, where mapped_hyph reads its headers and no more. And of the 48 languages hypher has, 24 are smaller there, by 4 to 2,911 bytes, all but two of them tables under 5,000 bytes. All 48 together take 14 percent fewer bytes here.

## Steps

| Command | What it does |
|---|---|
| `zig build -Dlanguages=<tag>` | Installs `hyphenz-compile` and the table of each language named, as `share/hyphenz/<tag>.hyz` |
| `zig build test` | Runs the tests: every language against the plain implementation in `src/reference.zig`, TeX's known words, the fuzz tests, and this file's example |
| `zig build test --fuzz` | Fuzzes a search, the compiler and `Table.init` until stopped |
| `zig build hyphenate -Dlanguages=<tag> -- <tag> <word>...` | Prints each word with its breaks |
| `zig build unicode -- <UnicodeData.txt>` | Makes `src/compiler/case.zig` and `src/letters/bounds.zig` again from a file of the Unicode Character Database |
| `bench/run.sh` | Fetches and builds the rivals and prints the benchmark's table |

## The patterns and their licenses

The owner has not chosen a license for hyphenz.

The patterns are those of TeX's hyph-utf8, unmodified, under `patterns/`, and `patterns/README.md` names the commit. Each language has its own license, which `patterns/tex/hyph-<tag>.tex` states in full. A program carries the patterns of the languages it embeds, compiled, and so follows their licenses. Where a line names several, the file offers a choice.

The last two columns are the fewest letters TeX leaves before and after a break.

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

## Unicode

`src/compiler/case.zig`, which the table compiler reads to map capitals, and `src/letters/bounds.zig`, which says what a letter is, come from `UnicodeData.txt` of Unicode 17.0.0 by `tools/unicode.zig`. Both are in the repository, so the build of the library reads no Unicode data. `zig build unicode -- UnicodeData.txt` makes them again from the file of a newer Unicode, and each names the SHA-256 of the file it was made from. The second is the one table every program carries, 1,620 bytes.
