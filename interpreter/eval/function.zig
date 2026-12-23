const std = @import("std");
const Allocator = std.mem.Allocator;
const Expression = @import("Expression.zig");
const debug = @import("debug.zig");
const expect = std.testing.expect;

pub const Call = struct {
    ref: *Ref,
    args: []const Expression,
    interface: Expression = .{
        .ptr = undefined,
        .vtable = .{
            .eval = eval,
            .set_scope = set_scope,
            .clone = clone,
        },
        .typ = .function,
    },
    ctx: ?*Expression.Context = null,

    const Self = @This();

    pub fn init(alloc: Allocator, ref: *Ref, args: []const Expression) !*Self {
        const self = try alloc.create(Self);
        self.* = .{ .ref = ref, .args = args };
        self.interface.ptr = self;
        return self;
    }

    pub fn set_scope(ptr: *anyopaque, ctx: ?*Expression.Context) void {
        const self: *Self = @ptrCast(@alignCast(ptr));
        // never override scope, otherwise recursion is impossible
        if (self.ctx != null and ctx != null) return;
        self.ctx = ctx;
    }

    pub fn clone(ptr: *anyopaque, alloc: Allocator) Allocator.Error!*anyopaque {
        const self: *Self = @ptrCast(@alignCast(ptr));
        return try init(alloc, self.ref, self.args);
    }

    pub fn eval(ptr: *anyopaque, parent_alloc: Allocator, io: std.Io, parent_ctx: *Expression.Context) Expression.Errors!Expression {
        const self: *Self = @ptrCast(@alignCast(ptr));
        // local stack
        var arena = std.heap.ArenaAllocator.init(parent_alloc);
        defer arena.deinit();
        const alloc = arena.allocator();

        const trace_before = parent_ctx.trace.*;
        parent_ctx.trace.* = .init(
            .{ .line = 0, .char = 0 },
            &trace_before,
            switch (self.ref.content) {
                .basic => |v| v,
                .lambda => "lambda",
            },
        );
        parent_ctx.trace.*.?.args = self.args;

        var ctx = self.ctx orelse parent_ctx;
        var ctx_closure = try ctx.clone(alloc);
        // get from parent context to allow recursion
        const body = try parent_ctx.getFunction(alloc, self.ref.content);
        if (body.deconstruct_args) {
            if (body.args.len != self.args.len) return Expression.Errors.InvalidFunctionArguments;
            for (self.args, body.args) |arg, k| {
                const a = try arg.clone(alloc);
                const c = try alloc.create(Expression.Context);
                c.* = try ctx_closure.clone(alloc);
                a.set_scope(c);
                try ctx.variables.put(k, a);
            }
        } else {
            std.debug.assert(body.args.len == 1);
            const l = try Expression.List.init(alloc);
            for (self.args) |arg| try l.append(arg);
            try ctx.variables.put(body.args[0], l.interface);
        }
        const res = try body.eval(parent_alloc, io, ctx);
        parent_ctx.trace.* = trace_before;
        return res;
    }

    pub fn from(expr: Expression) Expression.Errors.InvalidCast!*Self {
        if (expr.typ != .function) return Expression.Errors.InvalidCast;
        return @ptrCast(@alignCast(expr.ptr));
    }
};

test "call" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const alloc = arena.allocator();
    const io = std.testing.io;

    var dummy = try Expression.Context.dummy(alloc);

    var f = Def.init(
        &[_][]const u8{"args"},
        false,
        (try Ref.init(alloc, KindRef{ .basic = "uwu" })).interface,
    );
    try dummy.functions.put("foo", &f);
    const ref = try Ref.init(alloc, KindRef{ .basic = "foo" });

    var c = try Call.init(alloc, ref, &[_]Expression{});
    var res = try c.interface.eval(alloc, io, &dummy);
    try expect(res.typ == .reference);
    try expect(std.mem.eql(u8, res.as(Expression.String).content, "uwu"));

    f = Def.init(
        &[_][]const u8{"val"},
        true,
        (try Expression.Variable.init(alloc, "val")).interface,
    );

    c = try Call.init(
        alloc,
        ref,
        &[_]Expression{(try Expression.Number.init(alloc, 0)).interface},
    );
    res = try c.interface.eval(alloc, io, &dummy);
    try expect(res.typ == .number);
    try expect(res.as(Expression.Number).content == 0);
}

pub const Def = struct {
    args: []const []const u8,
    deconstruct_args: bool,
    body: Expression,

    const Self = @This();

    pub fn init(args: []const []const u8, deconstruct_args: bool, body: Expression) Self {
        return .{
            .args = args,
            .deconstruct_args = deconstruct_args,
            .body = body,
        };
    }

    pub fn eval(self: Self, alloc: Allocator, io: std.Io, ctx: *Expression.Context) Expression.Errors!Expression {
        return try self.body.eval(alloc, io, ctx);
    }
};

test "def_ref" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const alloc = arena.allocator();
    const io = std.testing.io;

    var dummy = try Expression.Context.dummy(alloc);

    var s = Def.init(
        &[_][]const u8{},
        false,
        (try Ref.init(alloc, KindRef{ .basic = "uwu" })).interface,
    );
    var res = try s.eval(alloc, io, &dummy);
    try expect(res.typ == .reference);
    try expect(std.mem.eql(u8, res.as(Ref).content.basic, "uwu"));
}

pub const KindRef = union(enum) {
    basic: []const u8,
    lambda: *Def,
};

pub const Ref = Expression.Literal(KindRef, .reference);

pub fn Custom(
    comptime name: []const u8,
    comptime args: []const []const u8,
    comptime deconstruct: bool,
    comptime scope: Expression.Scope,
    comptime custom_eval: *const fn (*anyopaque, Allocator, std.Io, *Expression.Context) Expression.Errors!Expression,
) type {
    return struct {
        interface: Expression = .{
            .ptr = undefined,
            .vtable = .{
                .eval = eval,
                .clone = clone,
            },
            .typ = .function,
            .scope = scope,
        },

        pub fn register(alloc: Allocator, ctx: *Expression.Context) !void {
            const self = try alloc.create(@This());
            self.* = .{};
            self.interface.ptr = self;
            const defn = try alloc.create(Expression.FunctionDef);
            defn.* = Expression.FunctionDef.init(args, deconstruct, self.interface);
            try ctx.functions.put(name, defn);
        }

        fn clone(ptr: *anyopaque, _: Allocator) Allocator.Error!*anyopaque {
            return ptr;
        }

        pub fn eval(
            ptr: *anyopaque,
            alloc: Allocator,
            io: std.Io,
            ctx: *Expression.Context,
        ) Expression.Errors!Expression {
            return custom_eval(ptr, alloc, io, ctx);
        }
    };
}
