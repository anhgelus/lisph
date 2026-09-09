const std = @import("std");
const Allocator = std.mem.Allocator;
const lisph = @import("interpreter");
const Expression = lisph.Expression;
const Errors = Expression.Errors;
const expect = std.testing.expect;

fn evalIf(_: *anyopaque, alloc: Allocator, io: std.Io, ctx: *lisph.Context) Errors!Expression {
    const cond = try ctx.getVariable("cond").?.local.eval(alloc, io, ctx);
    if (cond.typ != .boolean) return Errors.InvalidCast;
    const got = try if (cond.as(Expression.Boolean).content)
        ctx.getVariable("then").?.local.eval(alloc, io, ctx)
    else
        ctx.getVariable("else").?.local.eval(alloc, io, ctx);
    return got;
}

pub const If = Expression.CustomFunction(
    "if",
    &[_][]const u8{ "cond", "then", "else" },
    true,
    .global,
    evalIf,
    true,
);

fn evalCheck(_: *anyopaque, alloc: Allocator, io: std.Io, ctx: *lisph.Context) Errors!Expression {
    const cond = try ctx.getVariable("cond").?.local.eval(alloc, io, ctx);
    if (cond.typ != .boolean) return Errors.InvalidCast;
    if (!cond.as(Expression.Boolean).content) return (try Expression.Empty.init(alloc)).interface;
    return try ctx.getVariable("then").?.local.eval(alloc, io, ctx);
}

pub const Check = Expression.CustomFunction(
    "check",
    &[_][]const u8{ "cond", "then" },
    true,
    .global,
    evalIf,
    true,
);

test {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const alloc = arena.allocator();
    const io = std.testing.io;

    var dummy = try Expression.Context.dummy(alloc);

    try dummy.variables.put("cond", (try Expression.Boolean.init(alloc, true)).interface);
    try dummy.variables.put("then", (try Expression.Number.init(alloc, 1)).interface);
    try dummy.variables.put("else", (try Expression.Number.init(alloc, 0)).interface);

    var res = try evalIf(&dummy, alloc, io, &dummy);
    try expect(res.typ == .number);
    try expect(res.as(Expression.Number).content == 1);
    res = try evalCheck(&dummy, alloc, io, &dummy);
    try expect(res.typ == .number);
    try expect(res.as(Expression.Number).content == 1);

    try dummy.variables.put("cond", (try Expression.Boolean.init(alloc, false)).interface);

    res = try evalIf(&dummy, alloc, io, &dummy);
    try expect(res.typ == .number);
    try expect(res.as(Expression.Number).content == 0);
    res = try evalCheck(&dummy, alloc, io, &dummy);
    try expect(res.typ == .empty);
}
