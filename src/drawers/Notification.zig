const std = @import("std");

const drawers = @import("../drawers.zig");
const util = @import("../util.zig");
const math = @import("../math.zig");

const Sprite = drawers.Sprite;
const Window = drawers.Window;

const Color = math.Color;
const Vec2 = math.Vec2;
const Vec3 = math.Vec3;
const Rect = math.Rect;

const ShaderManager = util.ShaderManager;
const FontManager = util.FontManager;
const SpriteBatch = util.SpriteBatch;
const VertArray = util.VertArray;
const Graphics = util.Graphics;
const Shader = util.Shader;
const Font = util.Font;
const allocator = util.allocator;

const TOTAL_SPRITES: f32 = 1;
const TEX_SIZE: f32 = 32;

pub const NotificationData = struct {
    time: f32 = 3.0,
    icon: ?Sprite,
    title: []const u8,
    text: []const u8,
    source: Rect = .{ .w = 1, .h = 1 },
    color: Color = .white,

    pub fn update(self: *NotificationData, dt: f32) !void {
        self.time = @max(@as(f32, 0), self.time - dt);
    }

    pub fn getVerts(_: *const NotificationData, pos: Vec3) !VertArray {
        const target2d = Graphics.getSize().toVec2().sub(.{ .x = 260, .y = 100 + 80 * pos.x });

        var result: VertArray = try .capacity(9 * 6);

        const targetpos = target2d.toVec3();

        try result.appendQuad(.{ .x = targetpos.x, .y = targetpos.y, .w = 250, .h = 70 }, .{
            .x = 2.0 / 8.0,
            .y = 0.0,
            .w = 1.0 / 8.0,
            .h = 1.0 / 8.0 / TOTAL_SPRITES,
        }, .{});

        try result.appendQuad(.{ .x = targetpos.x + 2, .y = targetpos.y + 2, .w = 250 - 4, .h = 70 - 4 }, .{
            .x = 3.0 / 8.0,
            .y = 0.0,
            .w = 1.0 / 8.0,
            .h = 1.0 / 8.0 / TOTAL_SPRITES,
        }, .{});

        return result;
    }

    pub fn drawContents(self: *NotificationData, idx: usize) !void {
        const desk_size = Graphics.getSize();

        const font = FontManager.get(.static(.main)).?;
        const shader = ShaderManager.get(.static(.base)).?;

        if (self.icon) |*icon| {
            icon.data.size.w = 60;
            icon.data.size.h = 60;

            const pos = desk_size.toVec2().sub(.{ .x = 255, .y = 95 + 80 * @as(f32, @floatFromInt(idx)) });

            try SpriteBatch.global.draw(Sprite, icon, shader, .{ .x = pos.x, .y = pos.y });
        }

        try font.draw(.{
            .text = self.title,
            .pos = desk_size.toVec2().sub(.{ .x = 180, .y = 100 + 80 * @as(f32, @floatFromInt(idx)) }),
            .color = .black,
            .wrap = 160,
            .maxlines = 1,
        });

        try font.draw(.{
            .text = self.text,
            .pos = desk_size.toVec2().sub(.{ .x = 180, .y = 100 - font.size + 80 * @as(f32, @floatFromInt(idx)) }),
            .color = .black,
            .wrap = 160,
            .maxlines = 3,
        });
    }
};

pub const drawer = SpriteBatch.Drawer(NotificationData);
