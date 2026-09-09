const std = @import("std");
const Allocator = std.mem.Allocator;
const lisph = @import("interpreter");
const Expression = lisph.Expression;
const Errors = Expression.Errors;
const expect = std.testing.expect;

fn evalType(_: *anyopaque, alloc: Allocator, _: std.Io, ctx: *lisph.Context) Errors!Expression {
    const t = ctx.getVariable("value").?.local.typ.name();
    return (try Expression.String.init(alloc, t)).interface;
}

pub const Type = Expression.CustomFunction(
    "type",
    &[_][]const u8{"value"},
    true,
    .local,
    evalType,
    false,
);

fn evalString(_: *anyopaque, alloc: Allocator, io: std.Io, ctx: *lisph.Context) Errors!Expression {
    const raw = ctx.getVariable("value").?.local;
    const val = try raw.eval(alloc, io, ctx);
    var content = std.ArrayList(u8).empty;
    try Expression.ComposedString.from(alloc, io, ctx, val, &content);
    return (try Expression.String.init(alloc, try content.toOwnedSlice(alloc))).interface;
}

pub const String = Expression.CustomFunction(
    "string",
    &[_][]const u8{"value"},
    true,
    .local,
    evalString,
    false,
);

fn evalNumber(_: *anyopaque, alloc: Allocator, io: std.Io, ctx: *lisph.Context) Errors!Expression {
    const raw = ctx.getVariable("value").?.local;
    const val = try raw.eval(alloc, io, ctx);
    if (val.typ != .string) return Errors.InvalidCast;
    const res = std.fmt.parseUnsigned(
        u8,
        val.as(Expression.String).content,
        0,
    ) catch return Errors.InvalidFunctionArguments;
    return (try Expression.Number.init(alloc, res)).interface;
}

pub const Number = Expression.CustomFunction(
    "number",
    &[_][]const u8{"value"},
    true,
    .local,
    evalNumber,
    false,
);

fn evalBoolean(_: *anyopaque, alloc: Allocator, io: std.Io, ctx: *lisph.Context) Errors!Expression {
    const raw = ctx.getVariable("value").?.local;
    const val = try raw.eval(alloc, io, ctx);
    return switch (val.typ) {
        .boolean => val,
        .number => (try Expression.Boolean.init(
            alloc,
            val.as(Expression.Number).content == 0,
        )).interface,
        .string => blk: {
            const s = val.as(Expression.String).content;
            break :blk (try Expression.Boolean.init(
                alloc,
                if (std.mem.eql(u8, s, "true"))
                    true
                else if (std.mem.eql(u8, s, "false"))
                    false
                else
                    return Errors.InvalidFunctionArguments,
            )).interface;
        },
        else => return Errors.InvalidCast,
    };
}

pub const Boolean = Expression.CustomFunction(
    "boolean",
    &[_][]const u8{"value"},
    true,
    .local,
    evalBoolean,
    false,
);

pub fn equals(rawOp1: Expression, rawOp2: Expression) Errors!bool {
    if (rawOp1.typ != rawOp2.typ) return Errors.InvalidCast;
    return switch (rawOp1.typ) {
        .boolean => rawOp1.as(Expression.Boolean).content == rawOp2.as(Expression.Boolean).content,
        .number => rawOp1.as(Expression.Number).content == rawOp2.as(Expression.Number).content,
        .string => std.mem.eql(u8, rawOp1.as(Expression.String).content, rawOp2.as(Expression.String).content),
        .empty => true,
        .list => blk: {
            const op1 = rawOp1.as(Expression.List);
            const op2 = rawOp2.as(Expression.List);
            if (op1.len != op2.len) break :blk false;
            var iter1 = op1.iterator();
            var iter2 = op2.iterator();
            for (0..op1.len) |_| {
                if (!try equals(iter1.next().?, iter2.next().?))
                    break :blk false;
            }
            break :blk true;
        },
        else => return Errors.IllegalOperation,
    };
}

fn evalEquality(_: *anyopaque, alloc: Allocator, io: std.Io, ctx: *lisph.Context) Errors!Expression {
    const rawOp1 = try ctx.getVariable("op1").?.local.eval(alloc, io, ctx);
    const rawOp2 = try ctx.getVariable("op2").?.local.eval(alloc, io, ctx);
    return (try Expression.Boolean.init(alloc, try equals(rawOp1, rawOp2))).interface;
}

pub const Equals = Expression.CustomFunction(
    "=",
    &[_][]const u8{ "op1", "op2" },
    true,
    .global,
    evalEquality,
    false,
);

test "equals" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const alloc = arena.allocator();
    const io = std.testing.io;

    var dummy = try lisph.Expression.Context.dummy(alloc);

    try dummy.variables.put("op1", (try Expression.Number.init(alloc, 1)).interface);
    try dummy.variables.put("op2", (try Expression.Number.init(alloc, 2)).interface);

    var res = try Equals.eval(&dummy, alloc, io, &dummy);
    try expect(res.typ == .boolean);
    try expect(!res.as(Expression.Boolean).content);

    try dummy.variables.put("op2", (try Expression.Number.init(alloc, 1)).interface);

    res = try Equals.eval(&dummy, alloc, io, &dummy);
    try expect(res.typ == .boolean);
    try expect(res.as(Expression.Boolean).content);
}
