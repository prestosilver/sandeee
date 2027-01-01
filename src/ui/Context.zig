const std = @import("std");
const wio = @import("wio");

const sandeee_data = @import("../data.zig");
const drawers = @import("../drawers.zig");
const events = @import("../events.zig");
const math = @import("../math.zig");
const util = @import("../util.zig");
const ui = @import("../ui.zig");

const Animation = ui.Animation;
const Element = ui.Element;
const Theme = ui.Theme;

const SpriteBatch = util.SpriteBatch;
const Texture = util.Texture;
const Shader = util.Shader;
const Font = util.Font;
const log = util.log;

const Sprite = drawers.Sprite;

const Color = math.Color;
const IVec2 = math.IVec2;
const Vec2 = math.Vec2;
const Size = math.Size;
const Rect = math.Rect;

const CLIP_STACK_MAX = 32;
const MAX_FONTS = 64;
const MAX_ANIMATIONS = 32;

const Context = @This();

pub const Event = struct {
    pub const Change = union(enum) {
        pressed: void,
        selected: bool,
        value: f32,
        text: []u8,
        index: usize,
    };

    pub const Kind = enum {
        mouse_move,
        mouse_down,
        mouse_up,
        mouse_click,
        mouse_double_click,
        mouse_enter,
        mouse_leave,
        mouse_wheel,

        key_down,
        key_up,
        text_input,

        focus_in,
        focus_out,

        change,
        submit,
        select,

        resize,
    };

    kind: Kind,
    target: *Element = undefined,
    current: *Element = undefined,
    bubbles: bool = false,
    canceled: bool = false,

    data: union {
        mouse: struct {
            pos: Vec2 = undefined,
            pos_rel: Vec2 = undefined,
            button: wio.MouseButton = undefined,
            wheel: Vec2 = undefined,
        },
        key: struct {
            key: wio.Key = undefined,
            mods: wio.Modifiers = undefined,
            repeat: bool = undefined,
        },
        text: struct {
            text: []const u8,
        },
        change: Change,
        resize: struct {
            size: Vec2,
        },
    } = undefined,

    userdata: *anyopaque = undefined,

    pub const HandlerFn = *const fn (*Element, *Event, *anyopaque) bool;

    pub const Handler = struct {
        kind: Kind,
        handler: HandlerFn,
        userdata: *anyopaque,
        next: ?*Handler = null,
    };
};

// window data
sprite_batch: *SpriteBatch,
shader: *Shader,
font_shader: *Shader,
window_size: IVec2,
dpi_scale: f32 = 1.0,
offset: Vec2 = .{},
last_id: Element.Id = @fromBackingInt(0),

// clip stack
clip_stack_buf: [CLIP_STACK_MAX]?Rect = undefined,
clip_stack: std.ArrayList(?Rect),

// theme
theme: Theme = .{},

// font registry
font: *Font,

// tree
root: ?*Element = null,

// focus
focused: ?*Element = null,

// mouse state
mouse_pos: Vec2 = .{ .x = 0, .y = 0 },
mouse_buttons: std.StaticBitSet(5) = .empty,
hovered: ?*Element = null,
mouse_captured: ?*Element = null,

// animation list
animations_buf: [MAX_ANIMATIONS]Animation = undefined,
animations: std.ArrayList(Animation),

// timing
last_tick: u32 = 0,
delta_ms: f32 = 0,

pub var debug = false;

pub fn pushClip(self: *Context, clip: Rect) void {
    const intersection: Rect = if (self.sprite_batch.scissor) |scissor| blk: {
        const x1 = @max(scissor.x, clip.x + self.offset.x);
        const y1 = @max(scissor.y, clip.y + self.offset.y);
        const x2 = @min(scissor.x + scissor.w, clip.x + self.offset.x + clip.w);
        const y2 = @min(scissor.y + scissor.h, clip.y + self.offset.y + clip.h);

        break :blk .{
            .x = x1,
            .y = y1,
            .w = @max(0, x2 - x1),
            .h = @max(0, y2 - y1),
        };
    } else clip.offset(self.offset);

    self.clip_stack.appendAssumeCapacity(self.sprite_batch.scissor);
    self.sprite_batch.scissor = intersection;
}

