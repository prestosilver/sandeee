const std = @import("std");

const loaders = @import("../loaders.zig");
const util = @import("../util.zig");
const system = @import("../system.zig");

const DataSource = loaders.DataSource;

const SoundManager = util.SoundManager;
const Audio = util.Audio;
const allocator = util.allocator;
const log = util.log;

const Config = system.Config;
const files = system.files;

name: SoundManager.Index,
data: DataSource,

const Self = @This();

pub fn load(self: *const Self) loaders.Loader.LoaderError!void {
    SoundManager.load(self.name, self.data) catch |err| {
        std.log.err("failed to load {f}, {s}", .{ self, @errorName(err) });
    };
}

pub fn unload(self: *const Self) void {
    SoundManager.remove(self.name);
}

pub fn format(self: Self, writer: anytype) !void {
    try writer.print("sound '{f}' from {f}", .{ self.name, self.data });
}
