"""Prints the tables of a run of bench/run.sh from its directory.

    python3 -I bench/summarize.py .verify/bench/<time>

For each file of words and each program it gives the median and the range
over the runs of the time of one word and of its instructions, and beside
each rival's how many times hyphenz's it is. Then the bytes a language
takes, what a program does before its first word, and how many words each
rival breaks otherwise than hyphenz.
"""

import csv
import statistics
import sys
from pathlib import Path

PROGRAMS = ["hyphenz", "hypher", "mapped_hyph", "libhyphen"]
TITLES = {
    "hyphenz": "hyphenz",
    "hypher": "hypher 0.1.8",
    "mapped_hyph": "mapped_hyph 0.4.3",
    "libhyphen": "libhyphen 2.8.9",
}
KINDS = {"text": "running text", "dict": "dictionary"}


def rows(path):
    with open(path, encoding="utf-8", newline="") as file:
        return list(csv.DictReader(file, delimiter="\t"))


def cell(values, ours, show):
    lo, mid, hi = min(values), statistics.median(values), max(values)
    text = f"{show(mid)} ({show(lo)}–{show(hi)})"
    if ours is not None:
        text += f", {mid / statistics.median(ours):.2f}×"
    return text


def table(measures, results, key, show):
    print("| words | " + " | ".join(TITLES[p] for p in PROGRAMS) + " |")
    print("|---" * (len(PROGRAMS) + 1) + "|")
    for measure, count in measures:
        ours = [r[key] for r in results[(measure, "hyphenz")]]
        row = []
        for program in PROGRAMS:
            values = [r[key] for r in results[(measure, program)]]
            row.append(cell(values, None if program == "hyphenz" else ours, show))
        language, kind = measure
        print(f"| {language}, {KINDS[kind]}, {count:,} | " + " | ".join(row) + " |")
    print()


def main():
    run = Path(sys.argv[1])
    print("```")
    print((run / "context.txt").read_text(encoding="utf-8").rstrip())
    print("```")
    print()

    results = {}
    measures = []
    for r in rows(run / "raw.tsv"):
        measure = (r["language"], r["words"])
        count, rounds = int(r["count"]), int(r["rounds"])
        if (measure, count) not in measures:
            measures.append((measure, count))
        results.setdefault((measure, r["program"]), []).append({
            "ns": float(r["ns_per_word"]),
            "instructions": (int(r["instructions"]) - int(r["setup_instructions"])) / (count * rounds),
        })
    runs = len(results[(measures[0][0], "hyphenz")])

    print(f"Time for a word in nanoseconds, by each program's own clock: the median of {runs} runs,")
    print("the range, and how many times hyphenz's median it is.")
    print()
    table(measures, results, "ns", lambda v: f"{v:.0f}")
    print("Instructions for a word, counted by `perf stat` in user space.")
    print()
    table(measures, results, "instructions", lambda v: f"{v:,.0f}")

    sizes = {(r["language"], r["program"]): int(r["bytes"]) for r in rows(run / "sizes.tsv")}
    loads = {}
    for r in rows(run / "load.tsv"):
        loads.setdefault((r["language"], r["program"]), []).append((float(r["ns"]), int(r["held_bytes"])))
    languages = []
    for (language, _), _ in measures:
        if language not in languages:
            languages.append(language)

    print("Bytes a language takes. hyphenz and hypher embed theirs in the program, mapped_hyph maps")
    print("its file, and libhyphen parses its file into memory it allocates.")
    print()
    print("| language | hyphenz | hypher | mapped_hyph | libhyphen, file | libhyphen, in memory |")
    print("|---|---|---|---|---|---|")
    for language in languages:
        ours = sizes[(language, "hyphenz")]
        row = [f"{ours:,}"]
        held = loads[(language, "libhyphen")][0][1]
        for value in [sizes[(language, "hypher")], sizes[(language, "mapped_hyph")], sizes[(language, "libhyphen")], held]:
            row.append(f"{value:,}, {value / ours:.2f}×")
        print(f"| {language} | " + " | ".join(row) + " |")
    print()

    def micro(ns):
        us = ns / 1000
        return f"{us:,.0f}" if us >= 100 else f"{us:.1f}"

    print(f"Before the first word, in microseconds: the median of {runs} runs and the range. A language that")
    print("hyphenz or hypher embeds needs nothing. `Table.init` checks every byte of a table that came")
    print("from a file, `is_valid_hyphenator` of mapped_hyph checks its file, and libhyphen parses its own.")
    print()
    print("| language | hyphenz, embedded | hyphenz, `Table.init` of a file | hypher | mapped_hyph | libhyphen |")
    print("|---|---|---|---|---|---|")
    for language in languages:
        row = ["0"]
        for program in ["hyphenz", None, "mapped_hyph", "libhyphen"]:
            if program is None:
                row.append("0")
                continue
            row.append(cell([ns for ns, _ in loads[(language, program)]], None, micro))
        print(f"| {language} | " + " | ".join(row) + " |")
    print()

    print("Words that a rival breaks otherwise than hyphenz, of all the words of the file.")
    print()
    print("| words | hypher | mapped_hyph | libhyphen |")
    print("|---|---|---|---|")
    agree = {(r["language"], r["words"], r["program"]): r for r in rows(run / "agree.tsv")}
    for (language, kind), count in measures:
        row = [f"{int(agree[(language, kind, p)]['differ']):,}" for p in PROGRAMS[1:]]
        print(f"| {language}, {KINDS[kind]}, {count:,} | " + " | ".join(row) + " |")


main()
