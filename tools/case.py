"""Writes src/compiler/case.zig from the Unicode Character Database.

    python3 -I tools/case.py UnicodeData.txt > src/compiler/case.zig

UnicodeData.txt is https://www.unicode.org/Public/<version>/ucd/UnicodeData.txt.
Its field 13 is a character's simple lowercase mapping, which is what TeX's
\\lccode holds. The table compiler reads the result to give a capital the
class of its small letter. Nothing of it reaches a program that hyphenates.
"""

import hashlib
import sys


def main():
    path = sys.argv[1]
    data = open(path, "rb").read()
    pairs = []
    for line in data.decode("ascii").splitlines():
        fields = line.split(";")
        if fields[13]:
            pairs.append((int(fields[0], 16), int(fields[13], 16)))
    pairs.sort()
    print("//! Each character that has a simple lowercase mapping in the Unicode")
    print("//! Character Database, with that mapping, in the order of the characters.")
    print("//!")
    print("//! Made by tools/case.py from UnicodeData.txt, whose SHA-256 is")
    print(f"//! {hashlib.sha256(data).hexdigest()}.")
    print("//! Change the script and run it again, never this file.")
    print()
    print("pub const Pair = struct { upper: u21, lower: u21 };")
    print()
    print("pub const pairs = [_]Pair{")
    for upper, lower in pairs:
        print(f"    .{{ .upper = 0x{upper:04X}, .lower = 0x{lower:04X} }},")
    print("};")


main()
