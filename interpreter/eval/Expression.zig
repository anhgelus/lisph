const std = @import("std");
const Allocator = std.mem.Allocator;
const function = @import("function.zig");
pub const Function = function.Call;
pub const FunctionDef = function.Def;
pub const Reference = function.Ref;
pub const KindRef = function.KindRef;
pub const CustomFunction = function.Custom;
const literal = @import("literal.zig");
pub const String = literal.String;
pub const Boolean = literal.Boolean;
pub const Number = literal.Number;
pub const ComposedString = @import("ComposedString.zig");
pub const List = @import("List.zig");
pub const Variable = @import("Variable.zig");
pub const Context = @import("Context.zig");
const Expression = @This();

pub const Errors = error{
    InvalidCast,
    UnknownFunction,
    UnknownVariable,
    IllegalOperation,
    InvalidFunctionArguments,
    InvalidComposedStringContent,
    InvalidFunctionReference,
} || Allocator.Error;

pub fn isInternalError(err: Errors) bool {
    return switch (err) {
        Allocator.Error => true,
        else => false,
    };
}

pub const Type = enum {
    function,
    number,
    variable,
    boolean,
    string,
    list,
    reference,
    subprocess_finished,
    empty,
    lazy,

    pub inline fn name(t: Type) []const u8 {
        return switch (t) {
            .function => "function",
            .number => "number",
            .variable => "unknown",
            .boolean => "boolean",
            .string => "string",
            .list => "list",
            .reference => "reference",
            .subprocess_finished => "subprocess_finished",
            .empty => "empty",
            .lazy => "lazy",
        };
    }
};

pub const Scope = enum {
    local,
    global,
};

ptr: *anyopaque,
vtable: struct {
    eval: *const fn (*anyopaque, Allocator, std.Io, *Context) Errors!Expression,
    set_scope: ?*const fn (*anyopaque, ?*Context) void = null,
    clone: *const fn (*anyopaque, Allocator) Allocator.Error!*anyopaque,
},
typ: Type,
scope: Scope = .local,

pub fn eval(self: Expression, alloc: Allocator, io: std.Io, ctx: *Context) Errors!Expression {
    return try self.vtable.eval(self.ptr, alloc, io, ctx);
}

pub fn set_scope(self: Expression, ctx: ?*Context) void {
    if (self.vtable.set_scope) |scope| {
        scope(self.ptr, ctx);
    }
}

pub fn clone(self: Expression, alloc: Allocator) !Expression {
    return .{
        .ptr = try self.vtable.clone(self.ptr, alloc),
        .vtable = self.vtable,
        .typ = self.typ,
        .scope = self.scope,
    };
}

pub inline fn as(self: Expression, comptime T: type) *T {
    comptime {
        if (@FieldType(T, "interface") != Expression)
            @compileError(@typeName(T) ++ " is not an expression.");
    }
    const sub: *T = @ptrCast(@alignCast(self.ptr));
    return sub;
}

pub fn Literal(comptime V: type, comptime t: Type) type {
    return struct {
        content: V,
        interface: Expression = .{
            .ptr = undefined,
            .vtable = undefined,
            .typ = t,
        },

        const Self = @This();

        pub fn init(alloc: Allocator, content: V) !*Self {
            const self = try alloc.create(Self);
            self.* = .{ .content = content };
            self.interface.ptr = self;
            self.interface.vtable = .{
                .eval = Self.eval,
                .clone = Self.clone,
            };
            return self;
        }

        pub fn eval(ptr: *anyopaque, _: Allocator, _: std.Io, _: *Expression.Context) Expression.Errors!Expression {
            const self: *Self = @ptrCast(@alignCast(ptr));
            return self.interface;
        }

        pub fn clone(ptr: *anyopaque, alloc: Allocator) Allocator.Error!*anyopaque {
            const self: *Self = @ptrCast(@alignCast(ptr));
            return try init(alloc, self.content);
        }

        pub fn from(expr: Expression) Expression.Errors.InvalidCast!*Self {
            if (expr.typ != t) return Expression.Errors.InvalidCast;
            return @ptrCast(@alignCast(expr.ptr));
        }
    };
}

pub const Root = struct {
    expr: Expression,

    const Self = @This();

    pub fn eval(self: Root, parent: Allocator, io: std.Io, ctx: *Expression.Context) Expression.Errors!void {
        var arena = std.heap.ArenaAllocator.init(parent);
        //defer arena.deinit();
        const alloc = arena.allocator();
        var sub = try ctx.clone(alloc);
        const res = try self.expr.eval(
            if (self.expr.scope == .local) alloc else parent,
            io,
            if (self.expr.scope == .local) &sub else ctx,
        );
        if (res.typ != .subprocess_finished) return;

        const result = res.as(Context.SubprocessFinished).content;

        var buf: [4096]u8 = undefined;
        var writer = std.Io.File.stdout().writer(io, &buf);
        writer.interface.writeAll(result.stdout) catch @panic("write failed to stdout");
        writer.flush() catch @panic("cannot flush to stdout");

        writer = std.Io.File.stderr().writer(io, &buf);
        writer.interface.writeAll(result.stderr) catch @panic("write failed to stderr");
        writer.flush() catch @panic("cannot flush to stderr");

        if (result.term.exited != 0) {
            writer.interface.print("Exit code: {}\n", .{result.term.exited}) catch @panic("exit code write failed to stderr");
            writer.flush() catch @panic("cannot flush exit code to stderr");
        }
    }
};

pub const Empty = struct {
    interface: Expression = .{
        .ptr = undefined,
        .vtable = .{
            .eval = Self.eval,
            .clone = Self.clone,
        },
        .typ = .empty,
    },

    const Self = @This();

    pub fn init(alloc: Allocator) !*Self {
        const self = try alloc.create(Self);
        self.* = .{};
        self.interface.ptr = self;
        return self;
    }

    pub fn clone(ptr: *anyopaque, _: Allocator) !*anyopaque {
        return ptr;
    }

    pub fn eval(ptr: *anyopaque, _: Allocator, _: std.Io, _: *Expression.Context) Expression.Errors!Expression {
        const self: *Self = @ptrCast(@alignCast(ptr));
        return self.interface;
    }
};
