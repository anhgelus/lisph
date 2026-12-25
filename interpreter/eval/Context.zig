const std = @import("std");
const Allocator = std.mem.Allocator;
const Expression = @import("Expression.zig");
const builtin = @import("builtin");
const debug = @import("debug.zig");

variables: *std.StringHashMap(Expression),
functions: *std.StringHashMap(*Expression.FunctionDef),
environ: *std.process.Environ.Map,
trace: *?debug.Trace,
stdin: ?std.Io.File = null,
keep_stdout: bool = false,
keep_stderr: bool = false,

const Context = @This();

pub fn dummy(alloc: Allocator) !Context {
    const m = try alloc.create(std.process.Environ.Map);
    m.* = .init(alloc);
    const trace = try alloc.create(?debug.Trace);
    trace.* = null;
    return init(alloc, trace, m);
}

pub fn init(alloc: Allocator, trace: *?debug.Trace, environ: *std.process.Environ.Map) !Context {
    const vars = try alloc.create(std.StringHashMap(Expression));
    vars.* = .init(alloc);
    const fns = try alloc.create(std.StringHashMap(*Expression.FunctionDef));
    fns.* = .init(alloc);
    return .{
        .functions = fns,
        .variables = vars,
        .environ = environ,
        .trace = trace,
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
    comptime arg_name: []const u8 = "args",
    interface: Expression = .{
        .ptr = undefined,
        .vtable = .{
            .eval = eval,
            .clone = Self.clone,
        },
        .typ = .function,
    },

    const Self = @This();

    pub fn init(alloc: Allocator, name: []const u8, comptime arg_name: []const u8) !*Self {
        const self = try alloc.create(Self);
        self.* = .{ .name = name, .arg_name = arg_name };
        self.interface.ptr = self;
        return self;
    }

    pub fn clone(ptr: *anyopaque, alloc: Allocator) Allocator.Error!*anyopaque {
        const self: *Self = @ptrCast(@alignCast(ptr));
        return try Self.init(alloc, self.name, self.arg_name);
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
            var content = try std.ArrayList(u8).initCapacity(alloc, 2);
            try Expression.ComposedString.from(alloc, io, ctx, res, &content);
            argv[i] = try content.toOwnedSlice(alloc);
        }
        const stdio: std.process.SpawnOptions.StdIo = comptime if (builtin.is_test) .ignore else .inherit;
        var child = std.process.spawn(io, .{
            .argv = argv,
            .environ_map = ctx.environ,
            .stdin = if (ctx.stdin) |f| .{ .file = f } else stdio,
            .stdout = if (ctx.keep_stdout) .pipe else stdio,
            .stderr = if (ctx.keep_stderr) .pipe else stdio,
        }) catch |err| switch (err) {
            error.FileNotFound => return Expression.Errors.UnknownFunction,
            else => @panic(@errorName(err)),
        };
        const term = child.wait(io) catch |err| @panic(@errorName(err));
        const status = try Expression.Number.init(parent, term.exited);
        try ctx.variables.put("?", status.interface);
        try ctx.variables.put("status", status.interface);
        return (try Context.SubprocessFinished.init(alloc, .{
            .term = term,
            .stdout = child.stdout,
            .stderr = child.stderr,
        })).interface;
    }
};

pub const SubprocessFinished = Expression.Literal(struct {
    term: std.process.Child.Term,
    stdout: ?std.Io.File = null,
    stderr: ?std.Io.File = null,
}, .subprocess_finished);
