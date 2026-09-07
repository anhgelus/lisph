const std = @import("std");
const Allocator = std.mem.Allocator;
const lisph = @import("interpreter");
const Expression = lisph.Expression;
const Errors = Expression.Errors;
const expect = std.testing.expect;

const Operator = enum {
    @"+",
    @"-",
    @"*",
    @"/",
};

fn getOps(alloc: Allocator, io: std.Io, ctx: *lisph.Context) Errors!struct { *Expression.Number, *Expression.Number } {
    const rawOp1 = try ctx.getVariable("op1").?.local.eval(alloc, io, ctx);
    if (rawOp1.typ != .number) return Errors.InvalidCast;
    const op1 = rawOp1.as(Expression.Number);
    const rawOp2 = try ctx.getVariable("op2").?.local.eval(alloc, io, ctx);
    if (rawOp2.typ != .number) return Errors.InvalidCast;
    const op2 = rawOp2.as(Expression.Number);
    return .{ op1, op2 };
}

fn evalOp(op: Operator, alloc: Allocator, io: std.Io, ctx: *lisph.Context) Errors!Expression {
    const ops = try getOps(alloc, io, ctx);
    const op1 = ops.@"0".content;
    const op2 = ops.@"1".content;
    const res = switch (op) {
        .@"+" => op1 + op2,
        .@"-" => if (op1 < op2) return Errors.IllegalOperation else op1 - op2,
        .@"*" => op1 * op2,
        .@"/" => if (op2 == 0) return Errors.IllegalOperation else op1 / op2,
    };
    return (try Expression.Number.init(alloc, res)).interface;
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

pub const Plus = Eval(.@"+").expression();
pub const Minus = Eval(.@"-").expression();
pub const Times = Eval(.@"*").expression();
pub const Divides = Eval(.@"/").expression();

test "plus" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const alloc = arena.allocator();
    const io = std.testing.io;

    var dummy = try Expression.Context.dummy(alloc);

    try dummy.variables.put("op1", (try Expression.Number.init(alloc, 1)).interface);
    try dummy.variables.put("op2", (try Expression.Number.init(alloc, 2)).interface);

    const res = try Plus.eval(&dummy, alloc, io, &dummy);
    try expect(res.typ == .number);
    try expect(res.as(Expression.Number).content == 3);
}

test "minus" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const alloc = arena.allocator();
    const io = std.testing.io;

    var dummy = try Expression.Context.dummy(alloc);

    try dummy.variables.put("op1", (try Expression.Number.init(alloc, 2)).interface);
    try dummy.variables.put("op2", (try Expression.Number.init(alloc, 1)).interface);

    const res = try Minus.eval(&dummy, alloc, io, &dummy);
    try expect(res.typ == .number);
    try expect(res.as(Expression.Number).content == 1);

    try dummy.variables.put("op1", (try Expression.Number.init(alloc, 1)).interface);
    try dummy.variables.put("op2", (try Expression.Number.init(alloc, 2)).interface);

    try std.testing.expectError(Errors.IllegalOperation, Minus.eval(&dummy, alloc, io, &dummy));
}

test "times" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const alloc = arena.allocator();
    const io = std.testing.io;

    var dummy = try Expression.Context.dummy(alloc);

    try dummy.variables.put("op1", (try Expression.Number.init(alloc, 2)).interface);
    try dummy.variables.put("op2", (try Expression.Number.init(alloc, 3)).interface);

    const res = try Times.eval(&dummy, alloc, io, &dummy);
    try expect(res.typ == .number);
    try expect(res.as(Expression.Number).content == 6);
}

test "divides" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const alloc = arena.allocator();
    const io = std.testing.io;

    var dummy = try Expression.Context.dummy(alloc);

    try dummy.variables.put("op1", (try Expression.Number.init(alloc, 3)).interface);
    try dummy.variables.put("op2", (try Expression.Number.init(alloc, 2)).interface);

    var res = try Divides.eval(&dummy, alloc, io, &dummy);
    try expect(res.typ == .number);
    try expect(res.as(Expression.Number).content == 1);

    try dummy.variables.put("op1", (try Expression.Number.init(alloc, 2)).interface);
    try dummy.variables.put("op2", (try Expression.Number.init(alloc, 3)).interface);

    res = try Divides.eval(&dummy, alloc, io, &dummy);
    try expect(res.typ == .number);
    try expect(res.as(Expression.Number).content == 0);

    try dummy.variables.put("op1", (try Expression.Number.init(alloc, 2)).interface);
    try dummy.variables.put("op2", (try Expression.Number.init(alloc, 0)).interface);

    try std.testing.expectError(Errors.IllegalOperation, Divides.eval(&dummy, alloc, io, &dummy));
}
