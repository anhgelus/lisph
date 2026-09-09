const std = @import("std");
const Allocator = std.mem.Allocator;
const lisph = @import("interpreter");
const Expression = lisph.Expression;
const Errors = Expression.Errors;
const types = @import("../core/types.zig");
const expect = std.testing.expect;

fn evalCases(_: *anyopaque, alloc: Allocator, io: std.Io, ctx: *lisph.Context) Errors!Expression {
    const value = try ctx.getVariable("value").?.local.eval(alloc, io, ctx);
    const rawCases = try ctx.getVariable("cases").?.local.eval(alloc, io, ctx);
    if (rawCases.typ != .list) return Errors.InvalidCast;
    const cases = rawCases.as(Expression.List);
    if (cases.len % 2 != 0) return Errors.InvalidFunctionArguments;
    var iter = cases.iterator();
    var res: ?Expression = null;
    while (iter.next()) |it| {
        if (try types.equals(value, try it.eval(alloc, io, ctx))) {
            const resp = try iter.next().?.eval(alloc, io, ctx);
            res = if (resp.typ == .reference) blk: {
                const ref = resp.as(Expression.Reference).content;
                const def = try ctx.getFunction(alloc, ref);
                if (def.args.len != 1) return Errors.IllegalOperation;
                var sub = try ctx.clone(alloc);
                try sub.variables.put(def.args[0], value);
                break :blk try def.eval(alloc, io, &sub);
            } else resp;
            break;
        }
        _ = iter.next();
    }
    if (res) |it| return it;
    return (try Expression.Empty.init(alloc)).interface;
}

pub const Cases = Expression.CustomFunction(
    "cases",
    &[_][]const u8{ "value", "cases" },
    true,
    .global,
    evalCases,
    true,
);

test {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const alloc = arena.allocator();
    const io = std.testing.io;

    var dummy = try Expression.Context.dummy(alloc);

    const l = try Expression.List.init(alloc);
    try l.append((try Expression.Boolean.init(alloc, true)).interface);
    try l.append((try Expression.Number.init(alloc, 1)).interface);
    try l.append((try Expression.Boolean.init(alloc, false)).interface);
    try l.append((try Expression.Number.init(alloc, 2)).interface);

    try dummy.variables.put("value", (try Expression.Boolean.init(alloc, true)).interface);
    try dummy.variables.put("cases", l.interface);

    var res = try evalCases(&dummy, alloc, io, &dummy);
    try expect(res.typ == .number);
    try expect(res.as(Expression.Number).content == 1);

    try dummy.variables.put("value", (try Expression.Boolean.init(alloc, false)).interface);

    res = try evalCases(&dummy, alloc, io, &dummy);
    try expect(res.typ == .number);
    try expect(res.as(Expression.Number).content == 2);
}
