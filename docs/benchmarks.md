# Benchmarks

`bench/run.sh` compares hyphenz with three other hyphenation libraries on
the same words:

- hypher 0.1.8, in Rust.
- mapped_hyph 0.4.3, in Rust.
- libhyphen 2.8.9, in C.

The words are English, German and Russian, hyphenated with the patterns
`en-us`, `de-1996` and `ru`. Each language has two lists. One is the running text of four
Wikipedia articles, with every word as often as it occurs. The other is
100,000 words taken evenly from a dictionary. hyphenz, mapped_hyph and
libhyphen use the patterns in this repository. hypher embeds its own
tables, which its authors made from hyph-utf8.

[bench/results/2026-12-13.md](../bench/results/2026-12-13.md) has the full
output of the run below, with the commands, the versions, the compiler
flags and the sources of the words.

## Running it

```sh
bench/run.sh [runs]
```

The script fetches the other libraries and the word lists when they are
missing, builds every program, and prints the tables below. It needs
cargo, Python 3 and `perf`. `runs` defaults to 9. `ROUNDS` sets how many
times each program goes through a word list in one run, 20 by default.
The results go to `.verify/bench/<time>/`.

## Results of 2026-12-13

The machine was an AMD Ryzen 9 3950X. It was running other builds at the
time, with a load average of 13 before the run and 5 after, so the times
have a wide range. The instruction counts do not depend on the load.

Time per word in nanoseconds: the median of 9 runs, the range, and the
ratio to hyphenz's median.

| words | hyphenz | hypher 0.1.8 | mapped_hyph 0.4.3 | libhyphen 2.8.9 |
|---|---|---|---|---|
| en-us, running text, 53,665 | 96 (94–112) | 343 (339–421), 3.59× | 174 (173–204), 1.82× | 426 (418–481), 4.46× |
| en-us, dictionary, 100,000 | 187 (186–230) | 544 (538–650), 2.91× | 346 (340–368), 1.85× | 554 (551–592), 2.96× |
| de-1996, running text, 85,149 | 150 (149–180) | 533 (529–608), 3.54× | 264 (262–265), 1.76× | 613 (591–631), 4.07× |
| de-1996, dictionary, 100,000 | 260 (259–262) | 826 (822–828), 3.17× | 434 (429–474), 1.67× | 813 (766–856), 3.12× |
| ru, running text, 64,713 | 133 (132–164) | 635 (634–685), 4.78× | 333 (331–346), 2.50× | 604 (597–645), 4.54× |
| ru, dictionary, 100,000 | 200 (199–201) | 929 (918–987), 4.64× | 476 (467–491), 2.38× | 730 (722–738), 3.65× |

Instructions per word, counted by `perf stat` in user space.

| words | hyphenz | hypher 0.1.8 | mapped_hyph 0.4.3 | libhyphen 2.8.9 |
|---|---|---|---|---|
| en-us, running text, 53,665 | 793 (793–793) | 3,461 (3,461–3,461), 4.37× | 1,656 (1,656–1,656), 2.09× | 3,591 (3,591–3,592), 4.53× |
| en-us, dictionary, 100,000 | 1,512 (1,512–1,512) | 5,801 (5,801–5,801), 3.84× | 3,536 (3,536–3,536), 2.34× | 4,574 (4,573–4,574), 3.02× |
| de-1996, running text, 85,149 | 1,099 (1,099–1,099) | 4,988 (4,988–4,988), 4.54× | 2,304 (2,304–2,304), 2.10× | 3,986 (3,985–3,987), 3.63× |
| de-1996, dictionary, 100,000 | 1,994 (1,994–1,994) | 8,559 (8,559–8,559), 4.29× | 4,261 (4,261–4,261), 2.14× | 5,137 (5,135–5,138), 2.58× |
| ru, running text, 64,713 | 1,152 (1,152–1,152) | 6,480 (6,480–6,480), 5.62× | 3,486 (3,486–3,486), 3.03× | 4,489 (4,489–4,489), 3.90× |
| ru, dictionary, 100,000 | 1,886 (1,886–1,886) | 10,797 (10,797–10,797), 5.72× | 5,659 (5,659–5,659), 3.00× | 6,002 (6,002–6,003), 3.18× |

Bytes per language. hyphenz and hypher embed their tables in the program,
mapped_hyph maps its file, and libhyphen parses its file into memory that
it allocates.

| language | hyphenz | hypher | mapped_hyph | libhyphen, file | libhyphen, in memory |
|---|---|---|---|---|---|
| en-us | 25,954 | 26,947, 1.04× | 99,352, 3.83× | 44,086, 1.70× | 1,058,336, 40.78× |
| de-1996 | 156,711 | 206,263, 1.32× | 630,428, 4.02× | 395,630, 2.52× | 5,317,584, 33.93× |
| ru | 26,812 | 33,344, 1.24× | 147,728, 5.51× | 90,986, 3.39× | 1,285,520, 47.95× |

Setup before the first word, in microseconds: the median of 9 runs and the
range. An embedded table needs no setup.

| language | hyphenz, embedded | hyphenz, `Table.init` of a file | hypher | mapped_hyph | libhyphen |
|---|---|---|---|---|---|
| en-us | 0 | 24.8 (14.7–25.5) | 0 | 0.0 (0.0–0.0) | 2,221 (2,165–2,694) |
| de-1996 | 0 | 257 (255–269) | 0 | 0.0 (0.0–0.0) | 25,458 (23,296–25,696) |
| ru | 0 | 21.7 (17.0–23.5) | 0 | 0.0 (0.0–0.0) | 4,613 (4,420–4,813) |

mapped_hyph and libhyphen broke every word as hyphenz did. hypher broke
up to 289 words of a list differently. Each of those words is one of TeX's
exceptions, such as "present" and "также", and hypher has no list of
exceptions.

## Where hyphenz loses

- **Loading a table from a file.** `Table.init` checks every byte of a
  table before the first word, which took 15 to 269 microseconds.
  mapped_hyph reads only the headers of its file, and checks bounds at
  every step of every word instead. `Table.initUnchecked` reads only the
  header, as mapped_hyph does, and an embedded table needs neither.
- **Small languages.** Of the 48 languages that hypher has, hypher's table
  is smaller for 24, by 4 to 2,911 bytes. All of those but Bulgarian and
  Polish are under 5,000 bytes. Over all 48, hyphenz takes 14 percent
  fewer bytes: 1,000,664 against 1,166,104. A state in hypher is a list
  with no gaps. A state in hyphenz is a row of one shared array, and the
  states of a small language leave gaps in it. A hyphenz table also holds
  the capitals of its letters, which hypher leaves to Rust's
  `to_lowercase`.

## Why it is fast

A table holds a language's patterns and exceptions as one automaton. The
compiler merges the states that share their tails and packs them into
one array, so that a step is one load and one comparison.
[format.md](format.md) describes the bytes.

- A letter becomes a small number once, and the automaton walks those
  numbers. hypher walks the bytes of UTF-8 and scans each state's list of
  edges.
- The levels of a pattern are applied eight at a time, with one vector
  operation.
- An exception is a pattern of the whole word that outranks every other,
  so it costs no lookup of its own.
- The table holds the capitals, so no word is copied to change its case.
- A word too short to break is not searched.
