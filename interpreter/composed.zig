const std = @import("std");
const Allocator = std.mem.Allocator;
const Lexer = @import("lexer/Lexer.zig");
const expression = @import("expression.zig");
const Expression = @import("eval/Expression.zig");
const expect = std.testing.expect;

pub const Errors = error{
    InvalidFunction,
    InvalidList,
    InvalidString,
    InvalidVariable,
    InvalidEvaluate,
    InvalidReference,
};

pub fn parseFunction(l: *Lexer, alloc: Allocator) !*Expression.Function {
    var tok = l.next().?;
    const hard_finish = tok.kind == .function_beg;
    if (hard_finish) tok = l.next() orelse return Errors.InvalidFunction;
    if (!tok.is_identifier) return Errors.InvalidFunction;
    const id = tok.content;
    var args = try std.ArrayList(Expression).initCapacity(alloc, 2);
    const ctok = l.next();
    if (ctok) |t| {
        if (t.kind != .function_end) {
            if (t.kind != .separator) return Errors.InvalidFunction;
            var must_finish = false;
            _ = l.skipSeparator(hard_finish);
            while (l.peek()) |it| {
                if (hard_finish and it.kind == .function_end) break;
                if (!hard_finish and it.kind == .function_separator and it.content.len >= 2) break;
                if (must_finish) return Errors.InvalidFunction;
                try args.append(alloc, try expression.parse(l, alloc));
                must_finish = !l.skipSeparator(hard_finish);
            }
            if (l.peek() == null and hard_finish) return Errors.InvalidFunction;
            l.consume();
        }
    } else if (hard_finish) {
        return Errors.InvalidFunction;
    }
    const ref = try Expression.Reference.init(
        alloc,
        Expression.KindRef{ .basic = id },
    );
    return try Expression.Function.init(alloc, ref, try args.toOwnedSlice(alloc));
}

test "function" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const alloc = arena.allocator();
    const io = std.testing.io;

    var dummy = try Expression.Context.dummy(alloc);
    var def = Expression.FunctionDef.init(
        &[_][]const u8{"args"},
        false,
        (try Expression.Boolean.init(alloc, true)).interface,
    );
    try dummy.functions.put("root", &def);

    var l = Lexer{ .iterator = .{ .bytes = "root", .i = 0 } };
    var f = try parseFunction(&l, alloc);
    var res = try f.interface.eval(alloc, io, &dummy);
    try expect(res.typ == .boolean);
    try expect(res.as(Expression.Boolean).content);

    l = Lexer{ .iterator = .{ .bytes = "(root)", .i = 0 } };
    f = try parseFunction(&l, alloc);
    res = try f.interface.eval(alloc, io, &dummy);
    try expect(res.typ == .boolean);
    try expect(res.as(Expression.Boolean).content);

    l = Lexer{ .iterator = .{ .bytes = "root foo", .i = 0 } };
    f = try parseFunction(&l, alloc);
    try expect(f.args.len == 1);
    try expect(f.args[0].typ == .string);
    res = try f.interface.eval(alloc, io, &dummy);
    try expect(res.typ == .boolean);
    try expect(res.as(Expression.Boolean).content);

    l = Lexer{ .iterator = .{ .bytes = "(root foo)", .i = 0 } };
    f = try parseFunction(&l, alloc);
    try expect(f.args.len == 1);
    try expect(f.args[0].typ == .string);
    res = try f.interface.eval(alloc, io, &dummy);
    try expect(res.typ == .boolean);
    try expect(res.as(Expression.Boolean).content);

    l = Lexer{ .iterator = .{ .bytes = "root foo ", .i = 0 } };
    f = try parseFunction(&l, alloc);
    try expect(f.args.len == 1);
    try expect(f.args[0].typ == .string);
    res = try f.interface.eval(alloc, io, &dummy);
    try expect(res.typ == .boolean);
    try expect(res.as(Expression.Boolean).content);

    l = Lexer{ .iterator = .{ .bytes = "(root foo )", .i = 0 } };
    f = try parseFunction(&l, alloc);
    try expect(f.args.len == 1);
    try expect(f.args[0].typ == .string);
    res = try f.interface.eval(alloc, io, &dummy);
    try expect(res.typ == .boolean);
    try expect(res.as(Expression.Boolean).content);

    l = Lexer{ .iterator = .{ .bytes =
        \\root foo
        \\
        \\bar
    , .i = 0 } };
    f = try parseFunction(&l, alloc);
    try expect(f.args.len == 1);
    try expect(f.args[0].typ == .string);
    res = try f.interface.eval(alloc, io, &dummy);
    try expect(res.typ == .boolean);
    try expect(res.as(Expression.Boolean).content);
    f = try parseFunction(&l, alloc);
    try expect(f.args.len == 0);

    l = Lexer{ .iterator = .{ .bytes = "(root", .i = 0 } };
    try std.testing.expectError(Errors.InvalidFunction, parseFunction(&l, alloc));

    l = Lexer{ .iterator = .{ .bytes = "(root foo())", .i = 0 } };
    try std.testing.expectError(Errors.InvalidFunction, parseFunction(&l, alloc));

    l = Lexer{ .iterator = .{ .bytes = "(bar)", .i = 0 } };
    f = try parseFunction(&l, alloc);
    try std.testing.expectError(Expression.Errors.UnknownFunction, f.interface.eval(alloc, io, &dummy));
}

