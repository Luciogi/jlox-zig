const std = @import("std");
const Allocator = std.mem.Allocator;
const ArrayList = std.ArrayList;

const Error = struct {
    line: u32,
    msg: []const u8,
};

pub const Diagnostic = struct {
    const Self = @This();
    errors: ArrayList(Error) = .empty,
    gpa: Allocator,

    pub fn init(gpa: Allocator) Self {
        return .{
            .gpa = gpa,
        };
    }
    pub fn deinit(self: *Self) void {
        for (self.errors.items) |e| {
            self.gpa.free(e.msg);
        }

        self.errors.deinit(self.gpa);
    }

    pub fn addError(self: *Self, line: u32, msg: []const u8) !void {
        try self.errors.append(self.gpa, .{ .line = line, .msg = msg });
    }

    pub fn toString(self: Self) ![]u8 {
        var strings = ArrayList(u8).empty;

        for (self.errors.items) |e| {
            const msg = try std.fmt.allocPrint(
                self.gpa,
                "[line {d}] Error {s}: {s}\n", .{ e.line, "Scanner", e.msg}
            );
            try strings.appendSlice(self.gpa, msg);
        }

        return try strings.toOwnedSlice(self.gpa);
    }

    pub fn hasError(self: Self) bool {
        return self.errors.items.len > 0;
    }

    pub fn reset(self: *Self) void {
        for (self.errors.items) |e| {
            self.gpa.free(e.msg);
        }
        self.errors.shrinkAndFree(self.gpa, 0);
    }
};