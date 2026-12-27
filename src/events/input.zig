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

const Graphics = util.Graphics;
const allocator = util.allocator;

const MAX_TOUCHES = 8;
const DOUBLE_SPEED = if (wio.backend_name == .android) 300 else 200;
const CLICK_DIST = 10;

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
var last_mouse_release_pos: Vec2 = .{};
var last_mouse_release_time: std.Io.Timestamp = .zero;
var is_single_click: bool = false;
var touches: [MAX_TOUCHES]?Vec2 = @splat(null);
var touch_starts: [MAX_TOUCHES]?Vec2 = @splat(null);
var first_touch: [MAX_TOUCHES]bool = @splat(true);

pub fn processEvent(event: wio.Event) !void {
    const action_time = std.Io.Clock.awake.now(util.io);
    const time_diff = last_mouse_release_time.durationTo(action_time);

    switch (event) {
        .key_press => |keys| try EventManager.event_key_down.send(.{ .key = keys.logical, .mods = global_mods }),
        .key_release => |keys| try EventManager.event_key_up.send(.{ .key = keys.logical, .mods = global_mods }),
        .key_repeat => |keys| try EventManager.event_key_down.send(.{ .key = keys.logical, .mods = global_mods }),
        .modifiers => |mods| global_mods = mods,
        .mouse => |pos| {
            mouse_pos = .{ .x = @floatFromInt(pos.x), .y = @floatFromInt(pos.y) };

            mouse_pos.x = std.math.clamp(mouse_pos.x, 0, Graphics.getSize().w);
            mouse_pos.y = std.math.clamp(mouse_pos.y, 0, Graphics.getSize().h);

            try EventManager.event_mouse_move.send(.{ .pos = mouse_pos });
        },
        .char => |codepoint| try EventManager.event_key_char.send(.{ .codepoint = codepoint, .mods = global_mods }),
        .mouse_press => |btn| {
            try EventManager.event_mouse_click.send(.{ .btn = btn, .kind = .down });

            if (time_diff.toMilliseconds() < DOUBLE_SPEED and
                mouse_pos.distSq(last_mouse_release_pos) < CLICK_DIST * CLICK_DIST and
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
        .scroll_vertical => |scroll| try EventManager.event_mouse_scroll.send(.{ .direction = .vertical, .magnitude = -scroll }),
        .scroll_horizontal => |scroll| try EventManager.event_mouse_scroll.send(.{ .direction = .horizontal, .magnitude = -scroll }),
        .touch => |t| {
            if (t.id >= MAX_TOUCHES) return;

            const pos: Vec2 = .{ .x = t.x, .y = t.y };

            if (touches[t.id]) |touch| {
                const diff = pos.sub(touch);

                mouse_pos = mouse_pos.add(diff);

                mouse_pos.x = std.math.clamp(mouse_pos.x, 0, Graphics.getSize().w);
                mouse_pos.y = std.math.clamp(mouse_pos.y, 0, Graphics.getSize().h);

                try EventManager.event_mouse_move.send(.{ .pos = mouse_pos });
            } else {
                touch_starts[t.id] = pos;
            }

            touches[t.id] = pos;
        },
        .touch_end => |t| {
            if (t.id >= MAX_TOUCHES) return;

            if (touch_starts[t.id].?.distSq(touches[t.id].?) < CLICK_DIST * CLICK_DIST) {
                try processEvent(.{ .mouse_press = .left });
                try processEvent(.{ .mouse_release = .left });
            }

            touch_starts[t.id] = null;
            touches[t.id] = null;
        },
        else => {},
    }
}
