const std = @import("std");
const Lexer = @import("lexer/Lexer.zig");
pub const Expression = @import("eval/Expression.zig");
const composed = @import("composed.zig");
pub const Context = Expression.Context;
const Allocator = std.mem.Allocator;
pub const Trace = @import("eval/debug.zig").Trace;

pub const Script = struct {
    root: []Expression.Root,
    trace: ?Trace = null,

    pub fn run(self: *@This(), alloc: std.mem.Allocator, io: std.Io, ctx: *Context) !void {
        ctx.trace = &self.trace;
        for (self.root) |it| {
            try it.eval(alloc, io, ctx);
            self.trace = null;
        }
    }
};

pub fn parse(alloc: Allocator, content: []const u8) !Script {
    var lexer = Lexer{ .iterator = .{ .bytes = content, .i = 0 } };
    var root = try std.ArrayList(Expression.Root).initCapacity(alloc, 2);
    while (lexer.peek() != null) {
        _ = lexer.skipSeparator(true);
        if (lexer.peek() == null) break;
        const expr = try composed.parseFunction(&lexer, alloc);
        try root.append(alloc, .{ .expr = expr.interface });
    }
    return .{ .root = try root.toOwnedSlice(alloc) };
}

test {
    std.testing.refAllDecls(@This());
}
