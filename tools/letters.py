"""Writes src/letters/bounds.zig from the Unicode Character Database.

    python3 -I tools/letters.py UnicodeData.txt > src/letters/bounds.zig

UnicodeData.txt is https://www.unicode.org/Public/<version>/ucd/UnicodeData.txt.
Its field 2 is a character's general category. A letter here is a character
whose category starts with L or M, a letter or a mark that joins one, which
is what a word is made of. Only the Basic Multilingual Plane goes in, since
no language of the collection has a letter outside it.
"""

import hashlib
import sys


def main():
    path = sys.argv[1]
    data = open(path, "rb").read()
    runs = []
    first_of_range = None
    for line in data.decode("ascii").splitlines():
        fields = line.split(";")
        character, name, category = int(fields[0], 16), fields[1], fields[2]
        if name.endswith(", First>"):
            first_of_range = character
            continue
        first = character
        if name.endswith(", Last>"):
            first = first_of_range
        if category[0] not in "LM" or first > 0xFFFF:
            continue
        if runs and runs[-1][1] == first:
            runs[-1][1] = character + 1
        else:
            runs.append([first, character + 1])
    assert all(end <= 0xFFFF for _, end in runs)
    print("//! Where each run of letters and marks of the Basic Multilingual Plane")
    print("//! starts and where it ends: its first character, then the first one after")
    print("//! it, in rising order.")
    print("//!")
    print("//! Made by tools/letters.py from UnicodeData.txt, whose SHA-256 is")
    print(f"//! {hashlib.sha256(data).hexdigest()}.")
    print("//! Change the script and run it again, never this file.")
    print()
    print("pub const bounds = [_]u16{")
    for first, end in runs:
        print(f"    0x{first:04X}, 0x{end:04X},")
    print("};")


main()
