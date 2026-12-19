const std = @import("std");

const loaders = @import("../loaders.zig");

const util = @import("../util.zig");
const system = @import("../system.zig");

const audio = util.audio;
const log = util.log;

const Self = @This();

pub fn load(_: *const Self) loaders.Loader.LoaderError!void {
    try audio.Context.init();
}

pub fn unload(_: *const Self) void {
    audio.Context.deinit();
}

pub fn format(_: Self, writer: anytype) !void {
    try writer.writeAll("audio context");
}
