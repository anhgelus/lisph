const std = @import("std");
const Allocator = std.mem.Allocator;
const lisph = @import("interpreter");
const Expression = lisph.Expression;
const Errors = Expression.Errors;

fn evalCD(_: *anyopaque, alloc: Allocator, io: std.Io, ctx: *lisph.Context) Errors!Expression {
    const path = switch (ctx.getVariable("path").?) {
        .environ => |v| v,
        .local => |l| blk: {
            const res = try l.eval(alloc, io, ctx);
            if (res.typ != .string) return Errors.InvalidCast;
            break :blk res.as(Expression.String).content;
        },
    };
    std.process.setCurrentPath(io, path) catch |err| @panic(@errorName(err));
    return (try Expression.Empty.init(alloc)).interface;
}

pub const CD = Expression.CustomFunction(
    "cd",
    &[_][]const u8{"path"},
    true,
    .global,
    evalCD,
);
