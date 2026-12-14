/* The benchmark's program for libhyphen. It takes the arguments of
 * bench/hyphenz.zig and does the same work:
 *
 *     bench-libhyphen <dictionary> <words> run <rounds>
 *     bench-libhyphen <dictionary> <words> setup
 *     bench-libhyphen <dictionary> <words> print
 *     bench-libhyphen <dictionary> <dictionary> load <times>
 *
 * The first argument is the .dic file that fetch.sh made of the language's
 * patterns. libhyphen reads it into memory before its first word, and
 * `load` times that and prints the bytes it allocated.
 */
#define _GNU_SOURCE
#include <malloc.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#include "hyphen.h"

static long long now(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return ts.tv_sec * 1000000000LL + ts.tv_nsec;
}

static int compare(const void *a, const void *b) {
    long long x = *(const long long *)a, y = *(const long long *)b;
    return (x > y) - (x < y);
}

int main(int argc, char **argv) {
    if (argc < 4) {
        fprintf(stderr, "usage: bench-libhyphen <dictionary> <words> run|setup|print|load [count]\n");
        return 1;
    }
    const char *mode = argv[3];
    size_t count = argc > 4 ? strtoull(argv[4], NULL, 10) : 1;

    if (strcmp(mode, "load") == 0) {
        long long *times = malloc(count * sizeof *times);
        size_t before = mallinfo2().uordblks;
        size_t held = 0;
        for (size_t i = 0; i < count; i++) {
            long long start = now();
            HyphenDict *dict = hnj_hyphen_load(argv[1]);
            times[i] = now() - start;
            if (!dict) return 1;
            held = mallinfo2().uordblks - before;
            hnj_hyphen_free(dict);
        }
        qsort(times, count, sizeof *times, compare);
        printf("%lld %zu\n", times[count / 2], held);
        return 0;
    }

    HyphenDict *dict = hnj_hyphen_load(argv[1]);
    if (!dict) {
        fprintf(stderr, "bench-libhyphen: cannot load %s\n", argv[1]);
        return 1;
    }
    FILE *file = fopen(argv[2], "rb");
    if (!file) return 1;
    fseek(file, 0, SEEK_END);
    long size = ftell(file);
    fseek(file, 0, SEEK_SET);
    char *bytes = malloc(size + 1);
    if (fread(bytes, 1, size, file) != (size_t)size) return 1;
    bytes[size] = 0;

    size_t words_len = 0, words_cap = 1 << 16;
    char **words = malloc(words_cap * sizeof *words);
    int *lens = malloc(words_cap * sizeof *lens);
    for (char *line = bytes; line < bytes + size;) {
        char *end = memchr(line, '\n', bytes + size - line);
        if (!end) end = bytes + size;
        if (end > line) {
            if (words_len == words_cap) {
                words_cap *= 2;
                words = realloc(words, words_cap * sizeof *words);
                lens = realloc(lens, words_cap * sizeof *lens);
            }
            words[words_len] = line;
            lens[words_len++] = (int)(end - line);
        }
        *end = 0;
        line = end + 1;
    }

    /* The word's bytes and five more, as hyphen.h asks. */
    static char hyphens[4096];
    static char shown[8192];
    char **rep = NULL;
    int *pos = NULL, *cut = NULL;

    if (strcmp(mode, "print") == 0) {
        for (size_t i = 0; i < words_len; i++) {
            if (hnj_hyphen_hyphenate2(dict, words[i], lens[i], hyphens, shown, &rep, &pos, &cut)) return 1;
            /* The library writes a break as `=`. */
            for (char *c = shown; *c; c++) if (*c == '=') *c = '-';
            puts(shown);
        }
        return 0;
    }

    size_t rounds = strcmp(mode, "run") == 0 ? count : 0;
    size_t found = 0;
    long long start = now();
    for (size_t round = 0; round < rounds; round++) {
        for (size_t i = 0; i < words_len; i++) {
            if (hnj_hyphen_hyphenate2(dict, words[i], lens[i], hyphens, NULL, &rep, &pos, &cut)) return 1;
            /* A break is an odd digit, one for each character up to a
             * zero byte, and the library returns no count of them. */
            for (const char *digit = hyphens; *digit; digit++) found += *digit & 1;
        }
    }
    long long elapsed = now() - start;
    size_t searched = rounds * words_len;
    printf("%.2f %zu\n", searched ? (double)elapsed / searched : 0.0, rounds ? found / rounds : 0);
    return 0;
}
