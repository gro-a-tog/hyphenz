//! The benchmark's program for hyphenz. Each rival has one that takes the
//! same arguments and does the same work, so `run.sh` drives all four
//! alike.
//!
//!     bench-hyphenz <language> <words> run <rounds>
//!     bench-hyphenz <language> <words> setup
//!     bench-hyphenz <language> <words> print
//!     bench-hyphenz <language> <table> load <times>
//!
//! `run` counts the breaks of every word of the file, a word on each line,
//! `rounds` times over, and prints the nanoseconds one word took by its own
//! clock and the breaks of one round. `setup` does all but the counting, so
//! that the instructions of `run` less those of `setup` are the counting's.
//! `print` writes each word with its breaks, which `run.sh` compares with
//! what the rivals write. `load` checks a table read from a file, which is
//! all a program does before its first word when it ships its languages
//! beside itself; one that embeds them does nothing at all.

const std = @import("std");

const hyphenz = @import("hyphenz");

pub fn main(init: std.process.Init) !void {
    const arena = init.arena.allocator();
    const io = init.io;
    const args = try init.minimal.args.toSlice(arena);
    if (args.len < 4) fatal("usage: bench-hyphenz <language> <words> run|setup|print|load [count]", .{});
    const mode = args[3];
    const count: usize = if (args.len > 4) try std.fmt.parseInt(usize, args[4], 10) else 1;

    var buffer: [1 << 16]u8 = undefined;
    var stdout = std.Io.File.stdout().writer(io, &buffer);
    const out = &stdout.interface;
    defer out.flush() catch {};

    const bytes = try std.Io.Dir.cwd().readFileAlloc(io, args[2], arena, .unlimited);
    if (std.mem.eql(u8, mode, "load")) {
        const times = try arena.alloc(u64, count);
        for (times) |*time| {
            const start = std.Io.Clock.awake.now(io);
            const loaded = try hyphenz.Table.init(bytes);
            time.* = @intCast(start.durationTo(std.Io.Clock.awake.now(io)).nanoseconds);
            std.mem.doNotOptimizeAway(loaded);
        }
        std.mem.sort(u64, times, {}, std.sort.asc(u64));
        try out.print("{d}\n", .{times[times.len / 2]});
        return;
    }

    const language = hyphenz.lookup(args[1]) orelse fatal("no patterns for {s}", .{args[1]});
    const table = hyphenz.table(language);
    var words: std.ArrayList([]const u8) = .empty;
    var lines = std.mem.tokenizeScalar(u8, bytes, '\n');
    while (lines.next()) |line| try words.append(arena, line);

    if (std.mem.eql(u8, mode, "print")) {
        for (words.items) |word| {
            var start: usize = 0;
            var breaks = table.hyphenate(word, .{});
            while (breaks.next()) |offset| {
                try out.print("{s}-", .{word[start..offset]});
                start = offset;
            }
            try out.print("{s}\n", .{word[start..]});
        }
        return;
    }

    const rounds: usize = if (std.mem.eql(u8, mode, "run")) count else 0;
    var found: usize = 0;
    const start = std.Io.Clock.awake.now(io);
    for (0..rounds) |_| {
        for (words.items) |word| {
            var breaks = table.hyphenate(word, .{});
            while (breaks.next()) |_| found += 1;
        }
    }
    const elapsed: u64 = @intCast(start.durationTo(std.Io.Clock.awake.now(io)).nanoseconds);
    std.mem.doNotOptimizeAway(found);
    const searched = @max(1, rounds * words.items.len);
    try out.print("{d:.2} {d}\n", .{
        @as(f64, @floatFromInt(elapsed)) / @as(f64, @floatFromInt(searched)),
        found / @max(1, rounds),
    });
}

fn fatal(comptime format: []const u8, args: anytype) noreturn {
    std.debug.print("bench-hyphenz: " ++ format ++ "\n", args);
    std.process.exit(1);
}
