const std = @import("std");
const builtin = @import("builtin");

const system = @import("../../system.zig");
const util = @import("../../util.zig");
const windows = @import("../../windows.zig");
const drawers = @import("../../drawers.zig");
const events = @import("../../events.zig");
const math = @import("../../math.zig");
const sandeee_data = @import("../../data.zig");

const Window = drawers.Window;

const Rect = math.Rect;

const Shell = system.Shell;
const files = system.files;

const window_events = events.windows;

const strings = sandeee_data.strings;

const allocator = util.allocator;

pub const GUI = false;
pub const NAME = "help";
pub const DESCRIPTION = "Prints a help message";
pub const HELP = "help [:help]";

pub fn addHelp(data: *std.ArrayList(u8), comptime help_data: anytype) !void {
    inline for (help_data) |help_group| {
        try data.print(allocator,
            \\
            \\{s}
            \\{s}
            \\
        , .{ help_group.name, @as([help_group.name.len]u8, @splat('-')) });

        inline for (help_group.cmds) |command|
            try data.print(allocator,
                \\{s} - {s}
                \\
            , .{ command.@"1".name, command.@"1".desc });
    }
}

pub fn help(shell: *Shell, _: *Shell.Params) !Shell.Result {
    var data: std.ArrayList(u8) = .empty;
    defer data.deinit(allocator);

    try data.print(allocator, &strings.unescapeEEEch(
        \\Sh%E%E%Ell Help:
        \\=============
    ), .{});

    if (shell.headless or builtin.is_test)
        try addHelp(&data, Shell.headless_help_data)
    else
        try addHelp(&data, Shell.help_data);

    return .{
        .data = try data.toOwnedSlice(allocator),
    };
}
