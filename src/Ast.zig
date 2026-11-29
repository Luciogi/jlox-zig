const token = @import("token");
const Token = token.Token;

pub const Binary = struct {
    left: Expr,
    operator: Token,
    right: Expr,
};

pub const Grouping = struct {
    expr: Expr,
};

pub const Literal = struct {
    value: ?token.Literal,
};

pub const Unary = struct {
    operator: Token,
    right: Expr,
};