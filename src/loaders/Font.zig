const std = @import("std");

const loaders = @import("../loaders.zig");
const system = @import("../system.zig");
const math = @import("../math.zig");
const util = @import("../util.zig");

const Shader = util.Shader;
const Font = util.Font;
const allocator = util.allocator;
const graphics = util.graphics;
const log = util.log;

const config = system.config;

const Self = @This();

data: union(enum) {
    path: []const u8,
    mem: []const u8,
},
output: *Font,
name: []const u8,

pub fn load(self: *const Self) loaders.Loader.LoaderError!void {
    switch (self.data) {
        .path => |p| {
            const path = config.SettingManager.instance.get(p) orelse p;

            graphics.Context.makeCurrent();
            defer graphics.Context.makeNotCurrent();

            self.output.* = try .init(path);
        },
        .mem => |m| {
            graphics.Context.makeCurrent();
            defer graphics.Context.makeNotCurrent();

            self.output.* = try .initMem(m);
        },
    }
}

pub fn unload(self: *const Self) void {
    // deinit font
    self.output.deinit();
}

pub fn format(self: Self, writer: anytype) !void {
    try writer.print("font '{s}'", .{self.name});
}
