const expr = @import("expr");
const std = @import("std");
const Token = @import("Token").Token;
const TokenType = @import("Token").TokenType;

const Allocator = std.mem.Allocator;

// My note: recurrsive calls would not infer error types
const PrintError = Allocator.Error || error{BufferTooSmall};

fn parenthesize(gpa: Allocator, name: []const u8, exprs: []const *const expr.Expr) PrintError![]u8{
    var str = std.ArrayList(u8).empty;
    try str.append(gpa, '(');
    try str.appendSlice(gpa, name);
    for (exprs) |e| {
        try str.append(gpa, ' ');
        const res = try Visitor.visit(gpa, e);
        defer gpa.free(res);
        try str.appendSlice(gpa, res);
    }
    try str.append(gpa, ')');
    return try str.toOwnedSlice(gpa);
}

const Visitor = struct {
    pub fn visit(gpa: Allocator, e: *const expr.Expr) PrintError![]const u8 {
        const res: []const u8 = switch(e.*) {
            .literal => |l| try visitLiteralExpr(gpa, l),
            .unary => |u| try visitUnaryExpr(gpa, u),
            .binary => |b| try visitBinaryExpr(gpa, b),
            .grouping => |g| try visitGroupingExpr(gpa, g),
        };
        return res;
    }
    fn visitLiteralExpr(gpa: Allocator, e: expr.Literal) PrintError![]const u8 {
        if (e.value) |v| return try v.toString(gpa);
        return "nil";
    }
    fn visitUnaryExpr(gpa: Allocator, e: expr.Unary) PrintError![]const u8 {
        return try parenthesize(gpa, e.operator.lexeme, &[_]*const expr.Expr{ e.right });
    }
    fn visitBinaryExpr(gpa: Allocator, e: expr.Binary) PrintError![]const u8 {
        return try parenthesize(gpa, e.operator.lexeme, &[_]*const expr.Expr{ e.left, e.right });
    }
    fn visitGroupingExpr(gpa: Allocator, e: expr.Grouping) PrintError![]const u8 {
        return try parenthesize(gpa, "group", &[_]*const expr.Expr{ e.expr });
    }
};

pub fn print(gpa: Allocator, e: *const expr.Expr) ![]const u8 {
    return try Visitor.visit(gpa, e);
}
