"""Writes a language's patterns as libhyphen's substrings.pl reads them.

    python3 -I bench/dic.py patterns/txt <tag> > <tag>.in

The patterns go through as they are. libhyphen has no list of exceptions,
so each exception becomes a pattern of the whole word, as its README says
to encode them: 9 where the word may break and 8 where it may not, which
no pattern of TeX's outranks.
"""

import os
import sys


def main():
    directory, tag = sys.argv[1], sys.argv[2]
    # substrings.pl takes the first line for the name of the encoding and
    # drops it.
    print("UTF-8")
    with open(f"{directory}/hyph-{tag}.pat.txt", encoding="utf-8") as patterns:
        sys.stdout.write(patterns.read())
    exceptions = f"{directory}/hyph-{tag}.hyp.txt"
    if not os.path.exists(exceptions):
        return
    for line in open(exceptions, encoding="utf-8"):
        parts = line.strip().split("-")
        if not parts or not parts[0]:
            continue
        print("." + "9".join("8".join(part) for part in parts if part) + ".")


main()
