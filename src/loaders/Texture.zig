const std = @import("std");

const loaders = @import("../loaders.zig");
const util = @import("../util.zig");
const system = @import("../system.zig");

const Config = system.Config;

const DataSource = loaders.DataSource;

const Texture = util.Texture;
const Shader = util.Shader;

const TextureManager = util.TextureManager;
const Graphics = util.Graphics;
const log = util.log;

const Self = @This();

name: TextureManager.Index,
data: DataSource,

pub fn load(self: *const Self) loaders.Loader.LoaderError!void {
    TextureManager.load(self.name, self.data) catch |err| {
        std.log.err("failed to load {f}, {s}", .{ self, @errorName(err) });
    };
}

pub fn unload(self: *const Self) void {
    TextureManager.remove(self.name);
}

pub fn format(self: Self, writer: anytype) !void {
    try writer.print("texture '{f}' from {f}", .{ self.name, self.data });
}
