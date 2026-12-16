const std = @import("std");
const wio = @import("wio");

const math = @import("../math.zig");
const system = @import("../system.zig");
const events = @import("../events.zig");
const util = @import("../util.zig");
const sandeee_data = @import("../data.zig");

const strings = sandeee_data.strings;

const Vec2 = math.Vec2;

const EventManager = events.EventManager;

const graphics = util.graphics;
const allocator = util.allocator;

pub fn processEvent(event: wio.Event) !void {
    const action_time: f32 = 0.0;
    const time_diff: f32 = 0.0; //TODO: action_time - last_mouse_release_time;

    switch (event) {
        .key_press => |keys| try EventManager.event_key_down.send(.{ .key = keys.logical, .mods = global_mods }),
        .key_release => |keys| try EventManager.event_key_up.send(.{ .key = keys.logical, .mods = global_mods }),
        .key_repeat => |keys| try EventManager.event_key_down.send(.{ .key = keys.logical, .mods = global_mods }),
        .modifiers => |mods| global_mods = mods,
        .mouse => |pos| {
            mouse_pos = .{ .x = @floatFromInt(pos.x), .y = @floatFromInt(pos.y) };

            mouse_pos.x = std.math.clamp(mouse_pos.x, 0, graphics.Context.instance.size.w);
            mouse_pos.y = std.math.clamp(mouse_pos.y, 0, graphics.Context.instance.size.h);

            try EventManager.event_mouse_move.send(.{ .pos = mouse_pos });
        },
        .char => |codepoint| try EventManager.event_key_char.send(.{ .codepoint = codepoint, .mods = global_mods }),
        .mouse_press => |btn| {
            try EventManager.event_mouse_click.send(.{ .btn = btn, .kind = .down });

            if (time_diff < 0.1 and
                mouse_pos.distSq(last_mouse_release_pos) < 100 and
                is_single_click)
            {
                try EventManager.event_mouse_click.send(.{ .btn = btn, .kind = .double });
                is_single_click = false;
            } else {
                try EventManager.event_mouse_click.send(.{ .btn = btn, .kind = .single });
                is_single_click = true;
            }
        },
        .mouse_release => |btn| {
            defer last_mouse_release_time = action_time;
            defer last_mouse_release_pos = mouse_pos;

            try EventManager.event_mouse_click.send(.{ .btn = btn, .kind = .up });
        },
        .size_physical => |size| try EventManager.event_display_resize.send(.{ .w = size.width, .h = size.height }),
        else => {},
    }
    // _ = glfw.setScrollCallback(win, scrollCallback);
}

pub const ClickKind = enum { down, up, double, single };

const InputEventError = std.mem.Allocator.Error ||
    std.Io.Writer.Error || std.Io.File.Writer.Error ||
    std.Io.File.Reader.Error || std.Io.File.Reader.Error ||
    std.Io.File.SeekError || std.Io.File.OpenError ||
    std.Io.Reader.Error || system.files.FileError || util.Url.Error || error{
    FileSystem,
    BadDiskSize,
};

pub const EventMouseMove = struct {
    pub const Error = InputEventError;

    pos: Vec2,
};
pub const EventKeyDown = struct {
    pub const Error = InputEventError;

    key: wio.Key,
    mods: wio.Modifiers,
};
pub const EventKeyUp = struct {
    pub const Error = InputEventError;

    key: wio.Key,
    mods: wio.Modifiers,
};
pub const EventKeyChar = struct {
    pub const Error = InputEventError;

    codepoint: u21,
    mods: wio.Modifiers,
};
pub const EventMouseClick = struct {
    pub const Error = InputEventError;

    btn: wio.MouseButton,
    kind: ClickKind,
};
pub const EventDisplayResize = struct {
    pub const Error = InputEventError;

    w: i32,
    h: i32,
};
pub const EventMouseScroll = struct {
    pub const Error = InputEventError;

    direction: enum { vertical, horizontal },
    magnitude: f32,
};
pub const EventClipboardCopy = struct {
    pub const Error = InputEventError;

    value: []const u8,
};
pub const EventClipboardPaste = struct {
    pub const Error = InputEventError;
};

var global_mods: wio.Modifiers = .{};
var mouse_pos: Vec2 = .{};

// pub fn charCallback(_: ?*glfw.Window, codepoint: c_uint) callconv(.c) void {
//     EventManager.event_key_char.send(.{ .codepoint = codepoint, .mods = global_mods }) catch |err| {
//         @panic(@errorName(err));
//     };
// }

pub var last_mouse_release_pos: Vec2 = .{};
pub var last_mouse_release_time: f64 = 0;
pub var is_single_click: bool = false;

// pub fn mouseButtonHandle(btn: c_int, action: c_int) !void {
//
// pub fn mouseButtonCallback(_: ?*glfw.Window, btn: c_int, action: c_int, _: c_int) callconv(.c) void {
//     _ = mouseButtonHandle(btn, action) catch |err| {
//         @panic(@errorName(err));
//     };
// }
//
// pub fn scrollCallback(_: ?*glfw.Window, x: f64, y: f64) callconv(.c) void {
//     EventManager.event_mouse_scroll.send(.{ .x = @as(f32, @floatCast(x)), .y = @as(f32, @floatCast(y)) }) catch |err| {
//         @panic(@errorName(err));
//     };
// }
