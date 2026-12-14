#!/bin/sh
# Fetches the three rivals at the versions the benchmark measures, builds
# the Rust ones, and makes each rival's tables from this repository's
# patterns, so that all four hyphenate by the same patterns where a rival
# lets its patterns be chosen.
#
#     bench/fetch.sh
#
# Everything lands under bench/rivals/ and bench/rust/target/, which git
# ignores. hypher embeds tables that its authors made of hyph-utf8, so it
# gets none from here.
set -eu
cd "$(dirname "$0")"

# libhyphen 2.8.9, hypher 0.1.8 and mapped_hyph 0.4.3. Cargo.toml pins the
# Rust two.
libhyphen_commit=27439e9d339a05841cab9e661a1bbb8ca6ff1b02

mkdir -p rivals/tables
if [ ! -d rivals/libhyphen ]; then
    git clone -q https://github.com/hunspell/hyphen rivals/libhyphen
fi
git -C rivals/libhyphen checkout -q "$libhyphen_commit"

# Cargo keeps what it downloads under rivals/ too, so that deleting
# bench/rivals/ and bench/rust/target/ leaves nothing of a rival behind.
PATH="${RUST_TOOLCHAIN:-$HOME/opt/rust-1.100.0/toolchain/bin}:$PATH"
CARGO_HOME="$PWD/rivals/cargo" cargo build --quiet --release --locked --manifest-path rust/Cargo.toml

# Each language with the fewest letters TeX leaves before and after a
# break, as languages.zig has them.
for entry in en-us:2:3 de-1996:2:2 ru:2:2; do
    tag=${entry%%:*}
    mins=${entry#*:}
    python3 -I dic.py ../patterns/txt "$tag" > "rivals/tables/$tag.in"
    perl rivals/libhyphen/substrings.pl "rivals/tables/$tag.in" "rivals/tables/$tag.dic" UTF-8 "${mins%%:*}" "${mins##*:}" > /dev/null
    rust/target/release/hyf_compile "rivals/tables/$tag.dic" "rivals/tables/$tag.hyf"
done
