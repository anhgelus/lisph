const std = @import("std");
const Allocator = std.mem.Allocator;
const lisph = @import("interpreter");
const Expression = lisph.Expression;
const Errors = Expression.Errors;

fn evalExists(_: *anyopaque, alloc: Allocator, io: std.Io, ctx: *lisph.Context) Errors!Expression {
    const path = switch (ctx.getVariable("path").?) {
        .environ => |v| v,
        .local => |l| blk: {
            const res = try l.eval(alloc, io, ctx);
            if (res.typ != .string) return Errors.InvalidCast;
            break :blk res.as(Expression.String).content;
        },
    };
    if (std.mem.startsWith(u8, path, "/")) {
        var f = std.Io.Dir.openFileAbsolute(io, path, .{ .allow_directory = true }) catch |err| switch (err) {
            error.FileNotFound, error.IsDir => return (try Expression.Boolean.init(alloc, false)).interface,
            else => @panic(@errorName(err)),
        };
        defer f.close(io);
        return (try Expression.Boolean.init(alloc, true)).interface;
    }
    var dir = std.Io.Dir.cwd();
    var f = dir.openFile(io, path, .{ .allow_directory = true }) catch |err| switch (err) {
        error.FileNotFound, error.IsDir => return (try Expression.Boolean.init(alloc, false)).interface,
        else => @panic(@errorName(err)),
    };
    defer f.close(io);
    return (try Expression.Boolean.init(alloc, true)).interface;
}

pub const Exists = Expression.CustomFunction(
    "exists?",
    &[_][]const u8{"path"},
    true,
    .global,
    evalExists,
);
