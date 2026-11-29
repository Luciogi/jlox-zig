const std = @import("std");
const Allocator = std.mem.Allocator;
const Token = @import("Token").Token;
const TokenType = @import("Token").TokenType;
const Literal = @import("Token").Literal;
const StaticStringMap = std.StaticStringMap;


const Diagnostic = @import("Diagnostic").Diagnostic;

const keywords: StaticStringMap(TokenType) = .initComptime(
    .{
       .{"and", .AND},
       .{"class", .CLASS},
       .{"else", .ELSE},
       .{"false", .FALSE},
       .{"for", .FOR},
       .{"fun", .FUN},
       .{"if", .IF},
       .{"nil", .NIL},
       .{"or", .OR},
       .{"print", .PRINT},
       .{"return", .RETURN},
       .{"super", .SUPER},
       .{"this", .THIS},
       .{"true", .TRUE},
       .{"var", .VAR},
       .{"while", .WHILE},
    }
);

pub const Scanner = struct {
    const Self = @This();

    tokens: std.ArrayList(Token) = .empty,
    start: u32 = 0,
    current: u32 = 0,
    line: u32 = 1,
    diag: *Diagnostic,
    source: []u8,
    multiline_comment: std.Deque(u32) = .empty, // stores line number

    pub fn init(source: []u8, diag: *Diagnostic) Self {
        return .{ .source = source, .diag = diag };
    }

    pub fn deinit(self: *Self, gpa: Allocator) void {
        for (self.tokens.items) |t| {
            t.deinit(gpa);
        }
        self.tokens.deinit(gpa);
        self.multiline_comment.deinit(gpa);
    }

    pub fn scanTokens(self: *Self, gpa: Allocator) ![]Token {
        while(!isAtEnd(self)) {
            self.start = self.current;
            try scanToken(self, gpa);
        }

        try self.tokens.append(gpa, .{
            .token_type = .EOF, .lexeme = "", .literal = null, .line = self.line
        });

        return self.tokens.items;
    }

    fn isAtEnd(self: *Self) bool {
        return self.current >= self.source.len;
    }

    fn advance(self: *Self) u8 {
        const next = self.source[self.current];
        self.current += 1;
        return next;
    }

    fn addSymbolToken(self: *Self, gpa: Allocator, token_type: TokenType) !void {
        try self.tokens.append(gpa, .{
            .token_type = token_type, .lexeme = "", .literal = null, .line = self.line
        });
    }

    fn addToken(self: *Self, gpa: Allocator, token_type: TokenType, literal: Literal) !void {
        const lexeme = try gpa.dupe(u8, self.source[self.start..self.current]);
        try self.tokens.append(gpa, .{
            .token_type = token_type,
            .lexeme = lexeme,
            .literal = literal,
            .line = self.line,
        });
    }

    fn scanToken(self: *Self, gpa: Allocator) !void {
        const c: u8 = advance(self);
        while (self.multiline_comment.len > 0 and !isAtEnd(self)) {
           if (matchAndAdvance(self, '*') and matchAndAdvance(self, '/') ) {
                _ = self.multiline_comment.popFront();
                return;
           }
           if (matchAndAdvance(self, '/') and matchAndAdvance(self, '*') ) {
                try self.multiline_comment.pushFront(gpa, self.line);
           }
           if (peek(self) == '\n') self.line += 1;
            _ = advance(self);
        }


        if (self.multiline_comment.len > 0) {
            if (isAtEnd(self)) {
                const msg = try gpa.print(
                    "Unterminated multiline comment. Starts at line number {}",
                    .{self.multiline_comment.front() orelse 0}
                );
                try self.diag.addError(self.line, msg);
            }
            // do not process any tokens when multiline comment is started
            return;
        }

        switch(c) {
            '(' => try addSymbolToken(self, gpa, .LEFT_PAREN),
            ')' => try addSymbolToken(self, gpa, .RIGHT_PAREN),
            '{' => try addSymbolToken(self, gpa, .RIGHT_BRACE),
            '}' => try addSymbolToken(self, gpa, .LEFT_BRACE),
            ',' => try addSymbolToken(self, gpa, .COMMA),
            '.' => try addSymbolToken(self, gpa, .DOT),
            '-' => try addSymbolToken(self, gpa, .MINUS),
            '+' => try addSymbolToken(self, gpa, .PLUS),
            ';' => try addSymbolToken(self, gpa, .SEMICOLON),
            '*' => {
                if (matchAndAdvance(self, '/')) {
                    try self.diag.addError(self.line, "Invalid end of multiline comment");
                } else {
                    try addSymbolToken(self, gpa, .STAR);
                }
            },
            '!' => {
                try addSymbolToken(self, gpa,
                    if (matchAndAdvance(self, '=')) .BANG_EQUAL else .BANG
                );
            },
            '=' => {
                try addSymbolToken(self, gpa,
                    if (matchAndAdvance(self, '=')) .EQUAL_EQUAL else .EQUAL
                );
            },
            '<' => {
                try addSymbolToken(self, gpa,
                    if (matchAndAdvance(self, '=')) .LESS_EQUAL else .LESS
                );
            },
            '>' => {
                try addSymbolToken(self, gpa,
                    if (matchAndAdvance(self, '=')) .GREATER_EQUAL else .GREATER
                );
            },
            '/' => {
                if (matchAndAdvance(self, '*')) {
                    try self.multiline_comment.pushFront(gpa, self.line);
                }
                else if (matchAndAdvance(self, '/')) {
                    while (peek(self) != '\n' and !isAtEnd(self)) {
                        _ = advance(self);
                    }
                } else {
                    try addSymbolToken(self, gpa, .SLASH);
                }
            },
            ' ',
            '\r',
            '\t' => return, // Ignore whitespace
            '\n' => self.line += 1,
            '"' => try string(self, gpa),
            else => {
                if (std.ascii.isDigit(c)) {
                    try number(self, gpa);
                } else if (isAlphaWithUnderscore(c)) {
                    try identifier(self, gpa);
                } else {
                    const msg = try std.fmt.allocPrint(gpa, "Unexpected character {c}", .{c});
                    try self.diag.addError(self.line, msg);
                }
            }
        }
    }

    fn identifier(self: *Self, gpa: Allocator,) !void {
        // maximal munch tactic
        while (isAlphaNumeric(peek(self))) _ = advance(self);

        const text: []const u8 = self.source[self.start .. self.current];
        const may_be_keyword_token: ?TokenType = keywords.get(text);
        if (may_be_keyword_token) |token_type| {
            try addSymbolToken(self, gpa, token_type);
        }
        else {
            try addSymbolToken(self, gpa, .IDENTIFIER);
        }
    }

    fn isAlphaWithUnderscore(c: u8) bool {
        return std.ascii.isAlphabetic(c) or c == '_';
    }

    fn isAlphaNumeric(c: u8) bool {
        return isAlphaWithUnderscore(c) or std.ascii.isDigit(c);
    }

    fn number(self: *Self, gpa: Allocator) !void {
        while(std.ascii.isDigit(peek(self))) _ = advance(self);

        // Look for a fractional part
        if (peek(self) == '.' and std.ascii.isDigit(peekNext(self))) {
            // Consume the "."
            _ = advance(self);

            while(std.ascii.isDigit(peek(self))) _ = advance(self);
        }

        const value = self.source[self.start..self.current];
        try addToken(self, gpa, .NUMBER, .{ .double = try std.fmt.parseFloat(f32, value) });
    }

    fn matchAndAdvance(self: *Self, expected: u8) bool {
        if(isAtEnd(self)) return false;
        if(self.source[self.current] != expected) return false;

        self.current += 1;
        return true;
    }

    fn peek(self: *Self) u8 {
        if(isAtEnd(self)) return '\x00'; // '\0'
        return self.source[self.current];
    }

    fn peekNext(self: *Self) u8 {
        if(self.current + 1 >= self.source.len) return '\x00'; // null character '\0'
        return self.source[self.current + 1];
    }

    fn string(self: *Self, gpa: Allocator) !void {
        while(peek(self) != '"' and !isAtEnd(self)) {
            if(peek(self) == '\n') self.line += 1;
            _ = advance(self);
        }
        if(isAtEnd(self)) {
            try self.diag.addError(self.line, "Unterminated string");
            return;
        }

        // The closing "
        _ = advance(self);

        // Trim the surrounding quotes
        const value = self.source[(self.start + 1) .. (self.current - 1)];
        try addToken(self, gpa, .STRING, .{ .string = value });
    }
};