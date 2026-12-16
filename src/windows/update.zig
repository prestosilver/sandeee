const std = @import("std");
const builtin = @import("builtin");
const options = @import("options");
const wio = @import("wio");

const Windows = @import("../windows.zig");
const drawers = @import("../drawers.zig");
const system = @import("../system.zig");
const states = @import("../states.zig");
const events = @import("../events.zig");
const math = @import("../math.zig");
const util = @import("../util.zig");
const data = @import("../data.zig");
const ui = @import("../ui.zig");

const Window = drawers.Window;

const Rect = math.Rect;
const Vec2 = math.Vec2;
const Size = math.Size;
const Color = math.Color;

const ShaderManager = util.ShaderManager;
const SpriteBatch = util.SpriteBatch;
const Texture = util.Texture;
const Shader = util.Shader;
const Font = util.Font;
const allocator = util.allocator;
const log = util.log;

const Shell = system.Shell;
const files = system.files;

const EventManager = events.EventManager;
const system_events = events.system;

const LogoutState = states.Logout;

const strings = data.strings;

pub const UpdateData = struct {
    const Self = @This();

    ui_data: ui.Context.Wrapper(@import("update.zon")) = undefined,

    pub fn draw(self: *Self, bnds: *Rect, font: *Font, props: *Window.Data.WindowContents.WindowProps) !void {
        props.no_min = true;
        props.no_close = true;

        self.ui_data.context.font = font;

        props.clear_color = .gray(0.75);

        self.ui_data.context.arrange();
        self.ui_data.context.draw(bnds.getCorner(.top_left));
    }

    pub fn key(self: *Self, keycode: wio.Key, mods: wio.Modifiers, down: bool) !void {
        self.ui_data.context.keyEvent(keycode, mods, down);
    }

    pub fn move(self: *Self, x: f32, y: f32) void {
        self.ui_data.context.mouseMove(.{ .x = x, .y = y });
    }

    pub fn moveResize(self: *Self, bounds: Rect) void {
        self.ui_data.context.resize(.{
            .x = @intFromFloat(bounds.w + 28),
            .y = @intFromFloat(bounds.h),
        });
    }

    pub fn char(self: *Self, char_string: []const u8, _: wio.Modifiers) !void {
        self.ui_data.context.textInput(char_string);
    }

    pub fn click(self: *Self, _: Size, _: Vec2, btn: wio.MouseButton, kind: events.input.ClickKind) !void {
        self.ui_data.context.mouseClick(kind, btn);
    }

    pub fn deinit(self: *Self) void {
        allocator.destroy(self);
    }
};

fn clickUpdate(_: *ui.Element, _: *ui.Context.Event, _: *anyopaque) bool {
    const idx = std.mem.lastIndexOf(u8, files.root_out.?, "/") orelse unreachable;
    LogoutState.target_file = allocator.dupe(u8, files.root_out.?[idx + 1 ..]) catch unreachable;
    LogoutState.target = .update;
    events.EventManager.event_state_change.send(.{ .target_state = .logout }) catch unreachable;

    return true;
}

pub fn init() !Window.Data.WindowContents {
    const self = try allocator.create(UpdateData);

    self.* = .{};
    self.ui_data.init(
        &SpriteBatch.global,
        ShaderManager.get("base") orelse unreachable,
        undefined,
        ShaderManager.get("font") orelse unreachable,
        .{ .x = 600, .y = 350 },
    );

    try self.ui_data.getElem("$").onEvent(.resize, ui.Element.Handlers.resizeWithMax, &.{});
    try self.ui_data.getElem("$/bottom/update").onEvent(.change, clickUpdate, self);

    var result: Window.Data.WindowContents = try .init(self, "Updater", "Please update your disk!", .gray(0.75));
    result.props.size.min = .{ .x = 600, .y = 350 };
    result.props.size.max = .{ .x = 600, .y = 350 };

    return result;
}