pub fn popClip(self: *Context) void {
    self.sprite_batch.scissor = self.clip_stack.pop() orelse return;
}

pub fn drawSprite(self: *Context, sprite: *const Sprite, position: Vec2) void {
    self.sprite_batch.draw(
        Sprite,
        sprite,
        self.shader,
        position.add(self.offset).toVec3(),
    ) catch @panic("todo");
}

pub fn drawRectangle(self: *Context, bounds: Rect, color: Color) void {
    const rounded = bounds.round();
    self.sprite_batch.draw(
        Sprite,
        &.atlas(.static(.white), .{
            .source = .{ .w = 1, .h = 1 },
            .size = rounded.size(),
            .color = color,
        }),
        self.shader,
        rounded.location().add(self.offset).toVec3(),
    ) catch @panic("todo");
}

pub fn drawRectangleOutline(self: *Context, bounds: Rect, thickness: f32, color: Color) void {
    const rounded = bounds.round();

    self.drawRectangle(.{ .x = rounded.x, .y = rounded.y, .w = rounded.w, .h = thickness }, color);
    self.drawRectangle(.{ .x = rounded.x, .y = rounded.y, .w = thickness, .h = rounded.h }, color);
    self.drawRectangle(.{ .x = rounded.x, .y = rounded.y + rounded.h - thickness, .w = rounded.w, .h = thickness }, color);
    self.drawRectangle(.{ .x = rounded.x + rounded.w - thickness, .y = rounded.y, .w = thickness, .h = rounded.h }, color);
}

pub fn drawHLine(self: *Context, pos: Vec2, width: f32, color: Color) void {
    const min_x = @min(pos.x, pos.x + width);
    const max_x = @max(pos.x, pos.x + width);

    self.drawRectangle(.{ .x = min_x, .y = pos.y, .w = @max(0, max_x - min_x), .h = 1 }, color);
}

pub fn drawVLine(self: *Context, pos: Vec2, height: f32, color: Color) void {
    const min_y = @min(pos.y, pos.y + height);
    const max_y = @max(pos.y, pos.y + height);

    self.drawRectangle(.{ .x = pos.x, .y = min_y, .w = 1, .h = @max(0, max_y - min_y) }, color);
}

pub fn arrange(self: *Context) void {
    const root = self.root orelse return;

    if (!root.flags.dirty) return;

    const window_size = self.window_size.toVec2();

    const size = root.measure(.{
        .w = window_size.x,
        .h = window_size.y,
    });
    root.content_size = size;

    const full: Rect = .{
        .w = size.w,
        .h = size.h,
    };
    root.arrange(full);
    root.flags.dirty = false;
}

pub fn dispatch(self: *Context, target: *Element, event: *Event) bool {
    _ = self;

    event.target = target;
    event.bubbles = true;

    var e: ?*Element = target;
    while (e) |element| : (e = element.parent) {
        if (element.dispatch(event)) return true;
        if (event.canceled) break;
        if (!event.bubbles) break;
    }

    return false;
}

pub fn focus(self: *Context, direction: enum { next, prev }) void {
    const root = self.root orelse return;

    var focusable_buf: [512]*Element = undefined;
    var focusable: std.ArrayList(*Element) = .initBuffer(&focusable_buf);

    root.getFocusable(&focusable);

    if (focusable.items.len == 0) return;

    const less_than = struct {
        pub fn less_than(_: void, lhs: *Element, rhs: *Element) bool {
            return lhs.compareTab(.lt, rhs);
        }
    }.less_than;

    std.mem.sort(*Element, focusable.items, {}, less_than);

    const current_index: ?usize =
        for (focusable.items, 0..) |item, idx| {
            if (item == self.focused) break idx;
        } else null;

    var next_index = switch (direction) {
        .prev => if (current_index) |index|
            (if (index == 0) focusable.items.len - 1 else index - 1)
        else
            focusable.items.len - 1,

        .next => if (current_index) |index|
            index + 1
        else
            0,
    };
    if (next_index >= focusable.items.len) next_index = 0;

    self.setFocus(focusable.items[next_index]);
}

