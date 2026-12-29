const std = @import("std");
const wio = @import("wio");
const zgl = @import("zgl");

const events = @import("../events.zig");
const math = @import("../math.zig");
const data = @import("../data.zig");
const util = @import("../util.zig");

const input_events = events.input;
const EventManager = events.EventManager;

const Rect = math.Rect;
const Size = math.Size;
const Vec2 = math.Vec2;
const Mat4 = math.Mat4;
const Color = math.Color;

const ShaderManager = util.ShaderManager;
const SpriteBatch = util.SpriteBatch;
const Texture = util.Texture;
const Shader = util.Shader;
const allocator = util.allocator;
const log = util.log;

const strings = data.strings;

const gl_options: wio.GlOptions = .{
    .api = if (wio.backend_name == .android) .gles2 else .gl,
    .major_version = if (wio.backend_name == .android) 2 else 1,
};

const DEFAULT_REFRESH_RATE = 60;

var window: wio.Window = undefined;
var gl_context: wio.GlContext = undefined;
var event_queue: wio.EventQueue = .empty;
var gl_lock: std.Io.Mutex = .init;
var clear_color: Color = .black;
var size: Size = .zero;
var refresh_rate: f32 = DEFAULT_REFRESH_RATE;
var is_init = false;

const GfxError = error{};

pub inline fn lock() void {
    gl_lock.lock(util.io) catch unreachable;
    window.glMakeContextCurrent(gl_context);
}

pub inline fn unlock() void {
    wio.glReleaseCurrentContext();
    gl_lock.unlock(util.io);
}

pub inline fn setCursorMode(val: wio.Cursor) void {
    window.setCursor(val);
}

pub inline fn getSizePtr() *const Size {
    return &size;
}

pub inline fn getSize() Size {
    return size;
}

pub inline fn queueClose() void {
    event_queue.push(.close);
}

pub fn getGlFn(_: void, func: [:0]const u8) ?zgl.binding.FunctionPointer {
    return @ptrCast(wio.glGetProcAddress(func));
}

pub fn glDebug(source: zgl.DebugSource, msg_type: zgl.DebugMessageType, id: usize, severity: zgl.DebugSeverity, message: []const u8) void {
    _ = id;
    _ = msg_type;
    switch (severity) {
        .high => log.err("OpenGL error in {s}: {s}", .{ @tagName(source), message }),
        else => |x| log.info("OpenGL info level {s} in {s}: {s} ", .{ @tagName(x), @tagName(source), message }),
    }
}

pub const GraphicsOptions = struct {
    real_fullscreen: bool,
    fullscreen: bool,
    size: Size = .{ .w = 1920, .h = 1080 },
};

pub fn init(title: []const u8, options: GraphicsOptions) !void {
    try wio.init(.{
        .allocator = allocator,
        .io = util.io,
        .eventFn = wio.EventQueue.eventFn,
    });

    // TODO: fix windowed fullscreen
    // https://github.com/ypsvlq/wio/issues/38
    const mode: wio.WindowMode = if (wio.backend_name == .android)
        .fullscreen
    else if ( or options.fullscreen and options.real_fullscreen)
        .fullscreen
    else
        .normal;

    window = try .create(.{
        .title = title,
        .size = .{
            .width = @intFromFloat(options.size.w),
            .height = @intFromFloat(options.size.h),
        },
        .mode = mode,
        .gl_options = gl_options,
        .event_fn_data = &event_queue,
    });

    gl_context = try window.glCreateContext(.{
        .options = gl_options,
    });

    log.info("init gl", .{});

    window.glMakeContextCurrent(gl_context);

    zgl.loadExtensions({}, getGlFn) catch |err| switch (err) {
        error.EntryPointNotFound => {},
        // else => return err,
    };
    log.info("init gl ext", .{});

    zgl.debugMessageCallback({}, glDebug);

    window.glSwapInterval(1);

    window.setCursor(.none);
    window.enableTextInput(.{});

    zgl.depthFunc(.always);
    setClearColor(.black);

    wio.glReleaseCurrentContext();

    refresh_rate = window.getRefreshRate() orelse DEFAULT_REFRESH_RATE;

    is_init = true;

    size = options.size;

    log.info("init graphics", .{});
}

pub fn poll() void {
    wio.update();
}

pub fn setClearColor(color: Color) void {
    clear_color = color;
}

pub fn getClearColor() Color {
    return clear_color;
}

pub fn getRefreshRate() f32 {
    return refresh_rate;
}

pub fn clear() void {
    zgl.clearColor(clear_color.r, clear_color.g, clear_color.b, clear_color.a);
    zgl.clear(.{ .color = true });
}

pub fn swap() void {
    zgl.flush();

    window.glSwapBuffers();
}

pub fn registerShader(s: Shader) !void {
    const proj: Mat4 = .ortho(0, size.w, size.h, 0, 100, -1);

    s.setMat4("projection", proj);
    s.setFloat("screen_width", size.w);
    s.setFloat("screen_height", size.h);
}

pub fn resize(w: usize, h: usize) void {
    size = .{ .w = @floatFromInt(w), .h = @floatFromInt(h) };

    zgl.viewport(0, 0, w, h);

    const proj: Mat4 = .ortho(0, @floatFromInt(w), @floatFromInt(h), 0, 100, -1);

    var iter = ShaderManager.iterator();
    while (iter.next()) |entry| {
        entry.value_ptr.*.setMat4("projection", proj);
        entry.value_ptr.*.setFloat("screen_width", @as(f32, @floatFromInt(w)));
        entry.value_ptr.*.setFloat("screen_height", @as(f32, @floatFromInt(h)));
    }
}

pub fn nextEvent() ?wio.Event {
    return event_queue.pop();
}

pub fn copyEvent(event: input_events.EventClipboardCopy) !void {
    const to_copy = try strings.encode(event.value, .eeech, .unicode);
    defer allocator.free(to_copy);

    window.setClipboardText(to_copy);
}

pub fn pasteEvent(_: input_events.EventClipboardPaste) !void {
    const callback = struct {
        pub fn withError(_: ?*anyopaque, clipboard_text_ansi: []const u8) !void {
            const clipboard_text = try strings.encode(clipboard_text_ansi, .unicode, .eeech);
            defer allocator.free(clipboard_text);

            for (clipboard_text) |ch| {
                if (ch == '\n') {
                    try EventManager.event_key_down.send(.{ .key = .enter, .mods = .{} });
                    try EventManager.event_key_up.send(.{ .key = .enter, .mods = .{} });
                    try EventManager.event_key_char.send(.{ .codepoint = ch, .mods = .{} });
                } else try EventManager.event_key_char.send(.{ .codepoint = ch, .mods = .{} });
            }
        }

        pub fn callback(userdata: ?*anyopaque, clipboard_text_ansi: []const u8) void {
            withError(userdata, clipboard_text_ansi) catch |err| @panic(@errorName(err));
        }
    }.callback;

    window.getClipboardText(.{ .function = callback, .data = null });
}

pub fn deinit() void {
    is_init = false;

    window.destroy();
    event_queue.deinit();
    wio.deinit();
}
