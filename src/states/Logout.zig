const options = @import("options");
const std = @import("std");
const wio = @import("wio");

const drawers = @import("../drawers.zig");
const loaders = @import("../loaders.zig");
const events = @import("../events.zig");
const system = @import("../system.zig");
const states = @import("../states.zig");
const util = @import("../util.zig");
const math = @import("../math.zig");

const Sprite = drawers.Sprite;
const Wall = drawers.Wall;

const ShaderManager = util.ShaderManager;
const SoundManager = util.SoundManager;
const FontManager = util.FontManager;
const SpriteBatch = util.SpriteBatch;
const Graphics = util.Graphics;
const Shader = util.Shader;
const Audio = util.Audio;
const Font = util.Font;
const allocator = util.allocator;

const Color = math.Color;
const Size = math.Size;
const Vec2 = math.Vec2;
const Vec3 = math.Vec3;

const EventManager = events.EventManager;
const system_events = events.system;

const Unloader = loaders.Unloader;

const Vm = system.Vm;
const files = system.files;

pub var target: enum { quit, bios, update } = .quit;
pub var target_file: []const u8 = "";

const GSLogout = @This();

wallpaper: *Wall,

time: f32 = 0,

pub var unloader: ?Unloader = null;

pub fn setup(self: *GSLogout) !void {
    try SoundManager.get(.static(.logout)).?.play();
    try Vm.Manager.logout();
    self.time = 3;

    if (unloader) |*ul|
        ul.run();

    unloader = null;
}

pub fn deinit(_: *GSLogout) void {}

pub fn draw(self: *GSLogout, size: Size) !void {
    const old_scissor = SpriteBatch.global.scissor;
    defer SpriteBatch.global.scissor = old_scissor;

    const font = FontManager.get(.static(.bios)).?;
    const shader = ShaderManager.get(.static(.base)).?;
    const clear_shader = ShaderManager.get(.static(.clear)).?;

    SpriteBatch.global.scissor = null;

    try SpriteBatch.global.draw(Wall, self.wallpaper, shader, .{});

    const clear_sprite: Sprite = .atlas(.static(.none), .{
        .size = size,
        .source = .{ .w = size.w, .h = size.h },
    });

    try SpriteBatch.global.draw(Sprite, &clear_sprite, clear_shader, .{});

    const text = if (target == .update) "Updating" else "Logging Out";

    const logout_size = font.sizeText(.{
        .text = text,
    });

    const logout_pos = size.toVec2().sub(logout_size.toVec2()).div(2);

    try font.draw(.{
        .text = text,
        .pos = logout_pos,
        .color = .{ .r = 1, .g = 1, .b = 1 },
    });
}

pub fn update(self: *GSLogout, dt: f32) !void {
    self.time -= dt;

    if (self.time < 0) {
        switch (target) {
            .quit => {
                Graphics.queueClose();
            },
            .bios => {
                try events.EventManager.event_state_change.send(.{ .target_state = .disks });
            },
            .update => {
                try files.Folder.recoverDisk(target_file, "recovery.eee", false);
                try events.EventManager.event_state_change.send(.{ .target_state = .disks });

                allocator.free(target_file);
                target_file = "";
            },
        }
    }
}
