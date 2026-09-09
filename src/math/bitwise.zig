const std = @import("std");
const Allocator = std.mem.Allocator;
const lisph = @import("interpreter");
const Expression = lisph.Expression;
const Custom = Expression.CustomFunction;
const Errors = Expression.Errors;
const expect = std.testing.expect;

const Operator = enum {
    @"&",
    @"|",
    @"^",
    @"<<",
    @">>",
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
        .@"&" => op1 & op2,
        .@"|" => op1 | op2,
        .@"^" => op1 ^ op2,
        .@"<<" => blk: {
            if (op2 > std.math.maxInt(u6)) return Errors.IllegalOperation;
            break :blk op1 << @intCast(op2);
        },
        .@">>" => blk: {
            if (op2 > std.math.maxInt(u6)) return Errors.IllegalOperation;
            break :blk op1 >> @intCast(op2);
        },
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
                false,
            );
        }
    };
}

pub const And = Eval(.@"&").expression();
pub const Or = Eval(.@"|").expression();
pub const Xor = Eval(.@"^").expression();
pub const Sla = Eval(.@"<<").expression();
pub const Sra = Eval(.@">>").expression();

fn evalNot(_: *anyopaque, alloc: Allocator, io: std.Io, ctx: *lisph.Context) Errors!Expression {
    const rawOp1 = try ctx.getVariable("op1").?.local.eval(alloc, io, ctx);
    if (rawOp1.typ != .number) return Errors.InvalidCast;
    const op1 = rawOp1.as(Expression.Number).content;
    return (try Expression.Number.init(alloc, ~op1)).interface;
}

pub const Not = Expression.CustomFunction(
    "~",
    &[_][]const u8{"op1"},
    true,
    .global,
    evalNot,
    false,
);

test {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const alloc = arena.allocator();
    const io = std.testing.io;

    var dummy = try Expression.Context.dummy(alloc);

    try dummy.variables.put("op1", (try Expression.Number.init(alloc, 0b01)).interface);
    try dummy.variables.put("op2", (try Expression.Number.init(alloc, 0b10)).interface);

    var res = try And.eval(&dummy, alloc, io, &dummy);
    try expect(res.typ == .number);
    try expect(res.as(Expression.Number).content == 0);
    res = try Or.eval(&dummy, alloc, io, &dummy);
    try expect(res.typ == .number);
    try expect(res.as(Expression.Number).content == 0b11);
    res = try Xor.eval(&dummy, alloc, io, &dummy);
    try expect(res.typ == .number);
    try expect(res.as(Expression.Number).content == 0b11);
    res = try Not.eval(&dummy, alloc, io, &dummy);
    try expect(res.typ == .number);
    try expect(res.as(Expression.Number).content == ~@as(u64, 0b01));
    res = try Sla.eval(&dummy, alloc, io, &dummy);
    try expect(res.typ == .number);
    try expect(res.as(Expression.Number).content == 1 << 2);
    res = try Sra.eval(&dummy, alloc, io, &dummy);
    try expect(res.typ == .number);
    try expect(res.as(Expression.Number).content == 1 >> 2);

    try dummy.variables.put("op1", (try Expression.Number.init(alloc, 0b01)).interface);
    try dummy.variables.put(
        "op2",
        (try Expression.Number.init(alloc, std.math.maxInt(u6) + 1)).interface,
    );

    try std.testing.expectEqual(Errors.IllegalOperation, Sla.eval(&dummy, alloc, io, &dummy));
    try std.testing.expectEqual(Errors.IllegalOperation, Sra.eval(&dummy, alloc, io, &dummy));
}