pub fn parseString(l: *Lexer, alloc: Allocator) !*Expression.ComposedString {
    l.consume();
    var content = try std.ArrayList(Expression).initCapacity(alloc, 2);
    var tok = l.peek();
    iter: while (tok) |it| : (tok = l.peek()) {
        try content.append(alloc, switch (it.kind) {
            .string_delimiter => {
                l.consume();
                break :iter;
            },
            .variable, .boolean, .number => try expression.parse(l, alloc),
            else => brk: {
                l.consume();
                break :brk (try Expression.String.init(alloc, it.content)).interface;
            },
        });
    }
    if (tok == null) return Errors.InvalidString;
    return try Expression.ComposedString.init(alloc, try content.toOwnedSlice(alloc));
}

test "string" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const alloc = arena.allocator();
    const io = std.testing.io;

    var dummy = try Expression.Context.dummy(alloc);

    var l = Lexer{ .iterator = .{ .bytes = "\"hey\"", .i = 0 } };
    var s = try parseString(&l, alloc);
    var res = try s.interface.eval(alloc, io, &dummy);
    try expect(std.mem.eql(u8, res.as(Expression.String).content, "hey"));

    l = Lexer{ .iterator = .{ .bytes = "\"123 hey\"", .i = 0 } };
    s = try parseString(&l, alloc);
    res = try s.interface.eval(alloc, io, &dummy);
    try expect(std.mem.eql(u8, res.as(Expression.String).content, "123 hey"));

    l = Lexer{ .iterator = .{ .bytes = "\"[] () hehe\"", .i = 0 } };
    s = try parseString(&l, alloc);
    res = try s.interface.eval(alloc, io, &dummy);
    try expect(std.mem.eql(u8, res.as(Expression.String).content, "[] () hehe"));

    l = Lexer{ .iterator = .{ .bytes = "\"invalid", .i = 0 } };
    try std.testing.expectError(
        Errors.InvalidString,
        parseString(&l, alloc),
    );

    //TODO: missing verifying escape
}

pub fn parseList(l: *Lexer, alloc: Allocator) !*Expression.List {
    l.consume();
    const list = try Expression.List.init(alloc);
    _ = l.skipSeparator(true);
    var tok = l.peek();
    while (tok) |it| : (tok = l.peek()) {
        if (it.kind == .list_end) break;
        try list.append(try expression.parse(l, alloc));
        if (!l.skipSeparator(true)) if (l.peek()) |p| if (p.kind != .list_end) return Errors.InvalidList;
    }
    if (tok == null) return Errors.InvalidList;
    l.consume();
    return list;
}

test "list" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const alloc = arena.allocator();
    const io = std.testing.io;

    var dummy = try Expression.Context.dummy(alloc);

    var l = Lexer{ .iterator = .{ .bytes = "[]", .i = 0 } };
    var s = try parseList(&l, alloc);
    var res = try s.interface.eval(alloc, io, &dummy);
    try expect(res.as(Expression.List).len == 0);

    l = Lexer{ .iterator = .{ .bytes = "[foo]", .i = 0 } };
    s = try parseList(&l, alloc);
    var r = (try s.interface.eval(alloc, io, &dummy)).as(Expression.List);
    try expect(r.len == 1);
    try expect(r.content.first == r.content.last);
    var sub = Expression.List.Item.from(r.content.first.?);
    try expect(sub.content.typ == .string);
    try expect(std.mem.eql(u8, sub.content.as(Expression.String).content, "foo"));

    l = Lexer{ .iterator = .{ .bytes = "[ foo ]", .i = 0 } };
    s = try parseList(&l, alloc);
    r = (try s.interface.eval(alloc, io, &dummy)).as(Expression.List);
    try expect(r.len == 1);
    try expect(r.content.first == r.content.last);
    sub = Expression.List.Item.from(r.content.first.?);
    try expect(sub.content.typ == .string);
    try expect(std.mem.eql(u8, sub.content.as(Expression.String).content, "foo"));

    l = Lexer{ .iterator = .{ .bytes = "[foo 123]", .i = 0 } };
    s = try parseList(&l, alloc);
    r = (try s.interface.eval(alloc, io, &dummy)).as(Expression.List);
    try expect(r.len == 2);
    try expect(r.content.first != r.content.last);
    sub = Expression.List.Item.from(r.content.first.?);
    try expect(sub.content.typ == .string);
    try expect(std.mem.eql(u8, sub.content.as(Expression.String).content, "foo"));
    try expect(r.content.first.?.next == r.content.last);
    sub = Expression.List.Item.from(r.content.last.?);
    try expect(sub.content.typ == .number);
    try expect(sub.content.as(Expression.Number).content == 123);
}

