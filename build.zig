const std = @import("std");

// Although this function looks imperative, it does not perform the build
// directly and instead it mutates the build graph (`b`) that will be then
// executed by an external runner. The functions in `std.Build` implement a DSL
// for defining build steps and express dependencies between them, allowing the
// build runner to parallelize the build automatically (and the cache system to
// know when a step doesn't need to be re-run).
pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const diag_mod = b.createModule(.{
        .root_source_file = b.path("src/Diagnostic.zig"),
        .target = target,
        .optimize = optimize,
    });

    const token_mod = b.createModule(.{
        .root_source_file = b.path("src/Token.zig"),
        .target = target,
        .optimize = optimize,
    });

    const scanner_mod = b.createModule(.{
        .root_source_file = b.path("src/Scanner.zig"),
        .target = target,
        .optimize = optimize,
    });

    const expr_mod = b.createModule(.{
        .root_source_file = b.path("src/Expr.zig"),
        .target = target,
        .optimize = optimize,
    });
    expr_mod.addImport("token", token_mod);

    const astprinter_mod = b.createModule(.{
        .root_source_file = b.path("src/AstPrinter.zig"),
        .target = target,
        .optimize = optimize,
    });

    astprinter_mod.addImport("expr", expr_mod);

    scanner_mod.addImport("Diagnostic", diag_mod);
    scanner_mod.addImport("Token", token_mod);

    const exe = b.addExecutable(.{
        .name = "jlox",
        .root_module = b.createModule(.{
            // b.createModule defines a new module just like b.addModule but,
            // unlike b.addModule, it does not expose the module to consumers of
            // this package, which is why in this case we don't have to give it a name.
            .root_source_file = b.path("src/main.zig"),
            // Target and optimization levels must be explicitly wired in when
            // defining an executable or library (in the root module), and you
            // can also hardcode a specific target for an executable or library
            // definition if desireable (e.g. firmware for embedded devices).
            .target = target,
            .optimize = optimize,
        }),
    });


    exe.root_module.addImport("Diagnostic", diag_mod);
    exe.root_module.addImport("Token", token_mod);
    exe.root_module.addImport("Scanner", scanner_mod);
    exe.root_module.addImport("ast_printer", astprinter_mod);
    exe.root_module.addImport("expr", expr_mod);

 

    b.installArtifact(exe);

    const run_step = b.step("run", "Run the app");

    const run_cmd = b.addRunArtifact(exe);
    run_step.dependOn(&run_cmd.step);


    run_cmd.step.dependOn(b.getInstallStep());

    run_cmd.addPassthruArgs();
}
