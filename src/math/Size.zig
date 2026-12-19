const math = @import("../math.zig");

const Vec2 = math.Vec2;

const Size = @This();

w: f32 = 0.0,
h: f32 = 0.0,

pub fn toVec2(self: Size) Vec2 {
    return .{
        .x = self.w,
        .y = self.h,
    };
}

pub fn fromCfg(value: anytype) Size {
    return .{
        .w = if (@hasField(@TypeOf(value), "w"))
            if (@TypeOf(value.w) == @EnumLiteral())
                @field(Size, @tagName(value.w))
            else
                value.w
        else
            wrap,
        .h = if (@hasField(@TypeOf(value), "h"))
            if (@TypeOf(value.h) == @EnumLiteral())
                @field(Size, @tagName(value.h))
            else
                value.h
        else
            wrap,
    };
}

pub const zero: Size = .{ .w = 0, .h = 0 };
pub const wrap: f32 = -1;
pub const fill: f32 = -2;

pub fn div(a: Size, b: f32) Size {
    return .{
        .w = a.w / b,
        .h = a.h / b,
    };
}

pub fn mul(a: Size, b: f32) Size {
    return .{
        .w = a.w * b,
        .h = a.h * b,
    };
}

pub fn add(a: Size, b: Size) Size {
    return .{
        .w = a.w + b.w,
        .h = a.h + b.h,
    };
}

pub fn sub(a: Size, b: Size) Size {
    return .{
        .w = a.w - b.w,
        .h = a.h - b.h,
    };
}

pub fn format(self: Size, writer: anytype) !void {
    try writer.print("{}x{}", .{ self.w, self.h });
}
