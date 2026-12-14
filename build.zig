const std = @import("std");

const languages = @import("languages.zig");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const wanted = b.option(
        []const []const u8,
        "languages",
        "The languages to embed, by their tags in languages.zig, or `all`",
    ) orelse &.{};

    // The program that turns patterns into a table runs while the build
    // does, on the machine that builds. It checks what it reads, and it
    // runs once for a language, so it is built safe.
    const compile = b.addExecutable(.{
        .name = "hyphenz-compile",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/main.zig"),
            .target = b.graph.host,
            .optimize = .safe,
        }),
    });
    b.installArtifact(compile);

    // The library with the languages it was asked for, as a project that
    // depends on hyphenz imports it.
    const chosen = choose(b, wanted);
    const hyphenz = b.addModule("hyphenz", .{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
    });
    hyphenz.addImport("tables", addTables(b, compile, chosen));

    // The tables as files, for a program that ships its languages beside
    // itself and reads them with `Table.init`.
    // A project that depends on hyphenz gets them by name, as
    // `dependency.namedLazyPath("en-us.hyz")`.
    for (chosen) |language| {
        const name = b.fmt("{s}.hyz", .{language.tag});
        const file = addTable(b, compile, language);
        b.addNamedLazyPath(name, file);
        b.getInstallStep().dependOn(&b.addInstallFile(file, b.fmt("share/hyphenz/{s}", .{name})).step);
    }

    // The tests hold every language, and the text of its patterns for the
    // plain implementation that the fast one is checked against.
    const tests_module = b.createModule(.{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
    });
    tests_module.addImport("tables", addTables(b, compile, &languages.all));
    tests_module.addImport("sources", addSources(b));
    const filters = b.option([]const []const u8, "test-filter", "Run only the tests whose name holds this") orelse &.{};
    const tests = b.addTest(.{ .name = "hyphenz", .root_module = tests_module, .filters = filters });
    const run_tests = b.addRunArtifact(tests);
    run_tests.has_side_effects = true;
    const test_step = b.step("test", "Run the tests");
    test_step.dependOn(&run_tests.step);

    // A program to try a word with, which holds every language.
    const hyphenate = b.addExecutable(.{
        .name = "hyphenate",
        .root_module = b.createModule(.{
            .root_source_file = b.path("examples/hyphenate.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    const everything = b.createModule(.{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
    });
    everything.addImport("tables", addTables(b, compile, &languages.all));
    hyphenate.root_module.addImport("hyphenz", everything);
    const run_hyphenate = b.addRunArtifact(hyphenate);
    run_hyphenate.addPassthruArgs();
    b.step("hyphenate", "Print words with their breaks: -- <language tag> <word>...").dependOn(&run_hyphenate.step);

    // The README's example, compiled against the library as a program that
    // depends on it sees it, and a check that the README shows that file.
    const example_module = b.createModule(.{
        .root_source_file = b.path("examples/readme.zig"),
        .target = target,
        .optimize = optimize,
    });
    example_module.addImport("hyphenz", everything);
    example_module.addAnonymousImport("en-us.hyz", .{
        .root_source_file = addTable(b, compile, choose(b, &.{"en-us"})[0]),
    });
    const example = b.addTest(.{ .name = "example", .root_module = example_module });
    const run_example = b.addRunArtifact(example);
    run_example.has_side_effects = true;
    const readme = b.addTest(.{ .name = "readme", .root_module = b.createModule(.{
        .root_source_file = b.path("readme.zig"),
        .target = target,
        .optimize = optimize,
    }) });
    const run_readme = b.addRunArtifact(readme);
    run_readme.has_side_effects = true;
    test_step.dependOn(&run_readme.step);
    test_step.dependOn(&run_example.step);

    // The program that makes the two tables of Unicode's data, which are
    // in the repository. It runs when someone asks for it with the file of
    // a new Unicode, never while the library is built, and the step then
    // puts what it wrote over the two files.
    const unicode_module = b.createModule(.{
        .root_source_file = b.path("tools/unicode.zig"),
        .target = b.graph.host,
        .optimize = .safe,
    });
    const unicode = b.addExecutable(.{ .name = "hyphenz-unicode", .root_module = unicode_module });
    const run_unicode = b.addRunArtifact(unicode);
    run_unicode.addArg("--case");
    const case = run_unicode.addOutputFileArg("case.zig");
    run_unicode.addArg("--letters");
    const letters = run_unicode.addOutputFileArg("bounds.zig");
    run_unicode.addPassthruArgs();
    const update = b.addUpdateSourceFiles();
    update.addCopyFileToSource(case, "src/compiler/case.zig");
    update.addCopyFileToSource(letters, "src/letters/bounds.zig");
    b.step("unicode", "Make the tables of Unicode's data again: -- <UnicodeData.txt>").dependOn(&update.step);

    const unicode_tests = b.addTest(.{ .name = "unicode", .root_module = unicode_module, .filters = filters });
    const run_unicode_tests = b.addRunArtifact(unicode_tests);
    run_unicode_tests.has_side_effects = true;
    test_step.dependOn(&run_unicode_tests.step);
}

/// Returns the lines of `languages.zig` for the tags asked for.
fn choose(b: *std.Build, wanted: []const []const u8) []const languages.Language {
    var chosen: std.ArrayList(languages.Language) = .empty;
    for (wanted) |tag| {
        if (std.mem.eql(u8, tag, "all")) return &languages.all;
        const language = for (languages.all) |language| {
            if (std.mem.eql(u8, language.tag, tag)) break language;
        } else std.debug.panic("hyphenz: languages.zig has no language `{s}`", .{tag});
        for (chosen.items) |have| {
            if (std.mem.eql(u8, have.tag, tag)) break;
        } else chosen.append(b.allocator, language) catch @panic("OOM");
    }
    return chosen.items;
}

/// Returns the table of a language, which the compiler writes when the
/// build runs.
fn addTable(b: *std.Build, compile: *std.Build.Step.Compile, language: languages.Language) std.Build.LazyPath {
    const run = b.addRunArtifact(compile);
    run.addArgs(&.{
        "--min-before", b.fmt("{d}", .{language.min_before}),
        "--min-after",  b.fmt("{d}", .{language.min_after}),
    });
    if (language.has_dotless_i) run.addArg("--dotless-i");
    if (language.has_exceptions) {
        run.addArg("--exceptions");
        run.addFileArg(b.path(b.fmt("patterns/txt/hyph-{s}.hyp.txt", .{language.tag})));
    }
    run.addFileArg(b.path(b.fmt("patterns/txt/hyph-{s}.pat.txt", .{language.tag})));
    return run.addOutputFileArg(b.fmt("{s}.hyz", .{language.tag}));
}

/// Returns the module `tables`: the languages as an enum, and for each its
/// tag and the bytes of its table.
fn addTables(b: *std.Build, compile: *std.Build.Step.Compile, chosen: []const languages.Language) *std.Build.Module {
    const files = b.addWriteFiles();
    var source: std.ArrayList(u8) = .empty;
    source.appendSlice(b.allocator,
        \\//! Made by the build of hyphenz from the languages it was asked for.
        \\
        \\pub const Language = enum {
        \\
    ) catch @panic("OOM");
    for (chosen) |language| source.print(b.allocator, "    {f},\n", .{std.zig.fmtId(fieldName(b, language.tag))}) catch @panic("OOM");
    source.appendSlice(b.allocator, "};\n\npub const tags = [_][]const u8{\n") catch @panic("OOM");
    for (chosen) |language| source.print(b.allocator, "    \"{s}\",\n", .{language.tag}) catch @panic("OOM");
    source.appendSlice(b.allocator, "};\n\npub const bytes = [_][]const u8{\n") catch @panic("OOM");
    for (chosen) |language| {
        const name = b.fmt("{s}.hyz", .{language.tag});
        _ = files.addCopyFile(addTable(b, compile, language), name);
        source.print(b.allocator, "    @embedFile(\"{s}\"),\n", .{name}) catch @panic("OOM");
    }
    source.appendSlice(b.allocator, "};\n") catch @panic("OOM");
    return b.createModule(.{ .root_source_file = files.add("tables.zig", source.items) });
}

/// Returns the module `sources`, which only the tests import: the text of
/// each language's patterns and exceptions, in the order of
/// `languages.zig`.
fn addSources(b: *std.Build) *std.Build.Module {
    const files = b.addWriteFiles();
    var source: std.ArrayList(u8) = .empty;
    source.appendSlice(b.allocator,
        \\//! Made by the build of hyphenz for its tests.
        \\
        \\pub const Source = struct {
        \\    tag: []const u8,
        \\    patterns: []const u8,
        \\    exceptions: []const u8,
        \\    min_before: u8,
        \\    min_after: u8,
        \\    has_dotless_i: bool,
        \\};
        \\
        \\pub const all = [_]Source{
        \\
    ) catch @panic("OOM");
    for (languages.all) |language| {
        const patterns = b.fmt("hyph-{s}.pat.txt", .{language.tag});
        _ = files.addCopyFile(b.path(b.fmt("patterns/txt/{s}", .{patterns})), patterns);
        const exceptions = b.fmt("hyph-{s}.hyp.txt", .{language.tag});
        if (language.has_exceptions) _ = files.addCopyFile(b.path(b.fmt("patterns/txt/{s}", .{exceptions})), exceptions);
        source.print(
            b.allocator,
            "    .{{ .tag = \"{s}\", .patterns = @embedFile(\"{s}\"), .exceptions = {s}, .min_before = {d}, .min_after = {d}, .has_dotless_i = {} }},\n",
            .{
                language.tag,
                patterns,
                if (language.has_exceptions) b.fmt("@embedFile(\"{s}\")", .{exceptions}) else "\"\"",
                language.min_before,
                language.min_after,
                language.has_dotless_i,
            },
        ) catch @panic("OOM");
    }
    source.appendSlice(b.allocator, "};\n") catch @panic("OOM");
    return b.createModule(.{ .root_source_file = files.add("sources.zig", source.items) });
}

/// Returns the name of a language's field in `Language`: its tag with `_`
/// for `-`, as std names the fields of an enum.
fn fieldName(b: *std.Build, tag: []const u8) []const u8 {
    const name = b.allocator.dupe(u8, tag) catch @panic("OOM");
    std.mem.replaceScalar(u8, name, '-', '_');
    return name;
}
