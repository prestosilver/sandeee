const std = @import("std");
const options = @import("options");
const zaudio = @import("zaudio");

const util = @import("../util.zig");
const system = @import("../system.zig");
const sandeee_data = @import("../data.zig");

const no_audio = options.disable_audio;

const log = util.log;

const allocator = util.allocator;

const files = system.files;

const sizes = sandeee_data.sizes;

pub const Error = zaudio.Error;

pub const Audio = @This();

var engine: *zaudio.Engine = undefined;
var muted: bool = false;
var hidden: bool = false;
var system_volume: f32 = 0;

pub const Sound = struct {
    valid: bool = false,
    buffer: *zaudio.AudioBuffer = undefined,
    sound: *zaudio.Sound = undefined,

    pub fn init() Sound {
        return .{};
    }

    pub fn loadMem(self: *Sound, data: []const u8) Error!void {
        if (no_audio) return undefined;

        const buf = try zaudio.AudioBuffer.create(.init(
            .unsigned8,
            1,
            data.len,
            data.ptr,
        ));

        const snd = try engine.createSoundFromDataSource(buf.asDataSourceMut(), .{}, null);
        self.* = .{
            .valid = true,
            .buffer = buf,
            .sound = snd,
        };
    }

    pub fn upload(_: *Sound) !void {}

    const LoadError = Audio.Error || files.FileError;

    pub fn setLooping(self: *Sound, looping: bool) void {
        self.sound.setLooping(looping);
    }

    pub fn setVolume(self: *Sound, volume: f32) void {
        self.sound.setVolume(volume);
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

    try setVolume(0.5);
}

pub fn deinit() void {
    if (no_audio) return;

    engine.destroy();
    zaudio.deinit();
}

pub fn setVolume(volume: f32) Error!void {
    system_volume = volume;
    try updateVolume();
}

pub fn setMuted(mute: bool) Error!void {
    muted = mute;
    try updateVolume();
}

pub fn setHidden(hide: bool) Error!void {
    hidden = hide;
    try updateVolume();
}

fn updateVolume() Error!void {
    if (muted or hidden)
        try engine.setVolume(0.0)
    else
        try engine.setVolume(system_volume);
}
