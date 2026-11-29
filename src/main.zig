const std = @import("std");
const Io = std.Io;
const Allocator = std.mem.Allocator;
const Diagnostic = @import("Diagnostic").Diagnostic;
const Scanner = @import("Scanner").Scanner;

const token = @import("Token");
const Token = token.Token;
const TokenType = token.TokenType;

const ast_printer = @import("ast_printer");
const expr = @import("expr");

var stdout_buffer: [1024]u8 = undefined;
var stdin_buffer: [1024]u8 = undefined;
var stderr_buffer: [1024]u8 = undefined;

fn runFile(io: Io, gpa: Allocator, path: []const u8, diag: *Diagnostic) !void {
    const file_bytes = try Io.Dir.cwd().readFileAlloc(io, path, gpa, .unlimited);
    defer gpa.free(file_bytes);

    try run(io, gpa, file_bytes, diag);

    if (diag.hasError()) {
        const error_str = try diag.toString();
        defer gpa.free(error_str);
        std.log.defaultLog(.err, .SCANNER, "{s}\n", .{ error_str });
        std.process.exit(65);
    }
}

fn runPrompt(io: Io, gpa: Allocator, diag: *Diagnostic) !void {
    var stdin_file_reader = Io.File.Reader.init(.stdin(), io, &stdin_buffer);
    const stdin_reader = &stdin_file_reader.interface;

    var stdout_file_writer: Io.File.Writer = .init(.stdout(), io, &stdout_buffer);
    const stdout_writer = &stdout_file_writer.interface;

    while(true) {
        try stdout_writer.print("> ", .{});
        try stdout_writer.flush();
        const line: []u8 = try stdin_reader.takeDelimiter('\n') orelse break;

        try run(io, gpa, line, diag);
        if (diag.hasError()) {
            const error_str = try diag.toString();
            defer diag.gpa.free(error_str);

            std.log.defaultLog(.err, .SCANNER, "{s}\n", .{ error_str });
            diag.reset();
        }
    }
}

fn run(io: Io, gpa: Allocator, source: []u8, diag: *Diagnostic) !void {
    var stdout_file_writer: Io.File.Writer = .init(.stdout(), io, &stdout_buffer);
    const stdout_writer = &stdout_file_writer.interface;


    var scanner: Scanner = .init(source, diag);
    defer scanner.deinit(gpa);

    const tokens: []Token = try scanner.scanTokens(gpa);

    for (tokens) |t| {
        const token_str = try t.toString(gpa);
        defer gpa.free(token_str);
        try stdout_writer.print("{s}\n", .{ token_str });
        try stdout_writer.flush();
    }

    const lit_123 = expr.Literal{ .value = .{ .double = 123 } };
    const unary = expr.Unary{
        .operator = Token.init(TokenType.MINUS, "-", null, 1),
        .right = &.{ .literal = lit_123 },
    };

    const lit_45 = expr.Literal{ .value = .{ .double = 45.67 } };
    const grouping = expr.Grouping{
        .expr = &.{ .literal = lit_45 },
    };

    const binary = expr.Binary{
        .left = &.{ .unary = unary },
        .operator = Token.init(TokenType.STAR, "*", null, 1),
        .right = &.{ .grouping = grouping },
    };

    const e: *const expr.Expr = &.{ .binary = binary };

    const ast_str = try ast_printer.print(gpa, e);
    defer gpa.free(ast_str);
    std.debug.print("\nAST {s}\n", .{ ast_str });
}

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    const arena: std.mem.Allocator = init.arena.allocator();
    // defer init.arena.deinit();

    const gpa: std.mem.Allocator = init.gpa;

    var stdout_file_writer: Io.File.Writer = .init(.stdout(), io, &stdout_buffer);
    const stdout_writer = &stdout_file_writer.interface;

    var diag: Diagnostic = .init(arena);
    defer diag.deinit();

    const args = try init.minimal.args.toSlice(arena);
    if (args.len > 2) {
        try stdout_writer.print("Usage: jlox [script]\n", .{});
        try stdout_writer.flush();
        std.process.exit(64);
    } else if (args.len == 2) {
        try runFile(io, arena, args[1], &diag);
    } else {
        try runPrompt(io, gpa, &diag);
    }
}
