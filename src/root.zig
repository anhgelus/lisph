const std = @import("std");
const Allocator = std.mem.Allocator;
const lisph = @import("interpreter");
const definitions = @import("core/definitions.zig");
const types = @import("core/types.zig");
const arithmetic = @import("math/arithmetic.zig");
const logic = @import("math/logic.zig");
const comparison = @import("math/comparison.zig");
const bitwise = @import("math/bitwise.zig");
const flow_conds = @import("flow/conds.zig");
const flow_cases = @import("flow/cases.zig");
const flow_do = @import("flow/do.zig");
const io_file = @import("io/file.zig");
const io_folder = @import("io/folder.zig");
const expect = std.testing.expect;

pub fn register(alloc: Allocator, ctx: *lisph.Context) !void {
    // core
    try definitions.Defn.register(alloc, ctx);
    try definitions.Lambda.register(alloc, ctx);
    try definitions.Set.register(alloc, ctx);
    try definitions.Export.register(alloc, ctx);
    try types.Type.register(alloc, ctx);
    try types.String.register(alloc, ctx);
    try types.Number.register(alloc, ctx);
    try types.Boolean.register(alloc, ctx);
    try types.Equals.register(alloc, ctx);
    // math
    try arithmetic.Plus.register(alloc, ctx);
    try arithmetic.Minus.register(alloc, ctx);
    try arithmetic.Times.register(alloc, ctx);
    try arithmetic.Divides.register(alloc, ctx);
    try logic.And.register(alloc, ctx);
    try logic.Or.register(alloc, ctx);
    try logic.Not.register(alloc, ctx);
    try logic.Nor.register(alloc, ctx);
    try logic.Nand.register(alloc, ctx);
    try logic.Xor.register(alloc, ctx);
    try comparison.Gth.register(alloc, ctx);
    try comparison.Lth.register(alloc, ctx);
    try comparison.Geq.register(alloc, ctx);
    try comparison.Leq.register(alloc, ctx);
    try bitwise.And.register(alloc, ctx);
    try bitwise.Or.register(alloc, ctx);
    try bitwise.Not.register(alloc, ctx);
    try bitwise.Sla.register(alloc, ctx);
    try bitwise.Sra.register(alloc, ctx);
    // flow
    try flow_conds.If.register(alloc, ctx);
    try flow_conds.Check.register(alloc, ctx);
    try flow_cases.Cases.register(alloc, ctx);
    try flow_do.Do.register(alloc, ctx);
    try flow_do.Exit.register(alloc, ctx);
    // IO
    try io_file.Exists.register(alloc, ctx);
    try io_folder.CD.register(alloc, ctx);
}

test {
    std.testing.refAllDecls(@This());
}

test "hello world" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const alloc = arena.allocator();
    var th = std.Io.Threaded.init(alloc, .{});
    const io = th.io();

    var dummy = try lisph.Expression.Context.dummy(alloc);

    try register(alloc, &dummy);

    var script = try lisph.parse(alloc,
        \\defn hello-world [] "hello world :D"
        \\
        \\echo (hello-world)
    );
    try script.run(alloc, io, &dummy);
}

test "fibonacci" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const alloc = arena.allocator();
    var th = std.Io.Threaded.init(alloc, .{});
    const io = th.io();

    var dummy = try lisph.Expression.Context.dummy(alloc);

    try register(alloc, &dummy);

    var script = try lisph.parse(alloc,
        \\(defn
        \\  fibo
        \\  [i]
        \\  (if (< $i 2)
        \\    1
        \\    (+
        \\      (fibo (- $i 1))
        \\      (fibo (- $i 2)))))
        \\
        \\(echo (fibo 0))
        \\(echo (fibo 1))
        \\(echo (fibo 3))
        \\(echo (fibo 5))
    );
    try script.run(alloc, io, &dummy);
}

test "inline" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const alloc = arena.allocator();
    var th = std.Io.Threaded.init(alloc, .{});
    const io = th.io();

    var dummy = try lisph.Expression.Context.dummy(alloc);

    try register(alloc, &dummy);

    var script = try lisph.parse(alloc,
        \\(echo foo)(echo bar)
        \\(echo foo) (echo bar)
    );
    try script.run(alloc, io, &dummy);
}
