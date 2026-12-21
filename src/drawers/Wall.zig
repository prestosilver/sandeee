const std = @import("std");

const drawers = @import("../drawers.zig");
const util = @import("../util.zig");
const math = @import("../math.zig");

const Color = math.Color;
const Size = math.Size;
const Vec2 = math.Vec2;
const Vec3 = math.Vec3;
const Rect = math.Rect;

const TextureManager = util.TextureManager;
const SpriteBatch = util.SpriteBatch;
const VertArray = util.VertArray;
const Shader = util.Shader;
const Font = util.font;

pub const WallData = struct {
    pub const Mode = enum {
        color,
        tile,
        center,
        stretch,
        fill,
        zoom,
    };

    dims: *const Size,
    mode: Mode = .center,

    pub fn getVerts(self: *const WallData, _: Vec3) !VertArray {
        var result: VertArray = try .capacity(6);

        const par: *const SpriteBatch.Drawer(WallData) = @fieldParentPtr("data", self);
        const size = (TextureManager.get(par.texture.atlas) orelse return result).size;

        switch (self.mode) {
            .color => {},
            .fill => {
                const x_ratio: f32 = self.dims.w / size.w;
                const y_ratio: f32 = self.dims.h / size.h;
                const max_ratio: f32 = @max(x_ratio, y_ratio);

                const w = max_ratio * size.w;
                const h = max_ratio * size.h;

                try result.appendQuad(.{
                    .w = w,
                    .h = h,
                    .x = (self.dims.w - w) / 2,
                    .y = (self.dims.h - h) / 2,
                }, .{ .w = 1, .h = 1 }, .{});
            },
            .tile => {
                try result.appendQuad(.{
                    .w = self.dims.w,
                    .h = self.dims.h,
                    .x = 0,
                    .y = 0,
                }, .{
                    .w = self.dims.w / size.w,
                    .h = self.dims.h / size.h,
                }, .{});
            },
            .center => {
                try result.appendQuad(.{
                    .w = size.w,
                    .h = size.h,
                    .x = (self.dims.w - size.w) / 2,
                    .y = (self.dims.h - size.h) / 2,
                }, .{ .w = 1, .h = 1 }, .{});
            },
            .stretch => {
                try result.appendQuad(.{
                    .w = self.dims.w,
                    .h = self.dims.h,
                    .x = 0,
                    .y = 0,
                }, .{ .w = 1, .h = 1 }, .{});
            },
            else => {},
        }

        return result;
    }
};

pub const drawer = SpriteBatch.Drawer(WallData);
