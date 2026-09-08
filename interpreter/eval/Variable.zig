const std = @import("std");
const Allocator = std.mem.Allocator;
const Expression = @import("Expression.zig");
const expect = std.testing.expect;

name: []const u8,
interface: Expression = .{
    .ptr = undefined,
    .vtable = .{
        .eval = eval,
    },
    .typ = .variable,
},

const Self = @This();

pub fn init(alloc: Allocator, name: []const u8) !*Self {
    const self = try alloc.create(Self);
    self.* = .{ .name = name };
    self.interface.ptr = self;
    return self;
}

pub fn eval(ptr: *anyopaque, alloc: Allocator, io: std.Io, ctx: *Expression.Context) Expression.Errors!Expression {
    const self: *Self = @ptrCast(@alignCast(ptr));
    std.debug.print("{s}\n", .{self.name});
    const res = ctx.getVariable(self.name) orelse return Expression.Errors.UnknownVariable;
    return switch (res) {
        .local => |expr| try expr.eval(alloc, io, ctx),
        .environ => |env| (try Expression.String.init(alloc, env)).interface,
    };
}

pub fn set(self: *Self, alloc: Allocator, io: std.Io, ctx: *Expression.Context, value: Expression) !void {
    var res: ?Expression = null;
    if (!ctx.variables.contains(self.name)) {
        res = try value.eval(alloc, io, ctx);
        self.interface.typ = res.?.typ;
    }
    if (self.interface.typ != value.typ) return Expression.Errors.InvalidCast;
    if (res == null) res = try value.eval(alloc, io, ctx);
    try ctx.variables.put(self.name, res.?);
}

test "var eval" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const alloc = arena.allocator();
    const io = std.testing.io;

    var dummy = try Expression.Context.dummy(alloc);
    try dummy.variables.put("foo", (try Expression.String.init(alloc, "bar")).interface);

    var v = try Self.init(alloc, "foo");
    var res = try v.interface.eval(alloc, io, &dummy);
    try expect(res.typ == .string);
    try expect(std.mem.eql(u8, res.as(Expression.String).content, "bar"));

    v = try Self.init(alloc, "bar");
    try std.testing.expectError(
        Expression.Errors.UnknownVariable,
        v.interface.eval(alloc, io, &dummy),
    );
}

test "var set" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const alloc = arena.allocator();
    const io = std.testing.io;

    var dummy = try Expression.Context.dummy(alloc);

    var v = try Self.init(alloc, "foo");
    try v.set(alloc, io, &dummy, (try Expression.String.init(alloc, "bar")).interface);
    var res = try v.interface.eval(alloc, io, &dummy);
    try expect(res.typ == .string);
    try expect(std.mem.eql(u8, res.as(Expression.String).content, "bar"));

    v = try Self.init(alloc, "foo");
    try std.testing.expectError(
        Expression.Errors.InvalidCast,
        v.set(alloc, io, &dummy, (try Expression.Number.init(alloc, 0)).interface),
    );
}