pub fn setFocus(self: *Context, new_focus: ?*Element) void {
    if (new_focus) |element| {
        if (!element.flags.focusable) return;
        if (self.focused == element) return;

        if (self.focused) |focused| {
            focused.flags.focused = false;

            var event: Event = .{
                .kind = .focus_out,
            };

            _ = self.dispatch(focused, &event);
        }

        self.focused = element;
        element.flags.focused = true;

        var event: Event = .{
            .kind = .focus_in,
        };

        _ = self.dispatch(element, &event);
    } else {
        if (self.focused) |focused| {
            focused.flags.focused = false;

            var event: Event = .{
                .kind = .focus_out,
            };

            _ = self.dispatch(focused, &event);

            self.focused = null;
        }
    }
}

pub fn draw(self: *Context, offset: Vec2) void {
    const root = self.root orelse return;

    self.offset = offset;

    root.draw();
}

pub fn mouseWheel(self: *Context, delta: Vec2) void {
    const hovered = self.hovered orelse return;

    var event: Event = .{
        .kind = .mouse_wheel,
        .data = .{
            .mouse = .{
                .wheel = delta,
            },
        },
    };

    _ = self.dispatch(hovered, &event);
}

pub fn mouseMove(self: *Context, pos: Vec2) void {
    self.mouse_pos = pos;

    const root = self.root orelse return;

    const target = if (self.mouse_captured) |captured|
        captured
    else
        root.hitTest(self.mouse_pos);

    if (target != self.hovered) {
        if (self.hovered) |hovered| {
            hovered.flags.hovered = false;
            var event: Event = .{
                .kind = .mouse_leave,
            };

            _ = self.dispatch(hovered, &event);
        }

        self.hovered = target;

        if (target) |hovered| {
            hovered.flags.hovered = true;
            var event: Event = .{
                .kind = .mouse_enter,
            };

            _ = self.dispatch(hovered, &event);
        }
    }

    if (target) |hovered| {
        var event: Event = .{
            .kind = .mouse_move,
            .data = .{ .mouse = .{
                .pos = pos,
                .pos_rel = .{
                    .x = pos.x - hovered.bounds_abs.x,
                    .y = pos.y - hovered.bounds_abs.y,
                },
            } },
        };

        _ = self.dispatch(hovered, &event);
    }
}

pub fn resize(self: *Context, size: IVec2) void {
    self.window_size = size;
    if (self.root) |root|
        root.markDirty();

    var event: Event = .{
        .kind = .resize,
        .data = .{ .resize = .{ .size = size.toVec2() } },
    };
    _ = self.dispatch(self.root.?, &event);
}

pub fn mouseClick(self: *Context, kind: events.input.ClickKind, button: wio.MouseButton) void {
    const root = self.root orelse return;

    const target = if (self.mouse_captured) |captured|
        captured
    else
        root.hitTest(self.mouse_pos);

    if (kind == .down) {
        self.setFocus(target);

        if (button == .left) {
            self.mouse_captured = target;
            if (target) |captured|
                captured.flags.pressed = true;
        }
    } else if (kind == .up) {
        if (button == .left) {
            if (self.mouse_captured) |captured|
                captured.flags.pressed = false;
            self.mouse_captured = null;
        }
    }

    if (target) |clicked| {
        var event: Event = .{
            .kind = switch (kind) {
                .down => .mouse_down,
                .up => .mouse_up,
                .double => .mouse_double_click,
                .single => .mouse_click,
            },
            .data = .{
                .mouse = .{
                    .pos = self.mouse_pos,
                    .button = button,
                },
            },
        };
        _ = self.dispatch(clicked, &event);
    }
}

pub fn globalBinds(self: *Context, key: wio.Key, mods: wio.Modifiers, down: bool) void {
    if (down) {
        switch (key) {
            .tab => {
                self.focus(if (!mods.shift) .next else .prev);
            },
            .escape => {
                self.setFocus(null);
            },
            else => {},
        }
    }
}

