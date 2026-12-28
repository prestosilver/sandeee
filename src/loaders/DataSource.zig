pub const DataSource = union(enum) {
    // TODO: make this file wide when thats a thing

    const system = @import("../system.zig");

    const Config = system.Config;
    const files = system.files;

    setting: struct {
        name: []const u8,
        default: []const u8 = "",
    },
    path: []const u8,
    memory: []const u8,

    const Self = @This();

    pub fn getBytes(self: Self) ![]const u8 {
        switch (self) {
            .setting => |setting| {
                const path = Config.get(setting.name) orelse setting.default;

                const root = try files.FolderLink.resolve(.root);
                const file = try root.getFile(path);
                const cont = try file.read(null);

                return cont;
            },
            .path => |path| {
                const root = try files.FolderLink.resolve(.root);
                const file = try root.getFile(path);
                const cont = try file.read(null);

                return cont;
            },
            .memory => |d| return d,
        }
    }

    pub fn format(self: *const Self, writer: anytype) !void {
        switch (self.*) {
            .setting => |setting| try writer.print("setting '{s}'", .{setting.name}),
            .path => |path| try writer.print("'{s}'", .{path}),
            .memory => try writer.print("memory", .{}),
        }
    }
};
