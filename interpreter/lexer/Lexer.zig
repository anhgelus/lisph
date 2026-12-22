const std = @import("std");
const Iterator = std.unicode.Utf8Iterator;
const eql = std.mem.eql;
const expect = std.testing.expect;

const Self = @This();

pub const Kind = enum {
    string_delimiter,
    string_content,
    number,
    boolean,
    variable,
    variable_beg,
    variable_end,
    function_beg,
    function_end,
    function_separator,
    reference,
    list_beg,
    list_end,
    empty,
    separator,

    inline fn compatibleWith(self: @This(), kind: @This()) bool {
        if (self == .boolean and kind == .string_content) return true;
        if (self == .string_content and kind == .boolean) return true;
        if (self == .number and kind == .string_content) return true;
        if (self == .function_separator and kind == .separator) return true;
        return switch (self) {
            .string_content, .number, .separator, .function_separator => self == kind,
            else => false,
        };
    }
};

pub const Token = struct {
    kind: Kind,
    content: []const u8,
    is_identifier: bool,
    char: usize,
    line: usize,
};

iterator: Iterator,
before: ?Token = null,
next_string: bool = false,
line: usize = 1,
char: usize = 0,

pub fn next(self: *Self) ?Token {
    if (self.before) |it| {
        self.consume();
        return it;
    }
    const beg = self.iterator.i;
    var end = beg;
    var current_kind: ?Kind = null;
    var is_identifier = false;
    var new_line = false;
    defer {
        if (new_line) self.line += 1;
    }
    iter: while (self.iterator.nextCodepointSlice()) |rune| {
        if (new_line) {
            self.line += 1;
            new_line = false;
        }
        self.char += 1;
        if (eql(u8, rune, "#")) {
            while (self.iterator.nextCodepointSlice()) |r| {
                self.char += 1;
                if (eql(u8, r, "\n")) break;
            }
            new_line = true;
            current_kind = .separator;
        } else if (eql(u8, rune, "\n")) {
            new_line = true;
        }
        end = self.iterator.i;
        if (self.next_string or rune.len > 1) {
            self.next_string = false;
            current_kind = .string_content;
        } else if (eql(u8, self.iterator.bytes[beg..end], "true") or
            eql(u8, self.iterator.bytes[beg..end], "false"))
        {
            current_kind = .boolean;
        } else {
            switch (rune[0]) {
                '\\' => {
                    self.next_string = true;
                    continue;
                },
                '\r' => continue,
                else => current_kind = kindOf(rune[0], current_kind),
            }
        }
        const next_rune = self.iterator.peek(1);
        if (next_rune.len == 0) {
            is_identifier = current_kind == .string_content;
            break :iter;
        }
        if (current_kind == .separator and
            std.mem.endsWith(u8, self.iterator.bytes[beg..end], "\n\n"))
            current_kind = .function_separator;
        const next_kind: Kind = if (next_rune.len == 1)
            kindOf(next_rune[0], current_kind)
        else
            .string_content;
        if (current_kind == .string_content and
            (next_kind == .separator or
                next_kind == .variable_end or
                next_kind == .function_end or
                next_kind == .function_separator))
        {
            is_identifier = true;
            break :iter;
        } else if (current_kind == .function_beg and next_kind == .function_end) {
            const tok = self.next().?;
            end += tok.content.len;
            current_kind = .empty;
            break :iter;
        } else if (!current_kind.?.compatibleWith(next_kind)) break :iter;
    }
    return .{
        .kind = current_kind orelse return null,
        .content = self.iterator.bytes[beg..end],
        .is_identifier = is_identifier,
        .char = self.char,
        .line = self.line,
    };
}

pub inline fn skipSeparator(self: *Self, func: bool) bool {
    var ok = false;
    while (self.peek()) |it| {
        if (it.kind == .separator or (it.kind == .function_separator and (func or it.content.len == 1))) {
            self.consume();
            ok = true;
        } else break;
    }
    return ok;
}

pub fn peek(self: *Self) ?Token {
    self.before = self.next();
    return self.before;
}

pub fn consume(self: *Self) void {
    if (self.before == null) _ = self.peek();
    self.before = null;
}

pub fn kindOf(rune: u8, before: ?Kind) Kind {
    return switch (rune) {
        '(' => .function_beg,
        ')' => .function_end,
        '[' => .list_beg,
        ']' => .list_end,
        ';' => .function_separator,
        ' ', '\n' => .separator,
        '"' => .string_delimiter,
        '$' => .variable,
        '&' => .reference,
        '{' => if (before == null) .variable_beg else .string_content,
        '}' => .variable_end,
        '#' => .separator,
        else => if ((rune <= '9' and rune >= '0') and (before == null or before.? == .number))
            .number
        else
            .string_content,
    };
}

