#!/bin/sh
# Runs the benchmark: hyphenz, hypher, mapped_hyph and libhyphen on the
# same words of English, German and Russian, for several runs.
#
#     bench/run.sh [runs]
#
# It fetches the rivals and the words when they are missing and builds
# every program first, so the runs time the source as it is. ROUNDS sets
# how often a program goes through a file of words in one run, 20 unless
# given.
#
# Each run of a measure is a pair under `perf stat`: one that only reads
# the words, and one that also breaks them, so the difference of their
# user-space instructions over the words is one word's. The measured run
# prints the time of one word from its own clock. Each run also times what
# a program does with a table before its first word. Before the runs, each
# program writes every word with its breaks, and the words a rival breaks
# otherwise than hyphenz are counted.
#
# The results go to .verify/bench/<time>/ of the repository, and the table
# to standard output.
set -eu
cd "$(dirname "$0")"

runs=${1:-9}
rounds=${ROUNDS:-20}
languages="en-us de-1996 ru"
kinds="text dict"
programs="hyphenz hypher mapped_hyph libhyphen"

./fetch.sh
[ -f corpus/SOURCES.txt ] || python3 -I corpus.py
zig build

# The command of a program for a language, less the file of words and the
# mode.
command_of() {
    case $1 in
        hyphenz) echo "zig-out/bin/bench-hyphenz $2" ;;
        hypher) echo "rust/target/release/hypher $2" ;;
        mapped_hyph) echo "rust/target/release/mapped_hyph rivals/tables/$2.hyf" ;;
        libhyphen) echo "zig-out/bin/bench-libhyphen rivals/tables/$2.dic" ;;
    esac
}

# The file a program reads a language from, or embeds.
table_of() {
    case $1 in
        hyphenz) echo "zig-out/share/hyphenz/$2.hyz" ;;
        hypher) echo rivals/cargo/registry/src/*/hypher-0.1.8/tries/"${2%%-*}".bin ;;
        mapped_hyph) echo "rivals/tables/$2.hyf" ;;
        libhyphen) echo "rivals/tables/$2.dic" ;;
    esac
}

out=../.verify/bench/$(date +%Y%m%d-%H%M%S)
mkdir -p "$out"
PATH="${RUST_TOOLCHAIN:-$HOME/opt/rust-1.100.0/toolchain/bin}:$PATH"
{
    echo "hyphenz $(git rev-parse --short HEAD)$(git diff --quiet HEAD -- ../src ../build.zig . || echo ' with changes'), built by zig $(zig version) in the fast mode"
    echo "hypher 0.1.8 and mapped_hyph 0.4.3 ($(sed -n 's/.*mapped_hyph?rev=\([0-9a-f]*\).*/\1/p' rust/Cargo.lock | cut -c1-7)), built by $(rustc --version) with opt-level 3, fat LTO and the native processor"
    echo "libhyphen 2.8.9 ($(git -C rivals/libhyphen rev-parse --short HEAD)), built by zig cc -O3"
    echo "patterns of tex-hyphen $(grep -o '[0-9a-f]\{40\}' ../patterns/README.md | head -1 | cut -c1-7) for all but hypher, which embeds its own tables of them"
    echo "cpu $(sed -n 's/^model name[[:space:]]*: //p' /proc/cpuinfo | head -1), $(nproc) threads"
    echo "$runs runs, each $rounds times through a file of words"
    echo "uptime before: $(uptime)"
} > "$out/context.txt"

printf 'language\twords\tprogram\tdiffer\ttotal\n' > "$out/agree.tsv"
for tag in $languages; do
    for kind in $kinds; do
        words=corpus/$tag-$kind.txt
        for program in $programs; do
            # shellcheck disable=SC2046 # the command is words
            $(command_of "$program" "$tag") "$words" print > "$out/print-$tag-$kind-$program.txt"
        done
        for program in $programs; do
            [ "$program" = hyphenz ] && continue
            differ=$(diff "$out/print-$tag-$kind-hyphenz.txt" "$out/print-$tag-$kind-$program.txt" | grep -c '^<' || true)
            printf '%s\t%s\t%s\t%s\t%s\n' "$tag" "$kind" "$program" "$differ" "$(wc -l < "$words")" >> "$out/agree.tsv"
        done
    done
done

printf 'language\tprogram\tbytes\n' > "$out/sizes.tsv"
for tag in $languages; do
    for program in $programs; do
        # shellcheck disable=SC2046 # the pattern names one file
        printf '%s\t%s\t%s\n' "$tag" "$program" "$(wc -c < $(table_of "$program" "$tag"))" >> "$out/sizes.tsv"
    done
done

instructions() {
    sed -n 's/^\([0-9]*\),.*instructions.*/\1/p' "$1"
}

printf 'round\tlanguage\twords\tprogram\tcount\trounds\tsetup_instructions\tinstructions\tns_per_word\tbreaks\n' > "$out/raw.tsv"
printf 'round\tlanguage\tprogram\tns\theld_bytes\n' > "$out/load.tsv"
round=1
while [ "$round" -le "$runs" ]; do
    for tag in $languages; do
        for kind in $kinds; do
            words=corpus/$tag-$kind.txt
            count=$(wc -l < "$words")
            for program in $programs; do
                command=$(command_of "$program" "$tag")
                # shellcheck disable=SC2086 # the command is words
                perf stat -x, -e instructions:u -o "$out/perf.txt" -- $command "$words" setup > /dev/null
                setup=$(instructions "$out/perf.txt")
                # shellcheck disable=SC2086
                perf stat -x, -e instructions:u -o "$out/perf.txt" -- $command "$words" run "$rounds" > "$out/ns.txt"
                total=$(instructions "$out/perf.txt")
                printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$round" "$tag" "$kind" "$program" "$count" "$rounds" "$setup" "$total" "$(tr ' ' '\t' < "$out/ns.txt")" >> "$out/raw.tsv"
            done
        done
        # What each does with a table before its first word: hyphenz checks
        # one it read from a file, mapped_hyph does the same, and libhyphen
        # parses its text. hypher embeds its tables and does nothing, as
        # hyphenz does with a language it embeds.
        printf '%s\t%s\thyphenz\t%s\t0\n' "$round" "$tag" "$(zig-out/bin/bench-hyphenz "$tag" "zig-out/share/hyphenz/$tag.hyz" load 1001)" >> "$out/load.tsv"
        printf '%s\t%s\tmapped_hyph\t%s\t0\n' "$round" "$tag" "$(rust/target/release/mapped_hyph "rivals/tables/$tag.hyf" "rivals/tables/$tag.hyf" load 1001)" >> "$out/load.tsv"
        printf '%s\t%s\tlibhyphen\t%s\n' "$round" "$tag" "$(zig-out/bin/bench-libhyphen "rivals/tables/$tag.dic" "rivals/tables/$tag.dic" load 21 | tr ' ' '\t')" >> "$out/load.tsv"
    done
    echo "run $round of $runs done" >&2
    round=$((round + 1))
done
rm -f "$out/perf.txt" "$out/ns.txt"
echo "uptime after: $(uptime)" >> "$out/context.txt"

python3 -I summarize.py "$out" | tee "$out/table.md"
