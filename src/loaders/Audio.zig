const std = @import("std");

const loaders = @import("../loaders.zig");

const util = @import("../util.zig");
const system = @import("../system.zig");

const Audio = util.Audio;
const log = util.log;

const Self = @This();

pub fn load(_: *const Self) loaders.Loader.LoaderError!void {
    try Audio.init();
}

pub fn unload(_: *const Self) void {
    Audio.deinit();
}

pub fn format(_: Self, writer: anytype) !void {
    try writer.writeAll("audio context");
}
