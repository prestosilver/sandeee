const std = @import("std");
const builtin = @import("builtin");
const wio = @import("wio");
const zgl = @import("zgl");

const Windows = @import("../windows.zig");
const drawers = @import("../drawers.zig");
const system = @import("../system.zig");
const events = @import("../events.zig");
const math = @import("../math.zig");
const util = @import("../util.zig");
const data = @import("../data.zig");

const Window = drawers.Window;
const Sprite = drawers.Sprite;

const Rect = math.Rect;
const Vec2 = math.Vec2;
const Vec3 = math.Vec3;
const Size = math.Size;
const Color = math.Color;

const ShaderManager = util.ShaderManager;
const SpriteBatch = util.SpriteBatch;
const VertArray = util.VertArray;
const Texture = util.Texture;
const Shader = util.Shader;
const Font = util.Font;
const allocator = util.allocator;
const graphics = util.graphics;
const log = util.log;

const Vm = system.Vm;
const files = system.files;

const DEFAULT_SIZE: Size = .{ .w = 600, .h = 400 };

const WindowId = u8;

pub const VMData = struct {
    const Self = @This();

    pub var used_ids: [std.math.maxInt(WindowId)]?*VMData = @splat(null);
    var last_id: WindowId = 0;

    texture: Texture,
    framebuffer: zgl.Framebuffer,
    renderbuffer: zgl.Renderbuffer,
    arraybuffer: zgl.Buffer,

    spritebatch: SpriteBatch,
    size: Size,

    font: ?*Font = null,

    id: WindowId,
    shader: *Shader,

    total_counter: usize = 0,
    frame_counter: usize = 0,
    time: f32 = 0,
    fps: f32 = 0,
    debug: bool = false,
    input: std.array_list.Managed(wio.Key) = .init(allocator),
    mousebtn: ?wio.MouseButton = null,
    mousepos: Vec2 = .{},

    tags: struct {
        should_close: bool = false,
        title_ptr: ?*[]const u8 = null,
        set_title: ?[]const u8 = null,
        pos: ?Vec2 = null,
        size: ?Size = null,
        min_size: ?Vec2 = null,
        max_size: ?Vec2 = null,
        color: ?Color = null,
    } = .{},

    const VMDataEntry = union(enum) {
        rect: struct {
            loc: Vec3,
            s: Sprite,
        },
        text: struct {
            pos: Vec2,
            text: []const u8,
        },
    };

    pub fn addRect(self: *VMData, texture: []const u8, src: Rect, dst: Rect) !void {
        try self.spritebatch.draw(
            Sprite,
            &.atlas(texture, .{
                .source = src,
                .size = dst.size(),
            }),
            self.shader,
            dst.location().toVec3(),
        );
    }

    pub fn addText(self: *VMData, dst: Vec2, text: []const u8) !void {
        if (self.font == null)
            return;

        try self.font.?.draw(
            .{
                .batch = &self.spritebatch,
                .pos = dst,
                .text = text,
            },
        );
    }

    pub fn flip(self: *VMData) !void {
        {
            graphics.Context.makeCurrent();
            defer graphics.Context.makeNotCurrent();

            if (self.texture.size.w != self.size.w or
                self.texture.size.h != self.size.h)
            {
                const old_renderbuffer: zgl.Renderbuffer = @fromBackingInt(@intCast(zgl.getInteger(.renderbuffer_binding)));
                defer old_renderbuffer.bind(.buffer);

                self.renderbuffer.bind(.buffer);
                self.renderbuffer.storage(
                    .buffer,
                    .depth_stencil,
                    @intFromFloat(self.size.w),
                    @intFromFloat(self.size.h),
                );

                self.texture.tex.bind(.@"2d");
                zgl.textureImage2D(
                    .@"2d",
                    0,
                    .rgba,
                    @intFromFloat(self.size.w),
                    @intFromFloat(self.size.h),
                    .rgba,
                    .unsigned_byte,
                    null,
                );

                self.texture.size = self.size;
            }

            const old_framebuffer: zgl.Framebuffer = @fromBackingInt(@intCast(zgl.getInteger(.draw_framebuffer_binding)));
            defer old_framebuffer.bind(.buffer);

            self.framebuffer.bind(.buffer);

            const old_size = graphics.Context.instance.size;
            defer graphics.Context.resize(@intFromFloat(old_size.w), @intFromFloat(old_size.h));

            graphics.Context.resize(@intFromFloat(self.size.w), @intFromFloat(self.size.h));

            try self.spritebatch.render();
        }

        self.frame_counter +%= 1;
        self.total_counter +%= 1;
    }

    pub fn clear(self: *VMData) !void {
        try self.spritebatch.addEntry(&.{
            .texture = .none,
            .verts = .none,
            .shader = self.shader.*,
            .clear = std.mem.zeroes(Color),
        });
    }

    pub fn draw(self: *Self, bnds: *Rect, font: *Font, props: *Window.Data.WindowContents.WindowProps) !void {
        props.close = self.tags.should_close;
        self.tags.title_ptr = &props.info.name;

        if (self.tags.set_title) |title_value| {
            try props.setTitle(title_value);
            allocator.free(title_value);

            self.tags.set_title = null;
        }

        if (self.tags.pos) |target_pos| {
            bnds.x = target_pos.x;
            bnds.y = target_pos.y;

            self.tags.pos = null;
        }

        if (self.tags.size) |target_size| {
            bnds.w = target_size.w;
            bnds.h = target_size.h;

            self.tags.size = null;
        }

        if (self.tags.min_size) |target_min_size| {
            props.size.min = target_min_size;

            self.tags.min_size = null;
        }

        if (self.tags.max_size) |target_max_size| {
            props.size.max = target_max_size;

            self.tags.max_size = null;
        }

        if (self.tags.color) |target_color| {
            props.clear_color = target_color;

            self.tags.color = null;
        }

        self.font = font;

        try SpriteBatch.global.draw(Sprite, &.override(self.texture, .{
            .source = .{ .y = 1, .w = 1, .h = -1 },
            .size = bnds.size(),
        }), self.shader, bnds.location().toVec3());

        self.size = bnds.size();

        self.time += 1.0 / 60.0;
        if (self.time > 1.0) {
            self.fps = @as(f32, @floatFromInt(self.frame_counter)) / self.time;
            self.frame_counter = 0;
            self.time = 0;
        }

        if (self.debug) {
            var y: f32 = 0;

            var val_buf: [64]u8 = undefined;

            {
                const val = try std.mem.print(&val_buf, "BNDS: {}x{}+{}+{}", .{
                    @as(i32, @intFromFloat(bnds.w)),
                    @as(i32, @intFromFloat(bnds.h)),
                    @as(i32, @intFromFloat(bnds.x)),
                    @as(i32, @intFromFloat(bnds.y)),
                });

                try font.draw(.{
                    .text = val,
                    .pos = .{ .x = bnds.x, .y = bnds.y + y },
                });

                y += font.size;
            }

            {
                const val = try std.mem.print(&val_buf, "FRAME: {}", .{self.total_counter});

                try font.draw(.{
                    .text = val,
                    .pos = .{ .x = bnds.x, .y = bnds.y + y },
                });

                y += font.size;
            }

            {
                const val = try std.mem.print(&val_buf, "FPS: {}", .{@as(i32, @intFromFloat(self.fps))});

                try font.draw(.{
                    .text = val,
                    .pos = .{ .x = bnds.x, .y = bnds.y + y },
                });

                y += font.size;
            }
        }
    }

    pub fn key(self: *Self, keycode: wio.Key, _: wio.Modifiers, down: bool) !void {
        if (!down) {
            const len = std.mem.replacementSize(wio.Key, self.input.items, &.{keycode}, &.{});
            _ = std.mem.replace(wio.Key, self.input.items, &.{keycode}, &.{}, self.input.items);
            self.input.shrinkRetainingCapacity(len);

            return;
        }

        try self.input.append(keycode);

        if (keycode == .f10) {
            self.debug = !self.debug;
        }
    }

    pub fn click(self: *Self, _: Size, pos: Vec2, btn: wio.MouseButton, kind: events.input.ClickKind) !void {
        if (kind == .down)
            self.mousebtn = btn
        else if (kind == .up)
            self.mousebtn = null;

        self.mousepos = pos;
    }

    pub fn move(self: *Self, x: f32, y: f32) !void {
        self.mousepos = .{ .x = x, .y = y };
    }

    pub fn deinit(self: *Self) void {
        VMData.used_ids[self.id] = null;

        self.input.deinit();
        self.spritebatch.deinit();
        self.texture.deinit();

        {
            graphics.Context.makeCurrent();
            defer graphics.Context.makeNotCurrent();

            self.framebuffer.delete();
            self.renderbuffer.delete();
            self.arraybuffer.delete();
        }

        allocator.destroy(self);
    }
};

