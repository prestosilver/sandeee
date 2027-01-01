const std = @import("std");
const wio = @import("wio");

const sandeee_data = @import("../../data.zig");
const drawers = @import("../../drawers.zig");
const system = @import("../../system.zig");
const events = @import("../../events.zig");
const math = @import("../../math.zig");
const util = @import("../../util.zig");

const Sprite = drawers.Sprite;
const Popup = drawers.Popup;

const Rect = math.Rect;
const Vec2 = math.Vec2;
const Color = math.Color;

const ShaderManager = util.ShaderManager;
const FontManager = util.FontManager;
const SpriteBatch = util.SpriteBatch;
const Shader = util.Shader;
const Font = util.Font;
const allocator = util.allocator;

const files = system.files;

const EventManager = events.EventManager;
const window_events = events.windows;

const strings = sandeee_data.strings;

const SubmitError = std.mem.Allocator.Error || system.files.FileError;

pub const PopupFilePick = struct {
    const Self = @This();

    path: std.ArrayList(u8) = .empty,
    submit: *const fn (?*files.File, *anyopaque) SubmitError!void,
    err: ?[]const u8 = null,
    data: *anyopaque,

    pub fn draw(self: *Self, bnds: Rect) !void {
        const font = FontManager.get(.static(.main)).?;

        try font.draw(.{
            .pos = bnds.location(),
            .text = "Enter the files path:",
        });

        const maxlen: usize = @intFromFloat((bnds.w - 60) / font.sizeText(.{
            .text = "A",
        }).w);

        const text = if (self.path.items.len > maxlen)
            try std.mem.concat(allocator, u8, &.{ strings.DOTS, self.path.items[self.path.items.len - maxlen + 1 ..] })
        else
            try allocator.dupe(u8, self.path.items);
        defer allocator.free(text);

        const text_background: Sprite = .atlas(.static(.ui), .{
            .source = .{ .x = 2.0 / 8.0, .y = 3.0 / 8.0, .w = 1.0 / 8.0, .h = 1.0 / 8.0 },
            .size = .{ .w = bnds.w - 60, .h = 32 },
        });

        const text_foreground: Sprite = .atlas(.static(.ui), .{
            .source = .{ .x = 3.0 / 8.0, .y = 3.0 / 8.0, .w = 1.0 / 8.0, .h = 1.0 / 8.0 },
            .size = .{ .w = bnds.w - 64, .h = 28 },
        });

        try SpriteBatch.global.draw(Sprite, &text_background, ShaderManager.get(.static(.base)).?, .{ .x = bnds.x + 28, .y = bnds.y + font.size * 2 - 4 });
        try SpriteBatch.global.draw(Sprite, &text_foreground, ShaderManager.get(.static(.base)).?, .{ .x = bnds.x + 30, .y = bnds.y + font.size * 2 - 2 });

        try font.draw(.{
            .pos = bnds.location().add(.{ .x = 30, .y = font.size * 2 }),
            .text = text,
            .wrap = bnds.w - 60,
            .maxlines = 1,
        });

        if (self.err) |err|
            try font.draw(.{
                .pos = bnds.location().add(.{ .x = 0, .y = font.size * 4 }),
                .text = err,
                .wrap = bnds.w - 60,
                .color = .red,
            });
    }

    pub fn key(self: *Self, keycode: wio.Key, _: wio.Modifiers, down: bool) !void {
        if (!down) return;

        if (keycode == .backspace) {
            if (self.err) |err|
                allocator.free(err);
            self.err = null;

            _ = self.path.pop();
        }

        if (keycode == .enter) {
            const root = try files.FolderLink.resolve(.root);

            const file = root.getFile(self.path.items) catch {
                if (self.err) |err|
                    allocator.free(err);
                self.err = try allocator.dupe(u8, "File Not Found");
                return;
            };

            try self.submit(file, self.data);
            try events.EventManager.event_popup_close.send(.{ .popup_conts = self });
        }
    }

    pub fn char(self: *Self, char_string: []const u8, _: wio.Modifiers) !void {
        // TODO: better multi char support
        if (std.mem.eql(u8, char_string, "\n")) return;
        if (char_string.len > 1) return;

        if (self.err) |err|
            allocator.free(err);
        self.err = null;

        try self.path.appendSlice(allocator, char_string);
    }

    pub fn deinit(self: *Self) void {
        if (self.err) |err|
            allocator.free(err);
        self.path.deinit(allocator);

        allocator.destroy(self);
    }
};
