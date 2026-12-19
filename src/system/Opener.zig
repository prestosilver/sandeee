const std = @import("std");

const system = @import("../system.zig");
const drawers = @import("../drawers.zig");
const util = @import("../util.zig");
const sandeee_data = @import("../data.zig");

const Sprite = drawers.Sprite;

const Eln = util.Eln;
const allocator = util.allocator;
const log = util.log;

const files = system.files;

const strings = sandeee_data.strings;

const OpenError = error{
    CommandNotFound,
};

const Opener = @This();

const OpenerEntry = struct {
    cmd: []const u8,
    icon: ?[]const u8,
};

var types: std.StringHashMap(OpenerEntry) = .init(allocator);

pub fn init() !void {
    const root = try files.FolderLink.resolve(.root);
    const file = try root.getFile("/conf/opener.cfg");

    const file_cont = try file.read(null);
    var lines = std.mem.splitScalar(u8, file_cont, '\n');

    while (lines.next()) |line| {
        const space_idx = std.mem.indexOf(u8, line, " ") orelse continue;
        const line_ext = line[0..space_idx];

        try types.put(line_ext, .{
            .cmd = line[space_idx + 1 ..],
            .icon = null,
        });
    }
}

pub fn openFile(path: []const u8) ![]const u8 {
    var back = std.mem.splitBackwardsScalar(u8, path, '.');
    const ext = back.first();

    return if (types.get(ext)) |runs|
        runs.cmd
    else blk: {
        log.warn("No opener for extension '{s}'", .{ext});

        break :blk error.InvalidFileType;
    };
}

pub fn getIcon(path: []const u8) ?[]const u8 {
    var back = std.mem.splitBackwardsScalar(u8, path, '.');
    const ext = back.first();

    return if (types.get(ext)) |runs|
        runs.icon
    else
        null;
}

pub fn deinit() void {
    types.clearAndFree();
}
