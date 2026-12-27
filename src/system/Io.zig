const std = @import("std");

pub fn sysRead(path: []const u8) ![]const u8 {
    _ = path;

    return error.Unimplemented;
}

pub fn sysWrite(path: []const u8, data: []const u8) !void {
    _ = path;
    _ = data;

    return error.Unimplemented;
}
