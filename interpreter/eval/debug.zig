const std = @import("std");
const Expression = @import("Expression.zig");

pub const Location = struct {
    line: usize,
    char: usize,
};

pub const Trace = struct {
    loc: Location,
    parent: *const ?Trace,
    args: ?[]const Expression = null,
    name: []const u8,

    pub fn init(loc: Location, parent: *const ?Trace, name: []const u8) Trace {
        return .{
            .loc = loc,
            .parent = parent,
            .name = name,
        };
    }

    pub fn format(
        self: @This(),
        writer: *std.Io.Writer,
    ) std.Io.Writer.Error!void {
        _ = try writer.write(self.name);
        if (self.args) |args|
            try writer.print(" with {} args", .{args.len});
        _ = try writer.write("\n");
        if (self.parent.*) |it| try it.format(writer);
    }
};
