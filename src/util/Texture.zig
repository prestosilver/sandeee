const std = @import("std");
const zgl = @import("zgl");

const util = @import("../util.zig");

const system = @import("../system.zig");
const math = @import("../math.zig");

const Rect = math.Rect;
const Vec2 = math.Vec2;
const Mat4 = math.Mat4;
const Size = math.Size;
const Color = math.Color;

const graphics = util.graphics;
const allocator = util.allocator;
const log = util.log;

const files = system.files;

const Texture = @This();

tex: zgl.Texture = .invalid,
size: Size,
old_size: Size = .{},
buffer: [][4]u8,

pub fn deinit(self: *const Texture) void {
    allocator.free(self.buffer);
    self.tex.delete();
}

pub inline fn setPixel(self: *const Texture, x: i32, y: i32, color: [4]u8) void {
    if (x >= @as(i32, @intFromFloat(self.size.w)) or y >= @as(i32, @intFromFloat(self.size.h))) return;

    const idx: usize = @intCast(x + @as(i32, @intFromFloat(self.size.h)) * y);

    self.buffer[idx] = color;
}

pub fn upload(self: *Texture) !void {
    graphics.Context.makeCurrent();
    defer graphics.Context.makeNotCurrent();

    if (self.tex == .invalid) {
        self.tex = zgl.genTexture();
        self.tex.bind(.@"2d");
        self.tex.parameter(.min_filter, .nearest);
        self.tex.parameter(.mag_filter, .nearest);
    } else {
        self.tex.bind(.@"2d");
    }

    if (self.size.w == 0 or self.size.h == 0) return;

    if (self.size.w == self.old_size.w and
        self.size.h == self.old_size.h)
    {
        self.tex.subImage2D(0, 0, 0, @intFromFloat(self.size.w), @intFromFloat(self.size.h), .rgba, .unsigned_byte, @ptrCast(self.buffer));
    } else {
        zgl.textureImage2D(.@"2d", 0, .rgba, @intFromFloat(self.size.w), @intFromFloat(self.size.h), .rgba, .unsigned_byte, @ptrCast(self.buffer));
        self.old_size = self.size;
    }
}

pub fn init() Texture {
    return .{
        .buffer = &.{},
        .size = .{ .w = 0, .h = 0 },
    };
}

pub fn resize(self: *Texture, size: Size) !void {
    self.buffer = try allocator.realloc(self.buffer, @intFromFloat(size.w * size.h));
    self.size = size;
}

pub fn loadMem(self: *Texture, mem: []const u8) !void {
    const width = @as(c_int, @intCast(mem[4])) + @as(c_int, @intCast(mem[5])) * 256;
    const height = @as(c_int, @intCast(mem[6])) + @as(c_int, @intCast(mem[7])) * 256;

    if (mem.len / 4 - 2 != width * height) {
        log.err("New texture expected size {} got {}", .{ width * height, mem.len / 4 - 2 });

        return error.WrongSize;
    }

    try self.resize(.{
        .w = @floatFromInt(width),
        .h = @floatFromInt(height),
    });

    @memcpy(std.mem.sliceAsBytes(self.buffer), mem[8..]);
}

pub fn loadFile(self: *Texture, file: []const u8) !void {
    const root = try files.FolderLink.resolve(.root);
    const image = try root.getFile(file);
    const cont = try image.read(null);

    return self.loadMem(cont);
}

pub const imageError = error{
    WrongSize,
    NotFound,
};

const errorImage = @embedFile("error.eia");
