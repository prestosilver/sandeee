const std = @import("std");

const loaders = @import("../loaders.zig");
const system = @import("../system.zig");
const util = @import("../util.zig");
const data = @import("../data.zig");

const Mail = system.Mail;

const log = util.log;

const strings = data.strings;

const Self = @This();

folder: []const u8,

pub fn load(self: *const Self) loaders.Loader.LoaderError!void {
    try Mail.init();

    try Mail.loadFromFolder(self.folder);

    Mail.loadStateFile(strings.EMAIL_DATA_PATH) catch {};
}

pub fn unload(_: *const Self) void {
    // save email data
    Mail.saveStateFile(strings.EMAIL_DATA_PATH) catch |err|
        log.err("Email progress save failed {}", .{err});
    Mail.deinit();
}

pub fn format(self: Self, writer: anytype) !void {
    try writer.print("email folder '{s}'", .{self.folder});
}
