# Working in this repository

hyphenz finds where a word may break at the end of a line, by Liang's algorithm and TeX's patterns, in Zig. zui (https://github.com/gro-a-tog/zui), a GPU user interface library in Zig, will use it for the CSS property `hyphens`. This file holds the rules the code cannot tell you.

## A Zig library for Zig programs

Give no thought to a C interface. The goal is the fastest, correct and idiomatic Zig library, so the surface is what a reader of std expects to find: a type with `init`, `initUnchecked` and `initComptime` as `std.unicode.Utf8View` has, an options struct, an iterator with `next`. Where the compiler can do work that a running program would else do, let it: the build compiles the tables, a language is a field of an enum that the build makes, and a language the build left out fails to compile.

## Faster than each rival is the point

The rivals are `hypher` and `mapped_hyph` in Rust and libhyphen in C. `bench/` fetches and builds them only to measure against and to compare breaks with. Nothing of them ships, and the library takes no dependency.

- Speed is how the built code runs: time and instructions for a word, the bytes a language takes, and what a program does before its first word. Build times are no measure.
- A report of a speed puts each rival's number beside ours: the median, the range, the number of runs, and `uptime`. `bench/run.sh` prints such a table, and `bench/results/` keeps the ones that were reported. Where we lose, say so and why.
- A search allocates nothing. The path a line breaker takes has no allocator on it.
- A program pays for the languages it names in the build and for no other. The one table every program carries is `src/letters/bounds.zig`, under two kilobytes.

## Right before fast

- `src/reference.zig` is Liang's algorithm written plainly. The tests break every pattern, every exception and made words of every language with it and with the table, and the two must agree. A change of the table, its compiler or the search that the reference cannot follow is wrong.
- The patterns under `patterns/` are hyph-utf8's files, unmodified, at the commit `patterns/README.md` names. A change to how a word breaks goes into the code that reads them, never into them.
- `src/compiler/case.zig` and `src/letters/bounds.zig` come from the Unicode Character Database by `tools/unicode.zig`, which `zig build unicode -- UnicodeData.txt` runs. Change that program and run it again, never the file. The program is in Zig on purpose: it replaced two Python scripts, and it is not a copy of uucode's table generator, which is about seven thousand lines for two columns of one file.
- No input may crash a search, the compiler or `Table.init`. The tests fuzz all three with `std.testing.fuzz`.
- The format of a table has a version in its fourth byte. Change it when a table that an older library wrote would be read wrongly, and keep `docs/format.md` true.

## Zig master is the only Zig

The project follows Zig master, as zui does. zui's `AGENTS.md` (https://github.com/gro-a-tog/zui/blob/master/AGENTS.md), under "Zig master is the only Zig", lists what remembered Zig gets wrong, and its `docs/research/zig-master.md` has the evidence. The installed std is the source of truth (`zig env` prints `std_dir`). Study it before every write to a Zig file, model your code on the std code that does the same kind of thing, and name that file when you explain a choice.

## Name things the way std does

Namespaces group (`hyphenz.Table.Iterator`), and a prefix on a name is a defect. Functions are camelCase and verb-first, booleans read `isX` or `hasX`, values are snake_case and types TitleCase.

## Comments

Comments follow std's. A doc comment states the contract in one to three lines: what the declaration does or returns, who owns memory, what its errors mean. An inline comment says why when the code cannot: a specification section, a constraint of a platform or library, an invariant. History, dates, incidents and the paths of notes outside the code belong in commit messages, since a reader of the code cannot use them.

## Licenses

The library is MIT, in `LICENSE`. Each pattern file carries its own license, and `languages.zig` names it. A program ships the patterns of the languages it embeds, so it follows their licenses, and the README's table says which those are.

## Proof

A change is done when you have run it and seen it work: `zig build test`, `zig fmt --check .`, and for a change of the table or the search, `bench/run.sh`. Evidence goes under `.verify/`, which git ignores.

## Commits

Write the subject in the imperative and the body as whole sentences in active voice, saying why. Leave out AI attribution lines. The hooks in `.githooks/` refuse a message that breaks the last rule, and a branch, a tag or a message that holds a private word of the clone, one that `git config hooks.privateword` lists. Git runs them once `core.hooksPath` points at `.githooks`. The branch is `master`. Never push.
