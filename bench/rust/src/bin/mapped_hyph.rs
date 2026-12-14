//! The benchmark's program for mapped_hyph. It takes the arguments of
//! bench/hyphenz.zig and does the same work. Its first argument is the
//! .hyf file that fetch.sh compiled from the language's patterns, and
//! `load` times what Firefox does with one before its first word: wrap the
//! bytes and check that they are a table.

use std::hint::black_box;
use std::io::Write;
use std::time::Instant;

use mapped_hyph::Hyphenator;

fn main() {
    let args: Vec<String> = std::env::args().collect();
    if args.len() < 4 {
        eprintln!("usage: bench-mapped_hyph <table> <words> run|setup|print|load [count]");
        std::process::exit(1);
    }
    let mode = args[3].as_str();
    let count: usize = args.get(4).map_or(1, |n| n.parse().unwrap());
    let table = std::fs::read(&args[1]).unwrap();

    if mode == "load" {
        let mut times: Vec<u128> = (0..count)
            .map(|_| {
                let start = Instant::now();
                let hyphenator = Hyphenator::new(black_box(&table));
                let valid = hyphenator.is_valid_hyphenator();
                let elapsed = start.elapsed().as_nanos();
                assert!(black_box(valid));
                elapsed
            })
            .collect();
        times.sort();
        println!("{}", times[times.len() / 2]);
        return;
    }

    let hyphenator = Hyphenator::new(&table);
    assert!(hyphenator.is_valid_hyphenator());
    let text = std::fs::read_to_string(&args[2]).unwrap();
    let words: Vec<&str> = text.lines().filter(|line| !line.is_empty()).collect();

    if mode == "print" {
        let mut out = std::io::BufWriter::new(std::io::stdout().lock());
        for word in &words {
            out.write_all(hyphenator.hyphenate_word(word, '-').as_bytes()).unwrap();
            out.write_all(b"\n").unwrap();
        }
        return;
    }

    let rounds = if mode == "run" { count } else { 0 };
    let mut found = 0usize;
    // One value for each byte of the word, as the library asks.
    let mut values = [0u8; 4096];
    let start = Instant::now();
    for _ in 0..rounds {
        for word in &words {
            found += hyphenator.find_hyphen_values(black_box(word), &mut values[..word.len()]).max(0) as usize;
        }
    }
    let elapsed = start.elapsed().as_nanos() as f64;
    black_box(found);
    let searched = (rounds * words.len()).max(1);
    println!("{:.2} {}", elapsed / searched as f64, found / rounds.max(1));
}
