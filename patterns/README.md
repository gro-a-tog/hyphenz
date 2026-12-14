# The patterns

These are the hyphenation patterns of TeX, the hyph-utf8 collection, as its
home keeps them: <https://github.com/hyphenation/tex-hyphen> at commit
`5684c0f51c0b81133db2efbe60a408b4155a3ff5` of 2026-02-24, from
`hyph-utf8/tex/generic/hyph-utf8/patterns/`. No file here is changed.

- `tex/hyph-<tag>.tex` is a language's source. Its header states the
  license, the authors and TeX's `hyphenmins`, and the build reads none of
  it: `languages.zig` at the root holds what the build needs.
- `txt/hyph-<tag>.pat.txt` is the same patterns, one on each line, which
  the compiler reads.
- `txt/hyph-<tag>.hyp.txt` is the words that break against the patterns,
  where a language has any.

Every language with patterns in the collection is here, 81 of them. The
collection has seven more tags that have none: `ar`, `fa`, `he` and `vi`
say only that the language is not hyphenated by patterns, `no` points to
`nb`, and `grc-x-ibycus` and `mn-cyrl-x-lmc` are in encodings older than
Unicode.

To take a newer commit, copy the three kinds of files again, and update the
lines of `languages.zig` for the languages whose headers changed.
