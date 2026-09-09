const std = @import("std");
const Allocator = std.mem.Allocator;
const Expression = @import("Expression.zig");
const builtin = @import("builtin");

variables: *std.StringHashMap(Expression),
functions: *std.StringHashMap(*Expression.FunctionDef),
environ: *std.process.Environ.Map,

const Context = @This();

pub fn dummy(alloc: Allocator) !Context {
    const m = try alloc.create(std.process.Environ.Map);
    m.* = .init(alloc);
    return init(alloc, m);
}

pub fn init(alloc: Allocator, environ: *std.process.Environ.Map) !Context {
    const vars = try alloc.create(std.StringHashMap(Expression));
    vars.* = .init(alloc);
    const fns = try alloc.create(std.StringHashMap(*Expression.FunctionDef));
    fns.* = .init(alloc);
    return .{
        .functions = fns,
        .variables = vars,
        .environ = environ,
    };
}

pub fn getFunction(self: *Context, alloc: Allocator, ref: Expression.KindRef) !*Expression.FunctionDef {
    switch (ref) {
        .lambda => |l| return l,
        .basic => |name| {
            if (self.functions.get(name)) |it| return it;
            const defn = try alloc.create(Expression.FunctionDef);
            defn.* = .{
                .args = &[_][]const u8{"args"},
                .deconstruct_args = false,
                .body = (try Subprocess.init(alloc, name, "args")).interface,
                .lazy = false,
            };
            return defn;
        },
    }
}

pub fn clone(self: *Context, alloc: Allocator) !Context {
    const vars = try alloc.create(std.StringHashMap(Expression));
    vars.* = try self.variables.cloneWithAllocator(alloc);
    var ctx = self.*;
    ctx.variables = vars;
    return ctx;
}

pub const Variable = union(enum) {
    local: Expression,
    environ: []const u8,
};

pub fn getVariable(self: @This(), key: []const u8) ?Variable {
    if (self.variables.get(key)) |it| return Variable{ .local = it };
    if (self.environ.get(key)) |it| return Variable{ .environ = it };
    return null;
}

const Subprocess = struct {
    name: []const u8,
    arg_name: []const u8,
    interface: Expression = .{
        .ptr = undefined,
        .vtable = .{ .eval = eval },
        .typ = .function,
    },

    const Self = @This();

    pub fn init(alloc: Allocator, name: []const u8, comptime arg_name: []const u8) !*Self {
        const self = try alloc.create(Self);
        self.* = .{ .name = name, .arg_name = arg_name };
        self.interface.ptr = self;
        return self;
    }

    pub fn eval(ptr: *anyopaque, parent: Allocator, io: std.Io, ctx: *Expression.Context) Expression.Errors!Expression {
        const self: *Self = @ptrCast(@alignCast(ptr));
        const raw_args = ctx.variables.get(self.arg_name).?.as(Expression.List);
        std.debug.assert(raw_args.iter_order == .first_to_last);
        var arena = std.heap.ArenaAllocator.init(parent);
        defer arena.deinit();
        var alloc = arena.allocator();
        const argv = try alloc.alloc([]const u8, raw_args.len + 1);
        argv[0] = self.name;
        var i: usize = 1;
        var iter = raw_args.iterator();
        while (iter.next()) |item| : (i += 1) {
            const res = try item.eval(alloc, io, ctx);
            const foo = res.as(Expression.Function);
            std.debug.print("{s} ", .{foo.ref.content.basic});
            for (foo.args) |e| std.debug.print("{} ", .{e.typ});
            std.debug.print("\n", .{});
            std.debug.print("{}\n", .{res.typ});
            var content = try std.ArrayList(u8).initCapacity(alloc, 2);
            try Expression.ComposedString.from(alloc, io, ctx, res, &content);
            std.debug.print("{s}\n", .{content.items});
            argv[i] = try content.toOwnedSlice(alloc);
            i += 1;
        }
        const stdio: std.process.SpawnOptions.StdIo = comptime if (builtin.is_test) .ignore else .inherit;
        var child = std.process.spawn(io, .{
            .argv = argv,
            .environ_map = ctx.environ,
            .stdin = stdio,
            .stdout = stdio,
            .stderr = stdio,
        }) catch |err| switch (err) {
            error.FileNotFound => return Expression.Errors.UnknownFunction,
            else => @panic(@errorName(err)),
        };
        const term = child.wait(io) catch |err| @panic(@errorName(err));
        const status = try Expression.Number.init(parent, term.exited);
        try ctx.variables.put("?", status.interface);
        try ctx.variables.put("status", status.interface);
        return (try Expression.Empty.init(parent)).interface;
    }
};

pub const SubprocessFinished = Expression.Literal(std.process.RunResult, .subprocess_finished);
