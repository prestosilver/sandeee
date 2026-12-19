const std = @import("std");

const loaders = @import("../loaders.zig");
const util = @import("../util.zig");
const system = @import("../system.zig");

const config = system.config;

const Texture = util.Texture;
const Shader = util.Shader;

const TextureManager = util.TextureManager;
const graphics = util.graphics;
const log = util.log;

const Self = @This();

name: []const u8,
data: union(enum) {
    path: []const u8,
    data: []const u8,
},

pub fn load(self: *const Self) loaders.Loader.LoaderError!void {
    var loaded_tex = Texture.init();

    switch (self.data) {
        .path => |in_path| {
            const path = config.SettingManager.instance.get(in_path) orelse
                in_path;

            if (loaded_tex.loadFile(path)) {
                try loaded_tex.upload();
            } else |err| {
                log.err("Could not load {s} texture {s}, {s}", .{ self.name, in_path, @errorName(err) });
            }
        },
        .data => |mem| {
            if (loaded_tex.loadMem(mem)) {
                try loaded_tex.upload();
            } else |err| {
                log.err("Could not load {s} texture from memory, {s}", .{ self.name, @errorName(err) });
            }
        },
    }
    try TextureManager.put(self.name, loaded_tex);
}

pub fn unload(self: *const Self) void {
    graphics.Context.makeCurrent();
    defer graphics.Context.makeNotCurrent();

    TextureManager.remove(self.name);
}

pub fn format(self: Self, writer: anytype) !void {
    switch (self.data) {
        .path => {
            try writer.print("texture '{s}'", .{self.name});
        },

        .data => {
            try writer.print("texture '{s}' from memory", .{self.name});
        },
    }
}
