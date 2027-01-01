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

const TextureManager = util.TextureManager;
const ShaderManager = util.ShaderManager;
const SoundManager = util.SoundManager;
const FontManager = util.FontManager;
const SpriteBatch = util.SpriteBatch;
const Texture = util.Texture;
const Shader = util.Shader;
const Audio = util.Audio;
const Font = util.Font;
const allocator = util.allocator;
const graphics = util.graphics;
const storage = util.storage;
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

const TEXTURE_NAMES = [_](struct { setting: []const u8, name: TextureManager.Index }){
    .{ .setting = "window_frame_path", .name = .static(.window) },
    .{ .setting = "wallpaper_path", .name = .static(.wallpaper) },
    .{ .setting = "bar_texture_path", .name = .static(.bar) },
    .{ .setting = "ui_texture_path", .name = .static(.ui) },
    .{ .setting = "icons_texture_path", .name = .static(.icons) },
    .{ .setting = "bigicons_texture_path", .name = .static(.big_icons) },
    .{ .setting = "cursor_texture_path", .name = .static(.cursor) },
    .{ .setting = "bar_logo_path", .name = .static(.bar_logo) },
    .{ .setting = "email_logo_path", .name = .static(.email_logo) },
};
const LOAD_WAIT = if (builtin.mode == .debug) 0.0 else 1.0;
const FADE_STEPS = 23;

const mail_path: []const u8 = strings.MAIL_PATH;
const settings_path: []const u8 = strings.SETTINGS_PATH;
const font_path: []const u8 = "system_font";

pub var no_load_thread: bool = false;

wait: f32 = LOAD_WAIT,
load_progress: f32 = 0,
load_done: std.atomic.Value(bool) = undefined,
anim_done: std.atomic.Value(bool) = undefined,
load_error: ?[]const u8 = null,

logo_sprite: Sprite,
load_sprite: Sprite,
disk: *?[]u8,

loading_thread: ?std.Thread = null,

fn loadThread(in_self: *GSLoading, load_error: *?[]const u8) void {
    defer in_self.load_done.store(true, .release);

    return struct {
        fn load(self: *GSLoading) !void {
            // files
            var files: Loader = try .init(loaders.Files{
                .disk = self.disk.*.?,
            });

            // settings
            var settings: Loader = try .init(loaders.Settings{
                .path = settings_path,
            });
            try settings.require(&files);

            var textures: Loader = try .init(loaders.Group{
                .name = "Textures",
            });

            var texture_loaders: [TEXTURE_NAMES.len]Loader = undefined;
            inline for (TEXTURE_NAMES, 0..) |texture_entry, i| {
                texture_loaders[i] = try .init(loaders.Texture{
                    .name = texture_entry.name,
                    .data = .{ .setting = .{ .name = texture_entry.setting } },
                });

                try textures.require(&texture_loaders[i]);
                try texture_loaders[i].require(&settings);
            }

            var main_font_load: Loader = try .init(loaders.Font{
                .data = .{ .path = font_path },
                .name = .static(.main),
            });
            try main_font_load.require(&settings);

            var fonts: Loader = try .init(loaders.Group{ .name = "Sounds" });
            try fonts.require(&main_font_load);

            //// sounds

            var login_sound_load: Loader = try .init(loaders.Sound{
                .data = .{ .setting = .{ .name = "login_sound_path" } },
                .name = .static(.login),
            });
            try login_sound_load.require(&settings);

            var logout_sound_load: Loader = try .init(loaders.Sound{
                .data = .{ .setting = .{ .name = "logout_sound_path" } },
                .name = .static(.logout),
            });
            try logout_sound_load.require(&settings);

            var message_sound_load: Loader = try .init(loaders.Sound{
                .data = .{ .setting = .{ .name = "message_sound_path" } },
                .name = .static(.message),
            });
            try message_sound_load.require(&settings);

            var sounds: Loader = try .init(loaders.Group{ .name = "Sounds" });
            try sounds.require(&login_sound_load);
            try sounds.require(&logout_sound_load);
            try sounds.require(&message_sound_load);

            var loader: Loader = try .init(loaders.Group{ .name = "game data" });
            try loader.require(&fonts);
            try loader.require(&files);
            try loader.require(&settings);
            try loader.require(&textures);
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

    windows.email.notif = .atlas(.static(.icons), .{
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
    try SoundManager.get(.static(.login)).?.play();
}

pub fn draw(self: *GSLoading, size: Size) !void {
    const logo_offset = size.toVec2().sub(self.logo_sprite.data.size.toVec2()).div(2);

    const fade_time = LOAD_WAIT * 0.75;
    const round_fade: f32 = @round(std.math.clamp(self.wait / fade_time, 0, 1) * FADE_STEPS);
    const fade: f32 = round_fade / FADE_STEPS;

    const shader = ShaderManager.get(.static(.base)).?;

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
