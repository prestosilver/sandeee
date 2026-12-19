const std = @import("std");

const loaders = @import("../loaders.zig");

const util = @import("../util.zig");
const system = @import("../system.zig");

const TextureManager = util.TextureManager;
const graphics = util.graphics;
const log = util.log;

const Self = @This();

fullscreen: bool,
real_fullscreen: bool,

pub fn load(self: *const Self) loaders.Loader.LoaderError!void {
    // init texture manager
    TextureManager.instance = .{};

    try graphics.Context.init("SandEEE", .{
        .fullscreen = self.fullscreen,
        .real_fullscreen = self.real_fullscreen,
    });
}

pub fn unload(_: *const Self) void {
    graphics.Context.deinit();
}

pub fn format(_: Self, writer: anytype) !void {
    try writer.print("Graphics context", .{});
}
