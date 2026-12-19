const std = @import("std");

const loaders = @import("../loaders.zig");
const system = @import("../system.zig");
const math = @import("../math.zig");
const util = @import("../util.zig");

const FontManager = util.FontManager;
const Graphics = util.Graphics;
const Shader = util.Shader;
const Font = util.Font;
const allocator = util.allocator;
const log = util.log;

const Config = system.Config;

const Self = @This();

data: union(enum) {
    path: []const u8,
    mem: []const u8,
},
name: []const u8,

pub fn load(self: *const Self) loaders.Loader.LoaderError!void {
    switch (self.data) {
        .path => |p| {
            const path = Config.get(p) orelse p;

            Graphics.lock();
            defer Graphics.unlock();

            const output: Font = try .init(path);
            try FontManager.put(self.name, output);
        },
        .mem => |m| {
            Graphics.lock();
            defer Graphics.unlock();

            const output: Font = try .initMem(m);
            try FontManager.put(self.name, output);
        },
    }
}

pub fn unload(self: *const Self) void {
    // deinit font
    FontManager.remove(self.name);
}

pub fn format(self: Self, writer: anytype) !void {
    try writer.print("font '{s}'", .{self.name});
}
