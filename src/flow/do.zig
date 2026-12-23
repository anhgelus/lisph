const std = @import("std");
const Allocator = std.mem.Allocator;
const lisph = @import("interpreter");
const Expression = lisph.Expression;
const Errors = Expression.Errors;
const types = @import("../core/types.zig");
const expect = std.testing.expect;

fn evalDo(_: *anyopaque, parent: Allocator, io: std.Io, ctx: *lisph.Context) Errors!Expression {
    const exec = (try ctx.getVariable("exec").?.local.eval(parent, io, ctx)).as(Expression.List);
    if (exec.len == 0) return Errors.IllegalOperation;
    var iter = exec.iterator();
    var arena = std.heap.ArenaAllocator.init(parent);
    defer arena.deinit();
    const alloc = arena.allocator();
    var sub = try ctx.clone(alloc);
    var last: Expression = undefined;
    while (iter.next()) |it| {
        if (iter.current.?.next == null) {
            last = try it.eval(parent, io, &sub);
        } else {
            _ = try it.eval(alloc, io, &sub);
        }
    }
    return last;
}

pub const Do = Expression.CustomFunction(
    "do",
    &[_][]const u8{"exec"},
    false,
    .global,
    evalDo,
);

test {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const alloc = arena.allocator();
    const io = std.testing.io;

    var dummy = try Expression.Context.dummy(alloc);

    const l = try Expression.List.init(alloc);
    try l.append((try Expression.Number.init(alloc, 0)).interface);

    try dummy.variables.put("exec", l.interface);

    var res = try evalDo(&dummy, alloc, io, &dummy);
    try expect(res.typ == .number);
    try expect(res.as(Expression.Number).content == 0);

    try l.append((try Expression.Number.init(alloc, 1)).interface);

    res = try evalDo(&dummy, alloc, io, &dummy);
    try expect(res.typ == .number);
    try expect(res.as(Expression.Number).content == 1);
}

fn evalExit(_: *anyopaque, parent: Allocator, io: std.Io, ctx: *lisph.Context) Errors!Expression {
    const n = (try ctx.getVariable("code").?.local.eval(parent, io, ctx)).as(Expression.Number);
    if (n.content > std.math.maxInt(u8)) return Errors.IllegalOperation;
    std.process.exit(@intCast(n.content));
}

pub const Exit = Expression.CustomFunction(
    "exit",
    &[_][]const u8{"code"},
    true,
    .global,
    evalExit,
);