pub fn parseVariable(l: *Lexer, alloc: Allocator) !Expression {
    l.consume();
    var tok = l.peek() orelse return Errors.InvalidVariable;
    // is an evaluate
    if (tok.kind == .function_beg) {
        return (parseFunction(l, alloc) catch |err| switch (err) {
            Errors.InvalidFunction => return Errors.InvalidEvaluate,
            else => return err,
        }).interface;
    }
    const sep = tok.kind == .variable_beg;
    if (sep) {
        l.consume();
        tok = l.peek() orelse return Errors.InvalidVariable;
    }
    if (!tok.is_identifier) return Errors.InvalidVariable;
    l.consume();
    const name = tok.content;
    if (sep) {
        tok = l.next() orelse return Errors.InvalidVariable;
        if (tok.kind != .variable_end) return Errors.InvalidVariable;
    }
    return (try Expression.Variable.init(alloc, name)).interface;
}

test "variable" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const alloc = arena.allocator();
    const io = std.testing.io;

    var dummy = try Expression.Context.dummy(alloc);
    const exprTrue = try Expression.Boolean.init(alloc, true);
    try dummy.variables.put("root", exprTrue.interface);

    var l = Lexer{ .iterator = .{ .bytes = "$root", .i = 0 } };
    var f = try parseVariable(&l, alloc);
    var res = try f.eval(alloc, io, &dummy);
    try expect(res.typ == .boolean);
    try expect(res.as(Expression.Boolean).content);

    l = Lexer{ .iterator = .{ .bytes = "${root}", .i = 0 } };
    f = try parseVariable(&l, alloc);
    res = try f.eval(alloc, io, &dummy);
    try expect(res.typ == .boolean);
    try expect(res.as(Expression.Boolean).content);

    var def = Expression.FunctionDef.init(&[_][]const u8{"args"}, false, exprTrue.interface);
    try dummy.functions.put("foo", &def);
    l = Lexer{ .iterator = .{ .bytes = "$(foo bar)", .i = 0 } };
    f = try parseVariable(&l, alloc);
    try expect(f.typ == .function);
    const fun = f.as(Expression.Function);
    try expect(std.mem.eql(u8, fun.ref.content.basic, "foo"));
    try expect(fun.args.len == 1);
    try expect(fun.args[0].typ == .string);
    try expect(std.mem.eql(u8, fun.args[0].as(Expression.String).content, "bar"));
    res = try f.eval(alloc, io, &dummy);
    try expect(res.typ == .boolean);
    try expect(res.as(Expression.Boolean).content);

    l = Lexer{ .iterator = .{ .bytes = "${root}next", .i = 0 } };
    f = try parseVariable(&l, alloc);
    res = try f.eval(alloc, io, &dummy);
    try expect(res.typ == .boolean);
    try expect(res.as(Expression.Boolean).content);

    l = Lexer{ .iterator = .{ .bytes = "${root", .i = 0 } };
    try std.testing.expectError(Errors.InvalidVariable, parseVariable(&l, alloc));

    l = Lexer{ .iterator = .{ .bytes = "${foo}", .i = 0 } };
    f = try parseVariable(&l, alloc);
    try std.testing.expectError(Expression.Errors.UnknownVariable, f.eval(alloc, io, &dummy));
}

pub fn parseReference(l: *Lexer, alloc: Allocator) !Expression {
    l.consume();
    const tok = l.next() orelse return Errors.InvalidReference;
    if (tok.is_identifier) {
        return (try Expression.Reference.init(alloc, Expression.KindRef{ .basic = tok.content })).interface;
    }
    return Errors.InvalidReference;
}

test "reference" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const alloc = arena.allocator();
    const io = std.testing.io;

    var dummy = try Expression.Context.dummy(alloc);

    var l = Lexer{ .iterator = .{ .bytes = "&hey", .i = 0 } };
    var s = try parseReference(&l, alloc);
    var res = try s.eval(alloc, io, &dummy);
    try expect(std.mem.eql(u8, res.as(Expression.Reference).content.basic, "hey"));
}
