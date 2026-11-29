const builtin = @import("builtin");
const options = @import("options");
const std = @import("std");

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
const Texture = util.Texture;
const Shader = util.Shader;
const Font = util.Font;
const allocator = util.allocator;
const graphics = util.graphics;
const storage = util.storage;
const audio = util.audio;
const log = util.log;

const Shell = system.Shell;
const config = system.config;
const mail = system.mail;
const pseudo = system.pseudo;

const Loader = loaders.Loader;

const EventManager = events.EventManager;
const system_events = events.system;

const LogoutState = states.Logout;

const strings = data.strings;

const GSLoading = @This();

const TEXTURE_NAMES = [_][2][]const u8{
    .{ "window_frame_path", "win" },
    .{ "wallpaper_path", "wall" },
    .{ "bar_texture_path", "bar" },
    .{ "ui_texture_path", "ui" },
    .{ "icons_texture_path", "icons" },
    .{ "bigicons_texture_path", "big_icons" },
    .{ "cursor_texture_path", "cursor" },
    .{ "bar_logo_path", "barlogo" },
    .{ "email_logo_path", "email-logo" },
};
const LOAD_WAIT = if (builtin.mode == .debug) 0.0 else 1.0;
const FADE_STEPS = 23;

const mail_path: []const u8 = strings.MAIL_PATH;
const login_sound_path: []const u8 = "login_sound_path";
const logout_sound_path: []const u8 = "logout_sound_path";
const message_sound_path: []const u8 = "message_sound_path";
const settings_path: []const u8 = strings.SETTINGS_PATH;
const font_path: []const u8 = "system_font";

pub var no_load_thread: bool = false;

wait: f32 = LOAD_WAIT,
load_progress: f32 = 0,
login_sound: audio.Sound = undefined,
load_done: std.atomic.Value(bool) = undefined,
anim_done: std.atomic.Value(bool) = undefined,
load_error: ?[]const u8 = null,
logout_sound: *audio.Sound,
message_sound: *audio.Sound,

face: *Font,

logo_sprite: Sprite,
load_sprite: Sprite,
disk: *?[]u8,

loading_thread: ?std.Thread = null,

fn loadThread(in_self: *GSLoading, load_error: *?[]const u8) void {
    defer in_self.load_done.store(true, .release);

    return struct {
        fn load(self: *GSLoading) !void {
            var loader: Loader = try .init(loaders.Group{
                .name = "game data",
            });

            // files
            var files: Loader = try .init(loaders.Files{
                .disk = self.disk.*.?,
            });

            // settings
            var settings: Loader = try .init(loaders.Settings{
                .path = settings_path,
            });

            try settings.require(&files);

            try loader.require(&files);
            try loader.require(&settings);

            var textures: Loader = try .init(loaders.Group{
                .name = "Textures",
            });

            var texture_loaders: [TEXTURE_NAMES.len]Loader = undefined;
            inline for (TEXTURE_NAMES, 0..) |texture_entry, i| {
                texture_loaders[i] = try .init(loaders.Texture{
                    .name = texture_entry[1],
                    .data = .{ .path = texture_entry[0] },
                });

                try textures.require(&texture_loaders[i]);
            }

            try textures.require(&settings);
            try loader.require(&textures);

            var face: Loader = try .init(loaders.Font{
                .data = .{
                    .path = font_path,
                },
                .output = self.face,
                .name = "ui",
            });

            try face.require(&settings);
            try loader.require(&face);

            //// sounds
            var sounds: Loader = try .init(loaders.Group{
                .name = "Sounds",
            });

            var login_sound_load: Loader = try .init(loaders.Sound{
                .data = .{ .path = login_sound_path },
                .output = &self.login_sound,
            });

            try sounds.require(&login_sound_load);

            var logout_sound_load: Loader = try .init(loaders.Sound{
                .data = .{ .path = logout_sound_path },
                .output = self.logout_sound,
            });

            try logout_sound_load.require(&settings);
            try sounds.require(&logout_sound_load);

            var message_sound_load: Loader = try .init(loaders.Sound{
                .data = .{ .path = message_sound_path },
                .output = self.message_sound,
            });

            try sounds.require(&message_sound_load);

            try sounds.require(&settings);
            try loader.require(&sounds);

            //// mail
            if (options.enable_email) {
                var email: Loader = try .init(loaders.Mail{
                    .folder = mail_path,
                });

                try email.require(&settings);
                try loader.require(&email);
            }

            LogoutState.unloader = try loader.load(&self.load_progress, 0.0, 1.0);
        }
    }.load(in_self) catch |err| {
        log.err("Loading error {s}", .{@errorName(err)});
        load_error.* = @errorName(err);
        @panic(@errorName(err));
    };
}

pub fn setup(self: *GSLoading) !void {
    self.anim_done = .init(false);
    self.load_done = .init(false);

    self.wait = LOAD_WAIT;

    self.load_progress = 0;

    if (no_load_thread) {
        loadThread(self, &self.load_error);
    } else {
        self.loading_thread = try std.Thread.spawn(.{}, GSLoading.loadThread, .{ self, &self.load_error });
    }

    windows.email.notif = .atlas("icons", .{
        .source = .{ .x = 0.0 / 8.0, .y = 1.0 / 8.0, .w = 1.0 / 8.0, .h = 1.0 / 8.0 },
        .size = .{},
    });
}

pub fn deinit(self: *GSLoading) void {
    if (self.loading_thread) |thread|
        thread.join();

    self.loading_thread = null;
    self.load_sprite.data.size.w = 0;
}

pub fn update(self: *GSLoading, dt: f32) !void {
    if (!self.load_done.load(.acquire) and !self.anim_done.load(.acquire))
        return;

    self.wait -= dt;

    if (self.wait > 0) return;

    try events.EventManager.event_state_change.send(.{ .target_state = .windowed });

    // play login sound
    try self.login_sound.play();
}

pub fn draw(self: *GSLoading, size: Size) !void {
    const logo_offset = size.toVec2().sub(self.logo_sprite.data.size.toVec2()).div(2);

    const fade_time = LOAD_WAIT * 0.75;
    const round_fade: f32 = @round(std.math.clamp(self.wait / fade_time, 0, 1) * FADE_STEPS);
    const fade: f32 = round_fade / FADE_STEPS;

    const shader = ShaderManager.get("base").?;

    // draw the logo
    self.logo_sprite.data.color.a = fade;
    try SpriteBatch.global.draw(Sprite, &self.logo_sprite, shader, .{ .x = logo_offset.x, .y = logo_offset.y });

    // progress bar
    self.load_sprite.data.color.a = fade;
    self.load_sprite.data.size.w = (self.load_progress * 320 * 0.5 + self.load_sprite.data.size.w * 0.5);
    self.load_sprite.data.source.w = self.load_sprite.data.size.w / self.load_sprite.data.size.h;
    try SpriteBatch.global.draw(Sprite, &self.load_sprite, shader, .{ .x = logo_offset.x, .y = logo_offset.y + 100 });

    if (self.load_sprite.data.size.w > 319)
        self.load_done.store(true, .release);
}
