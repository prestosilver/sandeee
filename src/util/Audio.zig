const std = @import("std");
const options = @import("options");
const zaudio = @import("zaudio");

const util = @import("../util.zig");
const sandeee_data = @import("../data.zig");

const no_audio = options.disable_audio;

const log = util.log;

const allocator = util.allocator;

const sizes = sandeee_data.sizes;

pub const Error = zaudio.Error;

pub const Audio = @This();

const background_sound = @embedFile("bg.era");

var engine: *zaudio.Engine = undefined;
var bg: Sound = undefined;
var mute: bool = false;

pub const Sound = struct {
    valid: bool = false,
    buffer: *zaudio.AudioBuffer = undefined,
    sound: *zaudio.Sound = undefined,

    pub fn init(data: []const u8) Error!Sound {
        if (no_audio) return undefined;

        const buf = try zaudio.AudioBuffer.create(.init(
            .unsigned8,
            1,
            data.len,
            data.ptr,
        ));

        const snd = try engine.createSoundFromDataSource(buf.asDataSourceMut(), .{}, null);
        return .{
            .valid = true,
            .buffer = buf,
            .sound = snd,
        };
    }

    pub fn deinit(self: *Sound) void {
        if (no_audio) return;

        self.valid = false;
        self.sound.stop() catch {};
        self.sound.destroy();
        self.buffer.destroy();
    }

    pub fn play(self: *const Sound) Error!void {
        if (no_audio) return;
        if (!self.valid) return;

        try self.sound.start();
    }
};

pub fn init() Error!void {
    if (no_audio) return;

    zaudio.init(allocator);
    errdefer zaudio.deinit();

    var engine_config = zaudio.Engine.Config.init();
    engine_config.channels = 1;
    engine_config.sample_rate = 44100;

    engine = try zaudio.Engine.create(engine_config);
    errdefer engine.destroy();

    bg = try Sound.init(background_sound);
    bg.sound.setLooping(true);
    bg.sound.setVolume(0.25);

    try bg.play();
    try setVolume(0.5);
}

pub fn deinit() void {
    if (no_audio) return;

    bg.sound.stop() catch {};
    bg.deinit();
    engine.destroy();
    zaudio.deinit();
}

pub fn setVolume(volume: f32) Error!void {
    if (!mute)
        try engine.setVolume(volume);
}

pub fn setMuted(muted: bool) Error!void {
    mute = muted;

    try engine.setVolume(if (muted)
        0.0
    else
        0.5);
}
