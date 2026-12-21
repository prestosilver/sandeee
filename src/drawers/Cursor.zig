const std = @import("std");
const wio = @import("wio");

const drawers = @import("../drawers.zig");
const util = @import("../util.zig");
const math = @import("../math.zig");

const Color = math.Color;
const Vec2 = math.Vec2;
const Vec3 = math.Vec3;
const Rect = math.Rect;

const SpriteBatch = util.SpriteBatch;
const VertArray = util.VertArray;
const graphics = util.graphics;

pub const CursorData = struct {
    source: Rect,
    size: Vec2 = .{ .x = 32, .y = 32 },
    pos: Vec2 = .{},
    color: Color = .white,
    total: usize,
    index: usize = 0,
    flip: bool = false,

    pub fn getVerts(self: *const CursorData, pos: Vec3) SpriteBatch.Error!VertArray {
        var result: VertArray = try .capacity(6);

        var x: f32 = self.pos.x;
        var y: f32 = self.pos.y;
        if (self.index != 0) {
            x -= self.size.x / 2;
            y -= self.size.y / 2;
        }

        var source = self.source;
        source.w /= @as(f32, @floatFromInt(self.total));
        source.x += source.w * @as(f32, @floatFromInt(self.index));

        try result.appendQuad(
            .{
                .x = pos.x + x,
                .y = pos.y + y,
                .w = self.size.x,
                .h = self.size.y,
            },
            source,
            .{ .flip_x = self.flip },
        );

        return result;
    }
};

pub const drawer = SpriteBatch.Drawer(CursorData);