pub fn init() !Window.Data.WindowContents {
    const self = try allocator.create(VMData);

    {
        graphics.Context.makeCurrent();
        defer graphics.Context.makeNotCurrent();

        const texture: zgl.Texture = zgl.genTexture();
        errdefer texture.delete();

        texture.bind(.@"2d");
        texture.parameter(.min_filter, .nearest);
        texture.parameter(.mag_filter, .nearest);

        zgl.textureImage2D(.@"2d", 0, .rgba, DEFAULT_SIZE.w, DEFAULT_SIZE.h, .rgba, .unsigned_byte, null);

        const vab = zgl.genBuffer();
        errdefer vab.delete();

        const rbo = zgl.genRenderbuffer();
        errdefer rbo.delete();

        {
            const old_renderbuffer: zgl.Renderbuffer = @fromBackingInt(@intCast(zgl.getInteger(.renderbuffer_binding)));
            defer old_renderbuffer.bind(.buffer);

            rbo.storage(.buffer, .depth_stencil, DEFAULT_SIZE.w, DEFAULT_SIZE.h);
        }

        const fbo = zgl.genFramebuffer();
        errdefer fbo.delete();

        {
            const old_framebuffer: zgl.Framebuffer = @fromBackingInt(@intCast(zgl.getInteger(.draw_framebuffer_binding)));
            defer old_framebuffer.bind(.buffer);

            fbo.texture2D(.buffer, .color0, .@"2d", texture, 0);
            fbo.renderbuffer(.buffer, .depth_stencil, .buffer, rbo);

            if (zgl.checkFramebufferStatus(.buffer) != .complete)
                return error.OutOfMemory;
        }

        if (VMData.used_ids[VMData.last_id +% 1] != null)
            return error.WindowLimitReached;

        VMData.last_id +%= 1;

        VMData.used_ids[VMData.last_id] = self;

        self.* = .{
            .id = VMData.last_id,
            .shader = ShaderManager.get("base").?,
            .size = DEFAULT_SIZE,
            .spritebatch = .{ .size = &self.texture.size },
            .texture = .{ .size = DEFAULT_SIZE, .tex = texture, .buffer = &.{} },
            .framebuffer = fbo,
            .renderbuffer = rbo,
            .arraybuffer = vab,
        };
    }

    return .init(self, "vm", "VM Window", .white);
}
