const builtin = @import("builtin");
const options = @import("options");
const std = @import("std");
const wio = @import("wio");

const drawers = @import("../drawers.zig");
const windows = @import("../windows.zig");
const loaders = @import("../loaders.zig");
const system = @import("../system.zig");
const events = @import("../events.zig");
const states = @import("../states.zig");
const math = @import("../math.zig");
const util = @import("../util.zig");
const data = @import("../data.zig");

const Color = math.Color;
const Size = math.Size;
const Rect = math.Rect;
const Vec2 = math.Vec2;
const Vec3 = math.Vec3;

const Sprite = drawers.Sprite;

const ShaderManager = util.ShaderManager;
const SpriteBatch = util.SpriteBatch;
const Shader = util.Shader;
const Font = util.Font;
const allocator = util.allocator;
const graphics = util.graphics;
const storage = util.storage;
const audio = util.audio;

const files = system.files;

const GSCrash = @This();

message: *[]const u8,
face: *Font,

prev_state: *u8,

sad_sprite: Sprite,

pub fn setup(_: *GSCrash) !void {
    files.write();
    graphics.Context.instance.color = .mix(.red, .black, 0.5);
}

pub fn deinit(_: *GSCrash) void {}

pub fn draw(self: *GSCrash, size: Size) !void {
    SpriteBatch.global.scissor = null;

    if (ShaderManager.get("base")) |shader|
        try SpriteBatch.global.draw(Sprite, &self.sad_sprite, shader, .{ .x = 100, .y = 100 });

    try self.face.draw(.{
        .text = "ERROR:",
        .pos = .{ .x = 300, .y = 100 },
        .color = .white,
        .wrap = size.w - 400,
        .scale = 0.5,
    });
    try self.face.draw(.{
        .text = self.message.*,
        .pos = .{ .x = 300, .y = 100 + self.face.size * 0.5 },
        .color = .white,
        .wrap = size.w - 400,
        .scale = 0.5,
    });

    const offset = self.face.sizeText(.{
        .text = self.message.*,
        .wrap = size.w - 400,
        .scale = 0.5,
    }).h;

    var state_buf: [32]u8 = undefined;
    const state_text = try std.mem.print(&state_buf, "State: {}", .{self.prev_state.*});

    try self.face.draw(.{
        .text = state_text,
        .pos = .{ .x = 300, .y = 100 + self.face.size * 1 + offset },
        .color = .white,
        .wrap = size.w - 400,
        .scale = 0.5,
    });

    try self.face.draw(.{
        .text = "\nIF YOU SEE THIS CRASH YOUR FILES WERE SAVED :)",
        .pos = .{ .x = 300, .y = 100 + self.face.size * 3 + offset },
        .color = .white,
        .wrap = size.w - 400,
        .scale = 0.5,
    });
}

pub fn keypress(_: *GSCrash, key: wio.Key, _: wio.Modifiers, down: bool) !void {
    if (down and key == .escape) {} //TODO: glfw.setWindowShouldClose(graphics.Context.instance.window, true);
}
