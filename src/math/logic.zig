const std = @import("std");
const Allocator = std.mem.Allocator;
const lisph = @import("interpreter");
const Expression = lisph.Expression;
const Custom = Expression.CustomFunction;
const Errors = Expression.Errors;
const expect = std.testing.expect;

const Operator = enum {
    @"and",
    @"or",
    nor,
    nand,
    xor,
};

fn getOps(alloc: Allocator, io: std.Io, ctx: *lisph.Context) Errors!struct { *Expression.Boolean, *Expression.Boolean } {
    const rawOp1 = try ctx.getVariable("op1").?.local.eval(alloc, io, ctx);
    if (rawOp1.typ != .boolean) return Errors.InvalidCast;
    const op1 = rawOp1.as(Expression.Boolean);
    const rawOp2 = try ctx.getVariable("op2").?.local.eval(alloc, io, ctx);
    if (rawOp2.typ != .boolean) return Errors.InvalidCast;
    const op2 = rawOp2.as(Expression.Boolean);
    return .{ op1, op2 };
}

fn evalOp(op: Operator, alloc: Allocator, io: std.Io, ctx: *lisph.Context) Errors!Expression {
    const ops = try getOps(alloc, io, ctx);
    const op1 = ops.@"0".content;
    const op2 = ops.@"1".content;
    const res = switch (op) {
        .@"and" => op1 and op2,
        .@"or" => op1 or op2,
        .nor => !op1 and !op2,
        .nand => !op1 or !op2,
        .xor => (!op1 and op2) or (op1 and !op2),
    };
    return (try Expression.Boolean.init(alloc, res)).interface;
}

fn Eval(comptime op: Operator) type {
    return struct {
        fn eval(_: *anyopaque, alloc: Allocator, io: std.Io, ctx: *lisph.Context) Errors!Expression {
            return evalOp(op, alloc, io, ctx);
        }

        pub fn expression() type {
            return Expression.CustomFunction(
                @tagName(op),
                &[_][]const u8{ "op1", "op2" },
                true,
                .global,
                eval,
            );
        }
    };
}

pub const And = Eval(.@"and").expression();
pub const Or = Eval(.@"or").expression();
pub const Nor = Eval(.nor).expression();
pub const Nand = Eval(.nand).expression();
pub const Xor = Eval(.xor).expression();

fn evalNot(_: *anyopaque, alloc: Allocator, io: std.Io, ctx: *lisph.Context) Errors!Expression {
    const rawOp1 = try ctx.getVariable("op1").?.local.eval(alloc, io, ctx);
    if (rawOp1.typ != .boolean) return Errors.InvalidCast;
    const op1 = rawOp1.as(Expression.Boolean);
    return (try Expression.Boolean.init(alloc, !op1.content)).interface;
}

pub const Not = Expression.CustomFunction(
    "not",
    &[_][]const u8{"not"},
    true,
    .global,
    evalNot,
);

test {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const alloc = arena.allocator();
    const io = std.testing.io;

    var dummy = try lisph.Expression.Context.dummy(alloc);

    for (0..4) |i| {
        const op1 = i % 2 == 0;
        const op2 = i / 2 > 0;
        try dummy.variables.put("op1", (try Expression.Boolean.init(alloc, op1)).interface);
        try dummy.variables.put("op2", (try Expression.Boolean.init(alloc, op2)).interface);

        var res = try And.eval(&dummy, alloc, io, &dummy);
        try expect(res.typ == .boolean);
        std.debug.print("op1 {}, op2 {}, res {}\n", .{ op1, op2, res.as(Expression.Boolean).content });
        try expect(res.as(Expression.Boolean).content == (op1 and op2));

        res = try Or.eval(&dummy, alloc, io, &dummy);
        try expect(res.typ == .boolean);
        try expect(res.as(Expression.Boolean).content == (op1 or op2));

        res = try Nor.eval(&dummy, alloc, io, &dummy);
        try expect(res.typ == .boolean);
        try expect(res.as(Expression.Boolean).content == !(op1 or op2));

        res = try Nand.eval(&dummy, alloc, io, &dummy);
        try expect(res.typ == .boolean);
        try expect(res.as(Expression.Boolean).content == !(op1 and op2));

        res = try Xor.eval(&dummy, alloc, io, &dummy);
        try expect(res.typ == .boolean);
        try expect(res.as(Expression.Boolean).content == ((op1 and !op2) or (!op1 and op2)));

        res = try Not.eval(&dummy, alloc, io, &dummy);
        try expect(res.typ == .boolean);
        try expect(res.as(Expression.Boolean).content == !op1);
    }
}
