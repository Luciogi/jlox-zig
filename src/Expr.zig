const token = @import("token");
const Token = token.Token;

pub const Binary = struct {
    left: *const Expr, // It cannot be `left: Expr` because it would create recurrsive dependency with Expr tagged union
    operator: Token,
    right: *const Expr,
};

pub const Grouping = struct {
    expr: *const Expr,
};

pub const Literal = struct {
    value: ?token.Literal,
};

pub const Unary = struct {
    operator: Token,
    right: *const Expr,
};

pub const Expr = union(enum) {
    literal: Literal,
    unary: Unary,
    binary: Binary,
    grouping: Grouping,
};