fn testBasicLexer(content: []const u8, k: Kind) !void {
    var lex = Self{ .iterator = .{ .bytes = content, .i = 0 } };
    const n = lex.next().?;
    expect(n.kind == k) catch {
        std.debug.print("invalid result: {} ({s}), wanted {}\n", .{ n.kind, n.content, k });
        try expect(false);
    };
    try expect(lex.next() == null);
}

test "basic kind" {
    try testBasicLexer("(", .function_beg);
    try testBasicLexer(")", .function_end);
    try testBasicLexer("()", .empty);
    try testBasicLexer("[", .list_beg);
    try testBasicLexer("]", .list_end);
    try testBasicLexer("$", .variable);
    try testBasicLexer("{", .variable_beg);
    try testBasicLexer("}", .variable_end);
    try testBasicLexer("0", .number);
    try testBasicLexer("9", .number);
    try testBasicLexer("00", .number);
    try testBasicLexer("09", .number);
    try testBasicLexer("0a", .string_content);
    try testBasicLexer("9a", .string_content);
    try testBasicLexer("\\(", .string_content);
    try testBasicLexer("\"", .string_delimiter);
    try testBasicLexer("hey", .string_content);
    try testBasicLexer("true", .boolean);
    try testBasicLexer("false", .boolean);
}

test "complexe" {
    var l = Self{ .iterator = Iterator{
        .bytes = "(id arg content)",
        .i = 0,
    } };

    var tok = l.next().?;
    try expect(tok.kind == .function_beg);
    tok = l.next().?;
    try expect(tok.kind == .string_content);
    try expect(tok.is_identifier);
    try expect(eql(u8, tok.content, "id"));
    tok = l.next().?;
    try expect(tok.kind == .separator);
    tok = l.next().?;
    try expect(tok.kind == .string_content);
    try expect(tok.is_identifier);
    try expect(eql(u8, tok.content, "arg"));
    tok = l.next().?;
    try expect(tok.kind == .separator);
    tok = l.next().?;
    try expect(tok.kind == .string_content);
    try expect(tok.is_identifier);
    try expect(eql(u8, tok.content, "content"));
    tok = l.next().?;
    try expect(tok.kind == .function_end);
    try expect(l.next() == null);

    l = Self{ .iterator = Iterator{
        .bytes = "$var",
        .i = 0,
    } };
    tok = l.next().?;
    try expect(tok.kind == .variable);
    tok = l.next().?;
    try expect(tok.kind == .string_content);
    try expect(std.mem.eql(u8, tok.content, "var"));
    try expect(l.next() == null);

    l = Self{ .iterator = Iterator{
        .bytes = "${var}",
        .i = 0,
    } };
    tok = l.next().?;
    try expect(tok.kind == .variable);
    tok = l.next().?;
    try expect(tok.kind == .variable_beg);
    tok = l.next().?;
    try expect(tok.kind == .string_content);
    try expect(std.mem.eql(u8, tok.content, "var"));
    tok = l.next().?;
    try expect(tok.kind == .variable_end);
    try expect(l.next() == null);
}

test "comment" {
    var l = Self{ .iterator = Iterator{
        .bytes =
        \\foo
        \\bar # comment
        \\hello world
        ,
        .i = 0,
    } };

    var tok = l.next().?;
    try expect(tok.is_identifier);
    try expect(eql(u8, tok.content, "foo"));
    try expect(tok.line == 1);
    tok = l.next().?;
    try expect(tok.kind == .separator);
    try expect(eql(u8, tok.content, "\n"));
    try expect(tok.line == 1);
    tok = l.next().?;
    try expect(tok.is_identifier);
    try expect(eql(u8, tok.content, "bar"));
    try expect(tok.line == 2);
    tok = l.next().?;
    try expect(tok.kind == .separator);
    try expect(eql(u8, tok.content, " # comment\n"));
    try expect(tok.line == 2);
    tok = l.next().?;
    try expect(tok.is_identifier);
    try expect(eql(u8, tok.content, "hello"));
    try expect(tok.line == 3);
    tok = l.next().?;
    try expect(tok.kind == .separator);
    try expect(eql(u8, tok.content, " "));
    try expect(tok.line == 3);
    tok = l.next().?;
    try expect(tok.is_identifier);
    try expect(eql(u8, tok.content, "world"));
    try expect(tok.line == 3);
}