pub fn keyEvent(self: *Context, key: wio.Key, mods: wio.Modifiers, down: bool) void {
    const target = self.focused orelse self.root orelse return;
    var event: Event = .{
        .kind = if (down) .key_down else .key_up,
        .data = .{
            .key = .{
                .key = key,
                .mods = mods,
            },
        },
    };
    if (!self.dispatch(target, &event)) {
        self.globalBinds(key, mods, down);
    }
}

pub fn textInput(self: *Context, char_string: []const u8) void {
    const target = self.focused orelse self.root orelse return;
    var event: Event = .{
        .kind = .text_input,
        .data = .{
            .text = .{
                .text = char_string,
            },
        },
    };

    _ = self.dispatch(target, &event);
}

pub fn dispatchChange(self: *Context, target: *Element, change: Event.Change) void {
    var event: Event = .{
        .kind = .change,
        .data = .{
            .change = change,
        },
    };
    _ = self.dispatch(target, &event);
}

fn getWrapperItems(comptime cfg: anytype) usize {
    var result: usize = 1;
    if (!@hasField(@TypeOf(cfg), "children")) return result;

    const ChildrenT = @TypeOf(cfg.children);
    const children_info = @typeInfo(ChildrenT);

    inline for (children_info.@"struct".field_names) |child_name| {
        const child = @field(cfg.children, child_name);
        result += getWrapperItems(child);
    }

    return result;
}

fn getFieldNames(comptime cfg: anytype, comptime root: []const u8) [getWrapperItems(cfg)][]const u8 {
    var result: [getWrapperItems(cfg)][]const u8 = undefined;
    result[0] = root;

    if (!@hasField(@TypeOf(cfg), "children")) return result;

    const ChildrenT = @TypeOf(cfg.children);
    const children_info = @typeInfo(ChildrenT);

    var idx: usize = 1;
    inline for (children_info.@"struct".field_names) |child_name| {
        const child = @field(cfg.children, child_name);

        const names = getFieldNames(child, root ++ "/" ++ child_name);
        for (names) |name| {
            result[idx] = name;
            idx += 1;
        }
    }

    std.debug.assert(idx == result.len);

    return result;
}

fn getFieldTypes(comptime cfg: anytype) [getWrapperItems(cfg)]type {
    var result: [getWrapperItems(cfg)]type = undefined;

    result[0] = if (@hasField(@TypeOf(cfg), "kind"))
        @field(ui, cfg.kind)
    else
        Element;

    if (!@hasField(@TypeOf(cfg), "children")) return result;

    const ChildrenT = @TypeOf(cfg.children);
    const children_info = @typeInfo(ChildrenT);

    var idx: usize = 1;
    inline for (children_info.@"struct".field_names) |child_name| {
        const child = @field(cfg.children, child_name);

        const kinds = getFieldTypes(child);
        for (kinds) |kind| {
            result[idx] = kind;
            idx += 1;
        }
    }

    std.debug.assert(idx == result.len);

    return result;
}

fn toValue(comptime T: type, comptime value: anytype) T {
    if (T == []const u8) {
        return comptime &sandeee_data.strings.unescapeEEEch(value);
    }

    if (T == ?Sprite or T == Sprite) {
        const size = toValue(Size, value.size);
        const source = toValue(Rect, value.source);

        if (@hasField(@TypeOf(value), "atlas"))
            return .atlas(.static(value.atlas), .{
                .size = size,
                .source = source,
            })
        else
            @compileError("Unknown texture type" ++ std.fmt.comptimePrint("{any}", .{value}));
    }

    if ((@typeInfo(T) == .@"struct" or @typeInfo(T) == .@"union" or @typeInfo(T) == .@"enum") and @hasDecl(T, "fromCfg"))
        return .fromCfg(value);

    return value;
}

