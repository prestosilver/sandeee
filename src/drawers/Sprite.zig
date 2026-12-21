const std = @import("std");

const util = @import("../util.zig");
const math = @import("../math.zig");

const Color = math.Color;
const Vec2 = math.Vec2;
const Size = math.Size;
const Vec3 = math.Vec3;
const Rect = math.Rect;

const SpriteBatch = util.SpriteBatch;
const VertArray = util.VertArray;

pub const SpriteData = struct {
    source: Rect,
    size: Size,
    color: Color = .white,

    pub fn getVerts(self: *const SpriteData, pos: Vec3) !VertArray {
        var result: VertArray = try .capacity(6);

        try result.appendQuad(.{
            .x = pos.x,
            .y = pos.y,
            .w = self.size.w,
            .h = self.size.h,
        }, self.source, .{ .color = self.color });

        return result;
    }
};

pub const drawer = SpriteBatch.Drawer(SpriteData);
