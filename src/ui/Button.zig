const std = @import("std");
const wio = @import("wio");

const drawers = @import("../drawers.zig");
const math = @import("../math.zig");
const util = @import("../util.zig");
const ui = @import("../ui.zig");

const Sprite = drawers.Sprite;

const Color = math.Color;
const Rect = math.Rect;
const Vec2 = math.Vec2;
const Size = math.Size;

const SpriteBatch = util.SpriteBatch;
const Shader = util.Shader;
const Font = util.Font;
const log = util.log;

const Context = ui.Context;
const Element = ui.Element;
const Event = ui.Context.Event;

const Button = @This();

base: Element,
label: []const u8 = "",
icon: ?Sprite = null,
style: enum { filled, outlined, text, icon } = .filled,
gap: f32 = 6,

border_width: f32 = 2,

animation_timer: f32 = 1.0,
bg_current: Color = .white,
fg_current: Color = .white,

pub const FOCUSABLE: bool = true;

pub fn init(self: *Button, context: *ui.Context, name: []const u8) void {
    self.* = .{
        .base = .init(context, name, ui.Button, .{}),
    };
}

pub fn measure(element: *const Element, _: Size) Size {
    const self: *const Button = @fieldParentPtr("base", element);

    const text_size = element.context.font.sizeText(.{
        .text = self.label,
    });
    const icon_size = if (self.icon) |icon| icon.data.size else Size{};

    var total_size: Size = if (text_size.w > 0 and icon_size.w > 0) .{
        .w = text_size.w + self.gap + icon_size.w,
        .h = @max(text_size.h, icon_size.h),
    } else .{
        .w = text_size.w + icon_size.w,
        .h = @max(text_size.h, icon_size.h),
    };

    total_size.w = @max(total_size.w, 32);
    total_size.h = @max(total_size.h, 16);

    return total_size;
}

pub fn draw(element: *Element) void {
    const self: *Button = @fieldParentPtr("base", element);
    const context = element.context;

    var bg: Color = undefined;
    var fg: Color = undefined;
    var border: Color = undefined;
    if (!element.flags.enabled) {
        bg = context.theme.colors.raised_disabled;
        fg = context.theme.colors.raised_text;
        border = context.theme.colors.border;
    } else if (element.flags.pressed) {
        bg = context.theme.colors.lowered_bg;
        fg = context.theme.colors.lowered_text;
        border = context.theme.colors.border_hover;
    } else if (element.flags.hovered) {
        bg = context.theme.colors.lowered_bg.mix(context.theme.colors.raised_hover, self.animation_timer);
        fg = context.theme.colors.lowered_text.mix(context.theme.colors.raised_text, self.animation_timer);
        border = context.theme.colors.border_hover;
    } else {
        bg = context.theme.colors.raised_bg.mix(context.theme.colors.lowered_bg, 1.0 - self.animation_timer);
        fg = context.theme.colors.raised_text.mix(context.theme.colors.lowered_text, 1.0 - self.animation_timer);
        border = context.theme.colors.border_hover;
    }

    switch (self.style) {
        .filled => {
            context.drawRectangle(element.bounds_abs, bg);
            context.drawRectangleOutline(element.bounds_abs, self.border_width, border);
        },
        .outlined => {
            if (element.flags.hovered or element.flags.pressed) {
                context.drawRectangle(element.bounds_abs, bg.withAlpha(0.1));
            }
            context.drawRectangleOutline(element.bounds_abs, self.border_width, border);
        },
        .text => {
            if (element.flags.hovered or element.flags.pressed) {
                context.drawRectangle(element.bounds_abs, bg.withAlpha(0.1));
            }
        },
        .icon => {},
    }

    if (element.flags.focused) {
        const ring = element.bounds_abs.expand(context.theme.focus_border);
        const focus_color = context.theme.colors.accent;
        context.drawRectangleOutline(ring, context.theme.focus_border, focus_color);
    }

    const content_rect = element.contentRect();

    if (self.icon) |icon| {
        const icon_y = content_rect.y + (content_rect.h - icon.data.size.h) / 2.0;
        context.drawSprite(&icon, .{
            .x = content_rect.x,
            .y = icon_y,
        });
    }

    if (self.label.len > 0) {
        const text_size = context.font.sizeText(.{
            .text = self.label,
        });
        const pos: Vec2 = .{
            .y = content_rect.y + (content_rect.h - text_size.h) / 2.0,
            .x = content_rect.x + if (self.icon) |icon| icon.data.size.w + self.gap else 0,
        };
        context.font.draw(.{
            .shader = context.font_shader,
            .text = self.label,
            .pos = pos.add(context.offset),
        }) catch unreachable;
    }
}

pub fn onEvent(element: *Element, event: *Event, _: *anyopaque) bool {
    const self: *Button = @fieldParentPtr("base", element);
    const context = element.context;

    switch (event.kind) {
        .mouse_enter => {
            context.tweenFloat(element, &self.animation_timer, 0.0, .fromMilliseconds(240), .out_cubic);
            return false;
        },
        .mouse_leave => {
            context.tweenFloat(element, &self.animation_timer, 1.0, .fromMilliseconds(240), .out_cubic);
            return false;
        },
        .key_down => {
            if (event.data.key.key == .space or
                event.data.key.key == .enter)
                if (element.flags.enabled) {
                    var ev: Event = .{
                        .kind = .mouse_click,
                    };
                    return context.dispatch(element, &ev);
                };
        },
        else => {},
    }

    return false;
}
