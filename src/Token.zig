const std = @import("std");
const Allocator = std.mem.Allocator;
const ArrayList = std.ArrayList;

pub const TokenType = enum {
  // Single-character tokens.
  LEFT_PAREN, RIGHT_PAREN, LEFT_BRACE, RIGHT_BRACE,
  COMMA, DOT, MINUS, PLUS, SEMICOLON, SLASH, STAR,

  // One or two character tokens.
  BANG, BANG_EQUAL,
  EQUAL, EQUAL_EQUAL,
  GREATER, GREATER_EQUAL,
  LESS, LESS_EQUAL,

  // Literals.
  IDENTIFIER, STRING, NUMBER,

  // Keywords.
  AND, CLASS, ELSE, FALSE, FUN, FOR, IF, NIL, OR,
  PRINT, RETURN, SUPER, THIS, TRUE, VAR, WHILE,

  EOF
};

pub const Literal = union(enum) {
  double: f32,
  string: []const u8,

  pub fn toString(self: Literal, gpa: Allocator) ![]u8 {
    var buf: ArrayList(u8) = .empty;
    switch(self) {
      .double => {
        var temp_buf: [53]u8 = undefined;
        const res = try std.fmt.float.render(&temp_buf, self.double, .{ .mode = .decimal });
        try buf.appendSlice(gpa, res);
      },
      .string => try buf.appendSlice(gpa, self.string),
    }
    return buf.toOwnedSlice(gpa);
  }
};

pub const Token = struct {
    token_type: TokenType,
    lexeme: []const u8,
    literal: ?Literal,
    line: u32,

    pub fn init(token_type: TokenType, lexeme: []const u8, literal: ?Literal, line: u8) Token {
      return .{
          .token_type = token_type,
          .lexeme = lexeme,
          .literal = literal,
          .line = line,
      };
    }
    pub fn deinit(self: Token, gpa: Allocator) void {
      gpa.free(self.lexeme);
      if (self.literal) |val| {
        switch (val) {
          .double => {},
          .string => {},
        }
      }
    }
    pub fn toString(self: Token, gpa: Allocator) ![]u8 {
      var literal: []const u8 = "";
      if (self.literal) |value| {
        literal = try value.toString(gpa);
      }
      defer gpa.free(literal);
      return try std.fmt.allocPrint(gpa, "{s} {s} {s}", .{@tagName(self.token_type), self.lexeme, literal});
    }
};