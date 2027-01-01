const std = @import("std");

const loaders = @import("../loaders.zig");
const util = @import("../util.zig");

const ShaderManager = util.ShaderManager;
const Graphics = util.Graphics;
const Shader = util.Shader;
const log = util.log;

const Self = @This();

name: ShaderManager.Index,
files: [2]Shader.ShaderFile,

pub fn load(self: *const Self) loaders.Loader.LoaderError!void {
    Graphics.lock();
    defer Graphics.unlock();

    const shader = try Shader.init(2, self.files);
    try ShaderManager.put(self.name, shader);
    try Graphics.registerShader(shader);
}

pub fn unload(self: *const Self) void {
    Graphics.lock();
    defer Graphics.unlock();

    // deinit the shader
    ShaderManager.remove(self.name);
}

pub fn format(self: Self, writer: anytype) !void {
    try writer.print("the '{f}' shader", .{self.name});
}
