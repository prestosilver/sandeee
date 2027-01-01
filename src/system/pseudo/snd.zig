const std = @import("std");

const system = @import("../../system.zig");
const drawers = @import("../../drawers.zig");
const windows = @import("../../windows.zig");
const events = @import("../../events.zig");
const states = @import("../../states.zig");
const math = @import("../../math.zig");
const util = @import("../../util.zig");

const Vm = system.Vm;
const files = system.files;

const Rect = math.Rect;
const Vec2 = math.Vec2;
const Vec3 = math.Vec3;
const Color = math.Color;

const VmWindow = windows.Vm;

const EventManager = events.EventManager;
const window_events = events.windows;

const SoundManager = util.SoundManager;
const SpriteBatch = util.SpriteBatch;
const Texture = util.Texture;
const Shader = util.Shader;
const allocator = util.allocator;
const Audio = util.Audio;
const log = util.log;

var sound_idx: u8 = 0;

pub const play = struct {
    pub fn write(data: []const u8, _: ?*Vm) !void {
        if (data.len == 0) return;

        var snd: Audio.Sound = .init();
        try snd.loadMem(data);

        const result = try allocator.alloc(u8, 1);

        result[0] = sound_idx;

        try SoundManager.put(.dynamic(sound_idx), snd);

        sound_idx +%= 1;

        try snd.play();
    }
};
