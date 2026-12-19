const std = @import("std");
const wio = @import("wio");

const Windows = @import("../windows.zig");
const drawers = @import("../drawers.zig");
const system = @import("../system.zig");
const events = @import("../events.zig");
const math = @import("../math.zig");
const util = @import("../util.zig");
const data = @import("../data.zig");

const Window = drawers.Window;

const Rect = math.Rect;
const Vec2 = math.Vec2;
const Size = math.Size;
const Color = math.Color;

const FontManager = util.FontManager;
const SpriteBatch = util.SpriteBatch;
const Shader = util.Shader;
const Font = util.Font;
const allocator = util.allocator;
const log = util.log;

const Shell = system.Shell;
const files = system.files;

const EventManager = events.EventManager;
const system_events = events.system;

const strings = data.strings;

// TODO: unhardcode, move to settings
const MAX_SIZE = 100000;

pub const CMDData = struct {
    const Self = @This();

    bt: std.array_list.Managed(u8),
    input_buffer: [256]u8 = undefined,
    input_len: u8 = 0,
    input_idx: u8 = 0,

    history: std.array_list.Managed([]const u8),
    history_idx: usize = 0,
    shell: Shell,
    bot: bool = false,
    close: bool = false,

    pub fn processBT(self: *Self) !void {
        const old_items = self.bt.items;
        var idx: usize = 0;

        for (old_items) |ch| {
            switch (ch) {
                '\x08' => {
                    if (idx > 0) idx -= 1;
                },
                '\x01' => {
                    idx = 0;
                },
                '\r' => {
                    if (std.mem.lastIndexOf(u8, self.bt.items[0..idx], "\n")) |newidx|
                        idx = newidx + 1
                    else
                        idx = 0;
                },
                else => {
                    self.bt.items[idx] = ch;
                    idx += 1;
                },
            }
        }

        self.bt.items.len = idx;
    }

    pub fn draw(self: *Self, bnds: *Rect, props: *Window.Data.WindowContents.WindowProps) !void {
        const font = FontManager.get("main").?;

        if (props.scroll == null) {
            props.scroll = .{
                .offset_start = 0,
            };
        }

        props.close = self.close;

        if (self.bt.items.len > MAX_SIZE) {
            @memmove(self.bt.items[0..MAX_SIZE], self.bt.items[self.bt.items.len - MAX_SIZE ..]);
            self.bt.shrinkRetainingCapacity(MAX_SIZE);
        }

        var idx: usize = 0;
        const offset = if (self.bot) 0 else props.scroll.?.maxy - props.scroll.?.value;

        if (self.shell.vm == null) {
            const shell_prompt = try self.shell.getPrompt();

            defer allocator.free(shell_prompt);

            const prompt = try std.mem.concat(allocator, u8, &.{ shell_prompt, self.input_buffer[0..self.input_len] });
            defer allocator.free(prompt);

            try font.draw(.{
                .text = prompt,
                .pos = .{
                    .x = bnds.x + 6,
                    .y = bnds.y + bnds.h - font.size - 6 + offset,
                },
                .color = .white,
                .wrap = bnds.w - 30,
            });
            try font.draw(.{
                .text = "|",
                .pos = .{
                    .x = bnds.x + font.sizeText(.{
                        .text = prompt[0 .. shell_prompt.len + self.input_idx],
                    }).w,
                    .y = bnds.y + bnds.h - font.size - 6 + offset,
                },
                .color = .white,
            });
            idx += 1;
        } else {
            const result = try self.shell.getVMResult();
            if (result) |result_data| {
                defer result_data.deinit();

                try self.bt.appendSlice(result_data.data);
                try self.processBT();

                idx += 1;

                self.bot = true;
            }
        }

        var lines = std.mem.splitBackwardsScalar(u8, self.bt.items, '\n');

        var y = bnds.y + bnds.h - @as(f32, @floatFromInt(idx)) * font.size - 6 + offset;

        var height: f32 = @as(f32, @floatFromInt(idx)) * font.size;

        while (lines.next()) |line| {
            height += font.sizeText(.{ .text = line, .wrap = bnds.w - 30 }).h;

            if (y < bnds.y) continue;

            y -= font.sizeText(.{ .text = line, .wrap = bnds.w - 30 }).h;

            if (y > bnds.y + bnds.h) continue;

            try font.draw(.{
                .text = line,
                .pos = .{ .x = bnds.x + 6, .y = y },
                .color = .white,
                .wrap = bnds.w - 30,
            });
        }

        props.scroll.?.maxy = @max(height, bnds.h) - bnds.h + font.size;
        if (self.bot) {
            self.bot = false;
            props.scroll.?.value = props.scroll.?.maxy;
        }

        return;
    }

    pub fn char(self: *Self, char_string: []const u8, _: wio.Modifiers) !void {
        // TODO: better multi char support
        if (std.mem.eql(u8, char_string, "\n")) return;
        if (char_string.len > 1) return;

        if (self.shell.vm != null) {
            for (char_string) |ch|
                try self.shell.appendVMIn(ch);

            return;
        }

        if (self.input_len < 255) {
            std.mem.copyBackwards(u8, self.input_buffer[self.input_idx + 1 ..], self.input_buffer[self.input_idx..255]);
            self.input_buffer[self.input_idx] = char_string[0];
            self.input_len += 1;
            self.input_idx += 1;
        }
    }

    pub fn key(self: *Self, code: wio.Key, mods: wio.Modifiers, down: bool) !void {
        _ = mods;
        if (!down) return;
        if (self.shell.vm != null) {
            switch (code) {
                .enter => {
                    try self.shell.appendVMIn('\n');
                },
                .backspace => {
                    try self.shell.appendVMIn('\x08');
                },
                else => {},
            }

            return;
        }

        self.bot = true;

        switch (code) {
            .enter => {
                if (self.shell.vm != null) {
                    try self.shell.appendVMIn('\n');

                    return;
                }

                if (self.input_len != 0 and (self.history.items.len == 0 or !std.mem.eql(u8, self.history.getLast(), self.input_buffer[0..self.input_len])))
                    try self.history.append(try allocator.dupe(u8, self.input_buffer[0..self.input_len]));

                const shell_prompt = try self.shell.getPrompt();
                defer allocator.free(shell_prompt);

                const prompt = try std.mem.concat(allocator, u8, &.{ "\n", shell_prompt, self.input_buffer[0..self.input_len], "\n" });
                defer allocator.free(prompt);

                try self.bt.appendSlice(prompt);

                const al = self.shell.run(self.input_buffer[0..self.input_len]) catch |err| {
                    const msg = @errorName(err);

                    try self.bt.appendSlice("Error: ");
                    try self.bt.appendSlice(msg);

                    self.input_len = 0;
                    self.input_idx = 0;
                    self.history_idx = self.history.items.len;
                    return;
                };

                if (al.exit)
                    self.close = true;

                defer allocator.free(al.data);

                if (al.data.len == 0 and self.shell.vm == null)
                    _ = self.bt.pop();

                if (al.clear) {
                    self.bt.clearAndFree();
                } else {
                    try self.bt.appendSlice(al.data);
                }

                self.input_len = 0;
                self.input_idx = 0;
                self.history_idx = self.history.items.len;

                try self.processBT();
            },
            .up => {
                if (self.history_idx > 0) {
                    self.history_idx -= 1;
                    self.input_len = @as(u8, @intCast(self.history.items[self.history_idx].len));
                    self.input_idx = self.input_len;
                    @memcpy(self.input_buffer[0..self.input_len], self.history.items[self.history_idx]);
                }
            },
            .down => {
                if (self.history_idx < self.history.items.len) {
                    self.history_idx += 1;
                    if (self.history_idx == self.history.items.len) {
                        self.input_len = 0;
                        self.input_idx = 0;
                    } else {
                        self.input_len = @as(u8, @intCast(self.history.items[self.history_idx].len));
                        self.input_idx = self.input_len;
                        @memcpy(self.input_buffer[0..self.input_len], self.history.items[self.history_idx]);
                    }
                }
            },
            .left => {
                if (self.input_idx != 0) {
                    self.input_idx -= 1;
                }
            },
            .right => {
                if (self.input_idx != self.input_len) {
                    self.input_idx += 1;
                }
            },
            .backspace => {
                if (self.input_idx != 0) {
                    self.input_len -= 1;
                    self.input_idx -= 1;
                    std.mem.copyForwards(u8, self.input_buffer[self.input_idx..255], self.input_buffer[self.input_idx + 1 ..]);
                }
            },
            .delete => {
                if (self.input_idx != self.input_len) {
                    std.mem.copyForwards(u8, self.input_buffer[self.input_idx..255], self.input_buffer[self.input_idx + 1 ..]);
                    self.input_len -= 1;
                }
            },
            else => {},
        }
    }

    pub fn deinit(self: *Self) void {
        // free backtrace
        self.bt.deinit();

        // free vm
        self.shell.deinit();

        // free history
        for (self.history.items) |item| {
            allocator.free(item);
        }
        self.history.deinit();

        // free self
        allocator.destroy(self);
    }
};

pub fn init() !Window.Data.WindowContents {
    const self = try allocator.create(CMDData);

    self.* = .{
        .bt = .fromOwnedSlice(
            allocator,
            try allocator.dupe(u8, "Welcome to Sh" ++ strings.EEE ++ "l\nUse help to list possible commands\n"),
        ),
        .history = try .initCapacity(allocator, 32),
        .shell = .{
            .root = .home,
            .vm = null,
        },
    };

    return Window.Data.WindowContents.init(self, "cmd", "CMD", .black);
}
