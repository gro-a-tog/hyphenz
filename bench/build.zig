//! Builds the benchmark's programs for hyphenz and for libhyphen, which
//! `fetch.sh` puts under `rivals/`. Cargo builds the Rust rivals, and
//! `run.sh` runs everything.

const std = @import("std");

/// The languages the benchmark measures: English, German with its long
/// compounds, and Russian for another script.
const languages = [_][]const u8{ "en-us", "de-1996", "ru" };

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const hyphenz = b.dependency("hyphenz", .{
        .target = target,
        .optimize = .fast,
        .languages = @as([]const []const u8, &languages),
    });

    const ours = b.addExecutable(.{
        .name = "bench-hyphenz",
        .root_module = b.createModule(.{
            .root_source_file = b.path("hyphenz.zig"),
            .target = target,
            .optimize = .fast,
        }),
    });
    ours.root_module.addImport("hyphenz", hyphenz.module("hyphenz"));
    b.installArtifact(ours);
    // The tables as files too, for the time a program takes to check one
    // that it maps.
    for (languages) |tag| {
        const name = b.fmt("{s}.hyz", .{tag});
        b.getInstallStep().dependOn(&b.addInstallFile(hyphenz.namedLazyPath(name), b.fmt("share/hyphenz/{s}", .{name})).step);
    }

    const libhyphen = b.addExecutable(.{
        .name = "bench-libhyphen",
        .root_module = b.createModule(.{
            .target = target,
            .optimize = .fast,
            .link_libc = true,
        }),
    });
    libhyphen.root_module.addIncludePath(b.path("rivals/libhyphen"));
    libhyphen.root_module.addCSourceFiles(.{
        .files = &.{ "libhyphen.c", "rivals/libhyphen/hyphen.c", "rivals/libhyphen/hnjalloc.c" },
        .flags = &.{"-O3"},
    });
    b.installArtifact(libhyphen);
}
