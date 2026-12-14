//! The benchmark's program for hypher. It takes the arguments of
//! bench/hyphenz.zig and does the same work. hypher embeds its languages
//! and does nothing before its first word, so it has no `load`.

use std::hint::black_box;
use std::io::Write;
use std::time::Instant;

use hypher::{hyphenate, Lang};

fn main() {
    let args: Vec<String> = std::env::args().collect();
    if args.len() < 4 {
        eprintln!("usage: bench-hypher <language> <words> run|setup|print [count]");
        std::process::exit(1);
    }
    let lang = match args[1].as_str() {
        "en-us" => Lang::English,
        "de-1996" => Lang::German,
        "ru" => Lang::Russian,
        other => {
            eprintln!("bench-hypher: no language {other}");
            std::process::exit(1);
        }
    };
    let mode = args[3].as_str();
    let count: usize = args.get(4).map_or(1, |n| n.parse().unwrap());
    let text = std::fs::read_to_string(&args[2]).unwrap();
    let words: Vec<&str> = text.lines().filter(|line| !line.is_empty()).collect();

    if mode == "print" {
        let mut out = std::io::BufWriter::new(std::io::stdout().lock());
        for word in &words {
            let mut first = true;
            for syllable in hyphenate(word, lang) {
                if !first {
                    out.write_all(b"-").unwrap();
                }
                out.write_all(syllable.as_bytes()).unwrap();
                first = false;
            }
            out.write_all(b"\n").unwrap();
        }
        return;
    }

    let rounds = if mode == "run" { count } else { 0 };
    let mut found = 0usize;
    let start = Instant::now();
    for _ in 0..rounds {
        for word in &words {
            // A word of n syllables has n - 1 breaks, and an empty word
            // has no syllable.
            found += hyphenate(black_box(word), lang).count().saturating_sub(1);
        }
    }
    let elapsed = start.elapsed().as_nanos() as f64;
    black_box(found);
    let searched = (rounds * words.len()).max(1);
    println!("{:.2} {}", elapsed / searched as f64, found / rounds.max(1));
}
