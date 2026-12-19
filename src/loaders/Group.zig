const std = @import("std");
const builtin = @import("builtin");

const loaders = @import("../loaders.zig");
const util = @import("../util.zig");

const Self = @This();

sleep: std.Io.Duration = if (builtin.mode == .debug)
    .fromMilliseconds(0)
else
    .fromMilliseconds(100),
name: []const u8,

pub fn load(self: *const Self) loaders.Loader.LoaderError!void {
    try std.Io.sleep(util.io, self.sleep, .awake);
}

pub fn unload(_: *const Self) void {}

pub fn format(self: Self, writer: anytype) !void {
    try writer.print("{s}", .{self.name});
}
