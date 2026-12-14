//! Compiles a libhyphen .dic file into the .hyf table that mapped_hyph
//! reads, as its own `hyf_compile` does.
//!
//!     hyf_compile <dictionary> <table>

fn main() {
    let args: Vec<String> = std::env::args().collect();
    if args.len() != 3 {
        eprintln!("usage: hyf_compile <dictionary> <table>");
        std::process::exit(1);
    }
    let dictionary = std::fs::File::open(&args[1]).unwrap();
    let mut table = std::fs::File::create(&args[2]).unwrap();
    mapped_hyph::builder::compile(dictionary, &mut table, true).unwrap();
}
