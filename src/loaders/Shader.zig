const std = @import("std");

const loaders = @import("../loaders.zig");
const util = @import("../util.zig");

const ShaderManager = util.ShaderManager;
const Shader = util.Shader;
const graphics = util.graphics;
const log = util.log;

const Self = @This();

files: [2]Shader.ShaderFile,
name: []const u8,

pub fn load(self: *const Self) loaders.Loader.LoaderError!void {
    graphics.Context.makeCurrent();
    defer graphics.Context.makeNotCurrent();

    const shader = try Shader.init(2, self.files);
    try ShaderManager.put(self.name, shader);
    try graphics.Context.regShader(shader);
}

pub fn unload(self: *const Self) void {
    graphics.Context.makeCurrent();
    defer graphics.Context.makeNotCurrent();

    // deinit the shader
    ShaderManager.remove(self.name);
}

pub fn format(self: Self, writer: anytype) !void {
    try writer.print("the '{s}' shader", .{self.name});
}
