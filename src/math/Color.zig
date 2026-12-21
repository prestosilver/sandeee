const std = @import("std");

const Color = @This();

r: f32,
g: f32,
b: f32,
a: f32 = 1,

pub const black: Color = .{ .r = 0.0, .g = 0.0, .b = 0.0 };
pub const white: Color = .{ .r = 1.0, .g = 1.0, .b = 1.0 };
pub const red: Color = .{ .r = 1.0, .g = 0.0, .b = 0.0 };
pub const yellow: Color = .{ .r = 1.0, .g = 1.0, .b = 0.0 };
pub const green: Color = .{ .r = 0.0, .g = 1.0, .b = 0.0 };
pub const cyan: Color = .{ .r = 0.0, .g = 1.0, .b = 1.0 };
pub const blue: Color = .{ .r = 0.0, .g = 0.0, .b = 1.0 };
pub const magenta: Color = .{ .r = 1.0, .g = 0.0, .b = 1.0 };

pub fn withAlpha(self: Color, a: f32) Color {
    return .{
        .r = self.r,
        .g = self.g,
        .b = self.b,
        .a = a,
    };
}

pub fn gray(pc: f32) Color {
    return .{ .r = pc, .g = pc, .b = pc };
}

pub fn mix(a: Color, b: Color, pc: f32) Color {
    return .{
        .r = a.r + (b.r - a.r) * pc,
        .g = a.g + (b.g - a.g) * pc,
        .b = a.b + (b.b - a.b) * pc,
        .a = a.a + (b.a - a.a) * pc,
    };
}

pub fn parseColor(color: [6]u8) !Color {
    const hex = try std.fmt.parseInt(u24, &color, 16);

    return .{
        .r = @as(f32, @floatFromInt((hex >> 16) & 255)) / 255,
        .g = @as(f32, @floatFromInt((hex >> 8) & 255)) / 255,
        .b = @as(f32, @floatFromInt((hex >> 0) & 255)) / 255,
        .a = 1,
    };
}

pub fn contrast(c: Color) Color {
    const gamma = 2.2;
    const luma = 0.2126 * std.math.pow(f32, c.r, gamma) + 0.7152 * std.math.pow(f32, c.g, gamma) + 0.0722 * std.math.pow(f32, c.b, gamma);

    if (luma > std.math.pow(f32, 0.5, gamma)) {
        return .black;
    } else {
        return .white;
    }
}

pub fn fromCfg(value: anytype) Color {
    if (@TypeOf(value) == @EnumLiteral())
        return @field(Color, @tagName(value));

    if (@TypeOf(value) == comptime_float)
        return .gray(value);

    return .{
        .r = value.r,
        .g = value.g,
        .b = value.b,
        .a = if (@hasField(@TypeOf(value), "a"))
            value.a
        else
            1.0,
    };
}
