const std = @import("std");
const builtin = @import("builtin");

const system = @import("../system.zig");

const events = @import("../events.zig");
const util = @import("../util.zig");
const sandeee_data = @import("../data.zig");

const allocator = util.allocator;
const log = util.log;

const files = system.files;

const EventManager = events.EventManager;
const system_events = events.system;

const strings = sandeee_data.strings;

const Config = @This();

pub var settings: std.StringHashMap([]u8) = .init(allocator);

pub fn init() void {
    settings.clearAndFree();
}

pub fn set(setting: []const u8, value: []const u8) !void {
    if (settings.fetchRemove(setting)) |val| {
        allocator.free(val.key);
        allocator.free(val.value);
    }

    try settings.put(try allocator.dupe(u8, setting), try allocator.dupe(u8, value));

    try events.EventManager.event_setting_set.send(.{
        .setting = setting,
        .value = value,
    });
}

pub fn get(setting: []const u8) ?[]const u8 {
    return settings.get(setting);
}

pub fn setBool(setting: []const u8, value: bool) !void {
    return Config.set(setting, if (value) "yes" else "no");
}

pub fn getBool(setting: []const u8) ?bool {
    if (Config.get(setting)) |val|
        return std.ascii.eqlIgnoreCase(val, "yes")
    else
        return null;
}

pub fn getFloat(setting: []const u8) ?f32 {
    if (Config.get(setting)) |val|
        return std.fmt.parseFloat(f32, val) catch null
    else
        return null;
}

pub fn getInt(setting: []const u8) ?i64 {
    if (get(setting)) |val|
        return std.fmt.parseInt(i64, val, 0) catch null
    else
        return null;
}

pub fn save() !void {
    if (builtin.is_test) return;

    var iter = settings.keyIterator();
    var out: std.array_list.Managed(u8) = .init(allocator);
    defer out.deinit();

    while (iter.next()) |entry| {
        try out.appendSlice(entry.*);
        try out.appendSlice(" = \"");
        try out.appendSlice(settings.get(entry.*) orelse "");
        try out.appendSlice("\"\n");
    }

    const root = try files.FolderLink.resolve(.root);
    try root.writeFile(strings.SETTINGS_PATH, out.items, null);
}

pub fn deinit() void {
    save() catch |err|
        log.err("Failed to save settings {}", .{err});

    var iter = settings.iterator();

    while (iter.next()) |*entry| {
        allocator.free(entry.value_ptr.*);
        allocator.free(entry.key_ptr.*);
    }

    settings.clearAndFree();
}

test "Setting overwrite" {
    defer Config.deinit();

    try set("a", "fdsa");
    try std.testing.expectEqualStrings(Config.get("a") orelse return error.ExpectedSome, "fdsa");

    try set("b", "joe");
    try std.testing.expectEqualStrings(Config.get("b") orelse return error.ExpectedSome, "joe");

    try set("a", "joe");
    try std.testing.expectEqualStrings(Config.get("a") orelse return error.ExpectedSome, "joe");
}
