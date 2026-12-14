# The format of a table

A table is one language's patterns and exceptions, compiled by `src/compiler.zig` and searched by `src/Table.zig` where its bytes lie. Nothing in it is a pointer and nothing is decoded before the first word, so the bytes can stand in the read-only data of a program or in a file that the program maps. Every number is little-endian.

## What it holds

Liang's algorithm looks up every part of a word among the patterns. Each pattern gives a level to the places between its letters, a place keeps the highest level any pattern gives it, and the word may break where that level is odd.

The compiler puts all patterns into a trie, so that one walk from each letter of the word finds every pattern that starts there. It then merges the states that give the same levels and lead to the same states, which makes the trie an automaton that shares the tails of its patterns. English goes from 8,500 trie nodes to 3,497 states by this, and German from 57,875 to 15,943.

An exception is a word that breaks only where its dictionary says. It goes into the same automaton as a pattern of the whole word, with `.` at both ends, whose levels are 11 where it may break and 10 where it may not. TeX's patterns stop at 9, so no pattern outranks it, and a search needs no second lookup.

## The parts

| Bytes | Part |
|---|---|
| 32 | header |
| 8 for each interval | intervals |
| 1 or 2 for each class | classes |
| 2, 3 or 4 for each slot, then padding to let the last slot be read as four bytes | slots |
| the records, then 8 bytes of zero | ops |

The header:

| Offset | Bytes | Field |
|---|---|---|
| 0 | 4 | `hyz` and the version of the format, 1 |
| 4 | 1 | the fewest letters TeX leaves before a break |
| 5 | 1 | the fewest letters TeX leaves after a break |
| 6 | 1 | the letters of the longest pattern, counting `.`, at most 31 |
| 7 | 1 | the bytes of a slot: 2, 3 or 4 |
| 8 | 1 | the bits of a slot that hold a class |
| 9 | 1 | the bytes of a class in `classes`: 1 or 2 |
| 10 | 2 | how many intervals |
| 12 | 4 | how many slots |
| 16 | 4 | the base of the root state |
| 20 | 4 | the bytes of the records |
| 24 | 4 | how many classes |
| 28 | 2 | the class of `.`, an end of a word |
| 30 | 2 | zero |

## From a character to its class

A search works on classes, small numbers that stand for the letters of the language. Class 0 is a character that is no letter, which ends a word. Class 1 is a letter of another alphabet, which stays in its word and matches no pattern. The letters follow from 2, the one the patterns use most first, and the last class is `.`. With the letters in that order the states have their edges near their bases and fit into each other's gaps. In the order of the characters, the states of a small language leave stripes that nothing fills.

An interval is a run of characters: the first character in four bytes, how many characters in two, and where their classes start in `classes` in two. The class of a character is found by going through the intervals, which the compiler sorts so that the letters the patterns use most come first. English has three intervals, and a small letter is found in the first.

A capital has the class of its small letter, by Unicode's simple lowercase mapping, which is what TeX's `\lccode` holds. So a search never changes the case of a word, and a table needs no code that knows Unicode. Turkish sets `has_dotless_i`, and `I` then has the class of `ı`.

A character between two letters of an interval has class 0 or 1. A character in no interval is asked of `src/letters.zig`, which holds the runs of letters of the Basic Multilingual Plane in 1,620 bytes. That is the one table every program carries.

## The automaton

All states share one array of slots. A state has a base, and its edge for the class `c` lies in the slot `base + c`. The compiler places the states so that no two share a base and no two edges share a slot. A slot holds, from its low bits up:

- the class it is for,
- one bit that says the edge leads to a state with no edges of its own,
- one bit that says the state it leads to gives levels,
- the base of that state, or for a state with no edges, where its record of levels starts in `ops`.

A step of a search is then one load and one comparison: read the slot at `base + c`, and if the class in it is `c`, the edge exists. A slot of another state holds another class, and an empty slot holds the class of all ones, which no letter has. No slot holds class 0 or 1, so a word's end and a foreign letter stop a walk by the same comparison, with no test of their own.

A state that has edges and gives levels keeps the offset of its record in the slot at its own base, which no edge uses since class 0 has none. That slot also holds the class of all ones.

The compiler places the root last, at the highest base. A search may look up any class from any base, so the array reaches a whole alphabet past its highest base, and the root, which has an edge for nearly every class, fills that stretch.

A slot is as narrow as the largest base allows: three bytes in 57 of the 81 languages, two in the 23 smallest, and four in Hungarian.

The other ways to store the same automaton that the rivals use, measured in `bench/`:

- hypher keeps each state as a list of the bytes its edges are for and scans it, and it walks the bytes of UTF-8. A list has no gaps, so its tables of small languages are smaller than these, by up to three kilobytes, and its large ones are larger: German takes 206,263 bytes there and 156,711 here. A step costs a scan, and a letter of two bytes costs two steps.
- libhyphen and mapped_hyph keep a state for every prefix of a pattern, with a state to fall back to when no edge matches, as the Aho-Corasick automaton does. A word is then walked once and not once from each letter, but a table of mapped_hyph is four to five and a half times the size of these, and libhyphen builds its own in memory from text before its first word.

## The levels

A record gives levels to the places after the start of a match. It is a head byte and one to eight levels of a byte each. The head holds how many places to skip before the first level in its high four bits, whether another record follows in bit 3, and the count of levels less one in its low three bits. Records of the same levels are stored once.

A search adds a record with one operation on eight bytes, the larger of each pair, which is why a table ends in eight bytes of padding: the last record is read as eight levels whatever its count, and the rest is masked off.

## What `Table.init` checks

`Table.init` reads each byte once and refuses a table in which a search could read or write out of bounds: a base from which some class would lie past the last slot, a record that starts or ends outside `ops`, a record that reaches further than 64 places, an interval whose classes lie outside `classes`, a class that a slot cannot hold. A table it accepts may still hold patterns that no language has, and it breaks words by them without fault.

`Table.initComptime` and `Table.initUnchecked` skip the check, for a table that the build made from this repository's compiler. The tests check every table the build makes.
