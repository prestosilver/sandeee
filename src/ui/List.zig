const std = @import("std");

const drawers = @import("../drawers.zig");
const math = @import("../math.zig");
const util = @import("../util.zig");
const ui = @import("../ui.zig");

const Sprite = drawers.Sprite;

const Color = math.Color;
const Rect = math.Rect;
const Vec2 = math.Vec2;
const Size = math.Size;

const Element = ui.Element;

const log = util.log;

const List = @This();

pub const FOCUSABLE = true;

pub const Entry = struct {
    icon: ?Sprite = null,
    name: []const u8,
};

const ICON_SIZE = 64;

base: Element,
flags: packed struct {
    mode: enum(u1) { icons, list } = .list,
} = .{},
items: []const Entry = &.{},

pub fn init(self: *List, context: *ui.Context, name: []const u8) void {
    self.* = .{
        .base = .init(context, name, ui.List, .{}),
    };
}

pub fn measure(element: *Element, avail: Size) Size {
    const self: *List = @fieldParentPtr("base", element);
    const context = element.context;

    switch (self.flags.mode) {
        .list => {
            return .{
                .h = context.font.size * @as(f32, @floatFromInt(self.items.len)),
                .w = avail.w,
            };
        },
        .icons => {
            const row_count = @floor(avail.w / ICON_SIZE);
            const col_count = @ceil(@as(f32, @floatFromInt(self.items.len)) / row_count);

            return .{
                .h = col_count * ICON_SIZE,
                .w = avail.w,
            };
        },
    }
}

pub fn draw(element: *Element) void {
    const self: *List = @fieldParentPtr("base", element);
    const context = element.context;

    const bounds_abs = element.bounds_abs;

    switch (self.flags.mode) {
        .icons => for (self.items) |item| {
            _ = item;
        },
        .list => {
            var y: f32 = bounds_abs.y;
            for (self.items) |item| {
                context.font.draw(.{
                    .text = item.name,
                    .pos = .add(.{
                        .x = bounds_abs.x,
                        .y = y,
                    }, context.offset),
                }) catch unreachable;
                y += context.font.size;
            }
        },
    }
}
