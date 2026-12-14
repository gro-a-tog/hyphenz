//! Every language whose patterns `patterns/` holds, which are those of the
//! hyph-utf8 collection of TeX.
//!
//! The build reads this table: a program names the languages it embeds by
//! their tags, and a tag that has no line here is refused. To leave a
//! language out of everything this library can build, delete its line.
//!
//! Each language has its own license, which `patterns/tex/hyph-<tag>.tex`
//! states in full at its top. `license` here is a short name for it. Where
//! it names several, the file offers them as a choice.
//!
//! `min_before` and `min_after` are the fewest letters TeX leaves before
//! and after a break, `\lefthyphenmin` and `\righthyphenmin`, from the
//! `hyphenmins` of the same file: those for typesetting, or where the file
//! gives none, those the patterns were made with.

pub const Language = struct {
    /// The tag hyph-utf8 files the language under, which is a BCP 47 tag
    /// in small letters.
    tag: []const u8,
    name: []const u8,
    license: []const u8,
    min_before: u8,
    min_after: u8,
    /// Whether `patterns/txt/hyph-<tag>.hyp.txt` lists words that break
    /// against the patterns.
    has_exceptions: bool = false,
    /// Whether the small letter of `I` is `ı`.
    has_dotless_i: bool = false,
};

pub const all = [_]Language{
    .{ .tag = "af", .name = "Afrikaans", .license = "MIT", .min_before = 1, .min_after = 2, .has_exceptions = true },
    .{ .tag = "as", .name = "Assamese", .license = "MIT, LGPL 3 or later, or GPL 3 or later", .min_before = 1, .min_after = 1 },
    .{ .tag = "be", .name = "Belarusian", .license = "MIT", .min_before = 2, .min_after = 2 },
    .{ .tag = "bg", .name = "Bulgarian", .license = "BSD-like, in the file", .min_before = 2, .min_after = 2 },
    .{ .tag = "bn", .name = "Bengali", .license = "MIT, LGPL 3 or later, or GPL 3 or later", .min_before = 1, .min_after = 1 },
    .{ .tag = "ca", .name = "Catalan", .license = "LPPL 1 or later", .min_before = 2, .min_after = 2, .has_exceptions = true },
    .{ .tag = "cop", .name = "Coptic", .license = "MIT", .min_before = 1, .min_after = 1 },
    .{ .tag = "cs", .name = "Czech", .license = "GPL 2 or later", .min_before = 2, .min_after = 3, .has_exceptions = true },
    .{ .tag = "cu", .name = "Church Slavonic", .license = "MIT", .min_before = 1, .min_after = 2, .has_exceptions = true },
    .{ .tag = "cy", .name = "Welsh", .license = "LPPL 1.0 or later, or MIT", .min_before = 2, .min_after = 3 },
    .{ .tag = "da", .name = "Danish", .license = "LPPL 1.3 or later, or MIT", .min_before = 2, .min_after = 2 },
    .{ .tag = "de-1901", .name = "German, traditional spelling", .license = "MIT", .min_before = 2, .min_after = 2 },
    .{ .tag = "de-1996", .name = "German, reformed spelling", .license = "MIT", .min_before = 2, .min_after = 2 },
    .{ .tag = "de-ch-1901", .name = "German, traditional Swiss spelling", .license = "MIT", .min_before = 2, .min_after = 2 },
    .{ .tag = "el-monoton", .name = "Modern Greek, monotonic spelling", .license = "LPPL or MIT", .min_before = 1, .min_after = 1 },
    .{ .tag = "el-polyton", .name = "Modern Greek, polytonic spelling", .license = "LPPL or MIT", .min_before = 1, .min_after = 1 },
    .{ .tag = "en-gb", .name = "English, British spelling", .license = "MIT", .min_before = 2, .min_after = 3, .has_exceptions = true },
    .{ .tag = "en-us", .name = "English, American spelling", .license = "all-permissive, in the file", .min_before = 2, .min_after = 3, .has_exceptions = true },
    .{ .tag = "eo", .name = "Esperanto", .license = "LPPL 1 or later", .min_before = 2, .min_after = 2 },
    .{ .tag = "es", .name = "Spanish", .license = "MIT", .min_before = 2, .min_after = 2 },
    .{ .tag = "et", .name = "Estonian", .license = "MIT or LPPL 1.3 or later", .min_before = 2, .min_after = 3 },
    .{ .tag = "eu", .name = "Basque", .license = "Unicode-style data licence, in the file", .min_before = 2, .min_after = 2 },
    .{ .tag = "fi-x-school", .name = "Finnish, school hyphenation", .license = "MIT", .min_before = 1, .min_after = 1 },
    .{ .tag = "fi", .name = "Finnish", .license = "\"Patterns may be freely distributed\"", .min_before = 2, .min_after = 2 },
    .{ .tag = "fr", .name = "French", .license = "MIT", .min_before = 2, .min_after = 2 },
    .{ .tag = "fur", .name = "Friulan", .license = "MIT or LPPL 1.3 or later", .min_before = 2, .min_after = 2 },
    .{ .tag = "ga", .name = "Irish", .license = "GPL 2 or later, or MIT", .min_before = 2, .min_after = 3, .has_exceptions = true },
    .{ .tag = "gl", .name = "Galician", .license = "Unlicense", .min_before = 2, .min_after = 2 },
    .{ .tag = "grc", .name = "Ancient Greek", .license = "LPPL or MIT", .min_before = 1, .min_after = 1 },
    .{ .tag = "gu", .name = "Gujarati", .license = "MIT, LGPL 3 or later, or GPL 3 or later", .min_before = 1, .min_after = 1 },
    .{ .tag = "hi", .name = "Hindi", .license = "MIT, LGPL 3 or later, or GPL 3 or later", .min_before = 1, .min_after = 1 },
    .{ .tag = "hr", .name = "Croatian", .license = "LPPL 1 or later, or a Unicode-style data licence in the file", .min_before = 2, .min_after = 2 },
    .{ .tag = "hsb", .name = "Upper Sorbian", .license = "LPPL 1.3 or later", .min_before = 2, .min_after = 2, .has_exceptions = true },
    .{ .tag = "hu", .name = "Hungarian", .license = "MPL 1.1, GPL 2.0 or LGPL 2.1", .min_before = 2, .min_after = 2 },
    .{ .tag = "hy", .name = "Armenian", .license = "LGPL, linked as version 3", .min_before = 1, .min_after = 2 },
    .{ .tag = "ia", .name = "Interlingua", .license = "LPPL 1.3", .min_before = 2, .min_after = 2, .has_exceptions = true },
    .{ .tag = "id", .name = "Bahasa Indonesia, Indonesian", .license = "GPL 2", .min_before = 2, .min_after = 2, .has_exceptions = true },
    .{ .tag = "is", .name = "Icelandic", .license = "LPPL 1.2 or later", .min_before = 2, .min_after = 2 },
    .{ .tag = "it", .name = "Italian", .license = "LPPL 1.3 or later, or MIT", .min_before = 2, .min_after = 2 },
    .{ .tag = "ka", .name = "Georgian", .license = "MIT", .min_before = 1, .min_after = 2 },
    .{ .tag = "kk", .name = "Kazakh", .license = "public domain", .min_before = 2, .min_after = 2 },
    .{ .tag = "kmr", .name = "Kurmanji, Northern Kurdish", .license = "LPPL 1.3", .min_before = 2, .min_after = 2 },
    .{ .tag = "kn", .name = "Kannada", .license = "MIT, LGPL 3 or later, or GPL 3 or later", .min_before = 1, .min_after = 1 },
    .{ .tag = "la-x-classic", .name = "Classical Latin", .license = "MIT", .min_before = 2, .min_after = 2 },
    .{ .tag = "la-x-liturgic", .name = "Liturgical Latin", .license = "MIT", .min_before = 2, .min_after = 2 },
    .{ .tag = "la", .name = "Latin", .license = "MIT or LPPL 1 or later", .min_before = 2, .min_after = 2 },
    .{ .tag = "lt", .name = "Lithuanian", .license = "MIT", .min_before = 2, .min_after = 2 },
    .{ .tag = "lv", .name = "Latvian", .license = "LGPL 2.1, or GPL 2 or later", .min_before = 2, .min_after = 2 },
    .{ .tag = "mk", .name = "Macedonian", .license = "GPL", .min_before = 2, .min_after = 2 },
    .{ .tag = "ml", .name = "Malayalam", .license = "MIT, LGPL 3 or later, or GPL 3 or later", .min_before = 1, .min_after = 1 },
    .{ .tag = "mn-cyrl", .name = "Mongolian, Cyrillic script", .license = "LPPL 1.3 or later, or MIT", .min_before = 2, .min_after = 2 },
    .{ .tag = "mr", .name = "Marathi", .license = "MIT, LGPL 3 or later, or GPL 3 or later", .min_before = 1, .min_after = 1 },
    .{ .tag = "mul-ethi", .name = "Multiple languages using the Ethiopic script", .license = "MIT", .min_before = 1, .min_after = 1 },
    .{ .tag = "nb", .name = "Norwegian Bokmål, bokmål, norsk bokmål", .license = "all-permissive, in the file", .min_before = 2, .min_after = 2, .has_exceptions = true },
    .{ .tag = "nl", .name = "Dutch", .license = "MIT", .min_before = 2, .min_after = 2, .has_exceptions = true },
    .{ .tag = "nn", .name = "Norwegian Nynorsk, nynorsk", .license = "all-permissive, in the file", .min_before = 2, .min_after = 2, .has_exceptions = true },
    .{ .tag = "oc", .name = "Occitan", .license = "MIT or LPPL 1 or later", .min_before = 2, .min_after = 2 },
    .{ .tag = "or", .name = "Odia, Oriya", .license = "MIT, LGPL 3 or later, or GPL 3 or later", .min_before = 1, .min_after = 1 },
    .{ .tag = "pa", .name = "Panjabi, Punjabi", .license = "MIT, LGPL 3 or later, or GPL 3 or later", .min_before = 1, .min_after = 1 },
    .{ .tag = "pi", .name = "Pāli", .license = "MIT", .min_before = 1, .min_after = 2 },
    .{ .tag = "pl", .name = "Polish", .license = "MIT, or public domain under Knuth's condition in the file", .min_before = 2, .min_after = 2, .has_exceptions = true },
    .{ .tag = "pms", .name = "Piedmontese", .license = "MIT or LPPL 1.3 or later", .min_before = 2, .min_after = 2 },
    .{ .tag = "pt", .name = "Portuguese", .license = "BSD 3-clause", .min_before = 2, .min_after = 3, .has_exceptions = true },
    .{ .tag = "rm", .name = "Romansh", .license = "MIT or LPPL 1.3 or later", .min_before = 2, .min_after = 2 },
    .{ .tag = "ro", .name = "Romanian", .license = "none stated", .min_before = 2, .min_after = 2 },
    .{ .tag = "ru", .name = "Russian", .license = "LPPL 1.2 or later", .min_before = 2, .min_after = 2, .has_exceptions = true },
    .{ .tag = "sa", .name = "Sanskrit", .license = "\"You may freely use, copy, modify and/or distribute this file\"", .min_before = 1, .min_after = 3 },
    .{ .tag = "sh-cyrl", .name = "Serbocroatian, Cyrillic script", .license = "LPPL 1 or later", .min_before = 2, .min_after = 2, .has_exceptions = true },
    .{ .tag = "sh-latn", .name = "Serbocroatian, Latin script", .license = "LPPL 1 or later", .min_before = 2, .min_after = 2, .has_exceptions = true },
    .{ .tag = "sk", .name = "Slovak", .license = "MIT", .min_before = 2, .min_after = 3, .has_exceptions = true },
    .{ .tag = "sl", .name = "Slovenian", .license = "LPPL 1 or later, or MIT", .min_before = 2, .min_after = 2 },
    .{ .tag = "sq", .name = "Albanian", .license = "MIT", .min_before = 2, .min_after = 2 },
    .{ .tag = "sr-cyrl", .name = "Serbian, Cyrillic script", .license = "GPL", .min_before = 2, .min_after = 2, .has_exceptions = true },
    .{ .tag = "sv", .name = "Swedish", .license = "LPPL 1.2 or later", .min_before = 2, .min_after = 2 },
    .{ .tag = "ta", .name = "Tamil", .license = "MIT, LGPL 3 or later, or GPL 3 or later", .min_before = 1, .min_after = 1 },
    .{ .tag = "te", .name = "Telugu", .license = "MIT, LGPL 3 or later, or GPL 3 or later", .min_before = 1, .min_after = 1 },
    .{ .tag = "th", .name = "Thai", .license = "LPPL 1.3 or later", .min_before = 2, .min_after = 3 },
    .{ .tag = "tk", .name = "Turkmen", .license = "MIT", .min_before = 2, .min_after = 2 },
    .{ .tag = "tr", .name = "Turkish", .license = "LPPL 1 or later", .min_before = 2, .min_after = 2, .has_dotless_i = true },
    .{ .tag = "uk", .name = "Ukrainian", .license = "MIT or LPPL", .min_before = 2, .min_after = 2 },
    .{ .tag = "zh-latn-pinyin", .name = "Mandarin Chinese, pinyin transliteration", .license = "MIT", .min_before = 1, .min_after = 2 },
};
