const std = @import("std");

const system = @import("../system.zig");
const util = @import("../util.zig");

const Opener = system.Opener;
const config = system.config;
const files = system.files;

const log = util.log;

pub fn ResourceManager(comptime RM: type) type {
    return struct {
        const Self = @This();

        pub fn load(_: *const Self) !void {}

        pub fn unload(_: *const Self) void {
            RM.deinit();
        }

        pub fn format(_: Self, writer: anytype) !void {
            try writer.print("{s} manager", .{RM.T_NAME});
        }
    };
}
