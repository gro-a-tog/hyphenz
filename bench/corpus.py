"""Fetches what the benchmark hyphenates and writes it as files of words.

    python3 -I bench/corpus.py

For each of English, German and Russian it writes two files under
bench/corpus/, which git ignores, a word on each line and in small letters,
since libhyphen and mapped_hyph leave the lowering to their caller:

- <tag>-text.txt: the words of running text in the order they stand, each
  as often as it stands, from four long articles of the language's
  Wikipedia.
- <tag>-dict.txt: 100,000 words taken evenly from a dictionary: for English
  /usr/share/dict/web2, for German and Russian a word list fetched from its
  repository.

A word is a run of letters. bench/corpus/SOURCES.txt records where each
file came from, the revision of each article, and each file's SHA-256, and
run.sh copies it beside its results.
"""

import hashlib
import json
import os
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

ARTICLES = {
    "en-us": ("en", ["United States", "World War II", "Evolution", "History of science"]),
    "de-1996": ("de", ["Deutschland", "Zweiter Weltkrieg", "Evolution", "Geschichte Deutschlands"]),
    "ru": ("ru", ["Россия", "Вторая мировая война", "Эволюция", "История России"]),
}
DICTIONARIES = {
    "en-us": ("/usr/share/dict/web2", "utf-8"),
    "de-1996": ("https://raw.githubusercontent.com/enz/german-wordlist/1071d87d9535b57b80ec076c699f2578a28ee9dc/words", "utf-8"),
    "ru": ("https://raw.githubusercontent.com/danakt/russian-words/d68c007fe9260d2d40ce413f13f77335c5af1e62/russian.txt", "windows-1251"),
}
DICTIONARY_WORDS = 100_000
WORD = re.compile(r"[^\W\d_]+")
AGENT = {"User-Agent": "hyphenz-benchmark/0.1 (fetches twelve articles once)"}


def fetch(url):
    # Wikipedia answers 429 to requests that come too close together.
    for wait in (0, 5, 15, 45):
        time.sleep(wait)
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers=AGENT)) as response:
                return response.read()
        except urllib.error.HTTPError as error:
            if error.code != 429:
                raise
    raise SystemExit(f"corpus.py: {url} keeps answering 429")


def article(wiki, title):
    query = urllib.parse.urlencode(
        {
            "action": "query",
            "prop": "extracts|revisions",
            "rvprop": "ids",
            "explaintext": 1,
            "format": "json",
            "redirects": 1,
            "titles": title,
        }
    )
    pages = json.loads(fetch(f"https://{wiki}.wikipedia.org/w/api.php?{query}"))["query"]["pages"]
    page = next(iter(pages.values()))
    return page["extract"], page["revisions"][0]["revid"]


def write(path, words, sources):
    data = "".join(word + "\n" for word in words).encode("utf-8")
    with open(path, "wb") as out:
        out.write(data)
    longest = max(words, key=len)
    sources.append(
        f"{os.path.basename(path)}: {len(words)} words, the longest {len(longest)} letters,"
        f" sha256 {hashlib.sha256(data).hexdigest()}"
    )


def main():
    out = os.path.join(os.path.dirname(os.path.abspath(sys.argv[0])), "corpus")
    os.makedirs(out, exist_ok=True)
    sources = []
    for tag, (wiki, titles) in ARTICLES.items():
        words = []
        for title in titles:
            text, revision = article(wiki, title)
            words += [word.lower() for word in WORD.findall(text)]
            sources.append(f"{tag}-text.txt: https://{wiki}.wikipedia.org/wiki/{title.replace(' ', '_')} at revision {revision}")
        write(os.path.join(out, f"{tag}-text.txt"), words, sources)

        source, encoding = DICTIONARIES[tag]
        raw = open(source, "rb").read() if source.startswith("/") else fetch(source)
        entries = sorted({word.lower() for word in WORD.findall(raw.decode(encoding))})
        step = max(1, len(entries) // DICTIONARY_WORDS)
        sources.append(f"{tag}-dict.txt: every {step}th of the {len(entries)} words of {source}")
        write(os.path.join(out, f"{tag}-dict.txt"), entries[::step][:DICTIONARY_WORDS], sources)
    with open(os.path.join(out, "SOURCES.txt"), "w", encoding="utf-8") as record:
        record.write("\n".join(sources) + "\n")
    print("\n".join(sources))


main()
