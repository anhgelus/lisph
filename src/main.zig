const std = @import("std");
const lisph = @import("interpreter");
const lib = @import("lib");

pub fn main(init: std.process.Init) !void {
    var iter = try init.minimal.args.iterateAllocator(init.gpa);
    defer iter.deinit();
    _ = iter.skip();
    const alloc = init.arena.allocator();
    var trace: ?lisph.Trace = null;
    var ctx = try lisph.Context.init(alloc, &trace, init.environ_map);
    try lib.register(alloc, &ctx);
    if (iter.next()) |arg| {
        if (std.mem.eql(u8, arg, "-c")) {
            const r = iter.next() orelse @panic("requires an argument after '-c'");
            if (iter.skip()) @panic("only one argument can be used with '-c'");
            var script = try lisph.parse(alloc, r);
            try run_script(alloc, init.io, &script, &ctx);
            return;
        }
        try handleFile(init, &ctx, arg);
        while (iter.next()) |a| try handleFile(init, &ctx, a);
    } else {}
}

fn handleFile(init: std.process.Init, ctx: *lisph.Context, file: []const u8) !void {
    const alloc = init.arena.allocator();
    const b = try std.Io.Dir
        .cwd()
        .readFileAlloc(init.io, file, alloc, .unlimited);
    var script = try lisph.parse(alloc, b);
    try run_script(alloc, init.io, &script, ctx);
}

fn run_script(alloc: std.mem.Allocator, io: std.Io, script: *lisph.Script, ctx: *lisph.Context) !void {
    script.run(alloc, io, ctx) catch |err| {
        var buf: [4096]u8 = undefined;
        const stderr = try io.lockStderr(&buf, null);
        _ = try stderr.file_writer.interface.print("script failed: {s}\n", .{@errorName(err)});
        try ctx.trace.*.?.format(&stderr.file_writer.interface);
        try stderr.file_writer.flush();
        std.process.exit(1);
    };
}