fn setupChildren(self: *Context, wrapper: anytype, root_elem: *Element, comptime root_name: []const u8, comptime cfg: anytype) void {
    const RootType =
        if (@hasField(@TypeOf(cfg), "kind"))
            @field(ui, cfg.kind)
        else
            Element;

    var elem: *RootType = undefined;

    if (@hasField(@TypeOf(cfg), "kind")) {
        elem = @alignCast(@fieldParentPtr("base", root_elem));
        elem.init(self, root_name);
    } else {
        elem = root_elem;
        elem.* = .{
            .context = self,
            .id = .next(self),
            .name = root_name,
        };
    }

    const cfg_info = @typeInfo(@TypeOf(cfg));

    inline for (cfg_info.@"struct".field_names) |name| {
        if (comptime std.mem.eql(u8, name, "children") or std.mem.eql(u8, name, "kind"))
            // processed outside
            continue;

        const root_flags = if (@hasField(RootType, "flags")) .{&elem.flags} else .{};
        const base_flags = if (@hasField(RootType, "base")) .{ &elem.base, &elem.base.flags } else .{};

        inline for (.{elem} ++ base_flags ++ root_flags) |container| {
            if (@hasField(@TypeOf(container.*), name)) {
                @field(container.*, name) = toValue(
                    @TypeOf(@field(container.*, name)),
                    @field(cfg, name),
                );
                break;
            }
        } else @compileError("Unhandled field in ui config " ++ name);
    }

    if (!@hasField(@TypeOf(cfg), "children")) return;

    const ChildrenT = @TypeOf(cfg.children);
    const children_info = @typeInfo(ChildrenT);

    inline for (children_info.@"struct".field_names) |child_name| {
        const child_cfg = @field(cfg.children, child_name);
        const child_name_full = root_name ++ "/" ++ child_name;

        const child_data = wrapper.getElem(child_name_full);

        self.setupChildren(wrapper, child_data, child_name_full, child_cfg);

        root_elem.addChild(child_data);
    }
}

pub fn Wrapper(comptime cfg: anytype) type {
    const field_names = getFieldNames(cfg, "$");
    const field_types = getFieldTypes(cfg);

    const DataType = @Struct(
        .auto,
        null,
        &field_names,
        &field_types,
        &@splat(.{}),
    );

    return struct {
        context: Context,
        elems: DataType,

        const Self = @This();

        pub fn getChild(
            self: *Self,
            comptime name: []const u8,
        ) *@TypeOf(@field(self.elems, name)) {
            return &@field(self.elems, name);
        }

        pub fn getElem(self: *Self, comptime name: []const u8) *Element {
            const child = &@field(self.elems, name);

            if (@TypeOf(child) == *Element)
                return child;

            return &child.base;
        }

        pub fn init(
            self: *Self,
            sprite_batch: *SpriteBatch,
            shader: *Shader,
            font: *Font,
            font_shader: *Shader,
            window_size: IVec2,
        ) void {
            self.context = .{
                .sprite_batch = sprite_batch,
                .shader = shader,
                .font = font,
                .font_shader = font_shader,
                .window_size = window_size,
                .clip_stack = .initBuffer(&self.context.clip_stack_buf),
                .animations = .initBuffer(&self.context.animations_buf),
                .root = self.getElem("$"),
            };
            self.context.setupChildren(self, self.getElem("$"), "$", cfg);
        }
    };
}

pub fn tweenFloat(
    self: *Context,
    owner: *Element,
    target: *f32,
    to: f32,
    duration: std.Io.Duration,
    easing: Animation.Ease,
) void {
    const animation_ptr = for (self.animations.items) |*animation| {
        if (animation.target == target)
            break animation;
    } else blk: {
        self.animations.items.len += 1;
        break :blk self.animations.lastPtr().?;
    };

    animation_ptr.* = .{
        .target = target,
        .from = target.*,
        .to = to,
        .duration = duration,
        .owner = owner,
        .ease = easing,
    };
}

pub fn animationTick(self: *Context, dt: f32) void {
    for (self.animations.items) |*animation|
        animation.tick(dt);

    const old_array = self.animations.items;
    self.animations.items.len = 0;
    for (old_array) |animation| {
        if (!animation.done) {
            self.animations.appendAssumeCapacity(animation);
        } else {
            animation.onComplete();
        }
    }
}
