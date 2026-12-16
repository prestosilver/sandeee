const std = @import("std");
const wio = @import("wio");
const zgl = @import("zgl");

const math = @import("../math.zig");
const util = @import("../util.zig");

const Rect = math.Rect;
const Size = math.Size;
const Vec2 = math.Vec2;
const Mat4 = math.Mat4;
const Color = math.Color;

const Texture = util.Texture;
const Shader = util.Shader;
const allocator = util.allocator;
const log = util.log;

const gl_options: wio.GlOptions = .{};

pub var is_init = false;

pub const Context = struct {
    pub var instance: Context = undefined;

    window: wio.Window,
    events: wio.EventQueue = .empty,
    gl_context: wio.GlContext,
    color: Color,
    shaders: std.array_list.Managed(Shader),
    lock: std.Io.Mutex = .init,
    size: Size,
    refresh_rate: f32,

    pub fn makeCurrent() void {
        instance.lock.lock(util.io) catch unreachable;
        instance.window.glMakeContextCurrent(instance.gl_context);
    }

    pub fn makeNotCurrent() void {
        wio.glReleaseCurrentContext();
        instance.lock.unlock(util.io);
    }

    pub fn cursorMode(val: wio.Cursor) void {
        instance.window.setCursor(val);
    }

    const GfxError = error{
        GLFWInit,
        GLADInit,
    };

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
        size: Size = .{ .w = 640, .h = 480 },
    };

    pub fn init(title: []const u8, options: GraphicsOptions) !void {
        try wio.init(.{
            .allocator = allocator,
            .io = util.io,
            .eventFn = wio.EventQueue.eventFn,
        });

        const mode: wio.WindowMode = .normal; //TODO: fullscreen

        var win: wio.Window = try .create(.{
            .title = title,
            .size = .{
                .width = @intFromFloat(options.size.w),
                .height = @intFromFloat(options.size.h),
            },
            .mode = mode,
            .gl_options = gl_options,
            .event_fn_data = &instance.events,
        });

        const gl_context = try win.glCreateContext(.{
            .options = gl_options,
        });

        win.glMakeContextCurrent(gl_context);

        zgl.loadExtensions({}, getGlFn) catch |err| switch (err) {
            error.EntryPointNotFound => {},
            // else => return err,
        };
        zgl.debugMessageCallback({}, glDebug);

        win.glSwapInterval(1);

        win.setCursor(.none);
        win.enableTextInput(.{});

        zgl.depthFunc(.always);

        wio.glReleaseCurrentContext();

        is_init = true;

        instance = Context{
            .window = win,
            .color = .black,
            .shaders = .init(allocator),
            .size = options.size,
            .refresh_rate = 60, // TODO: @floatFromInt(mode.refreshRate),
            .gl_context = gl_context,
        };
    }

    pub fn poll() void {
        wio.update();
    }

    pub fn clear() void {
        zgl.clearColor(instance.color.r, instance.color.g, instance.color.b, instance.color.a);
        zgl.clear(.{ .color = true });
    }

    pub fn swap() void {
        zgl.flush();

        instance.window.glSwapBuffers();
    }

    pub fn regShader(s: Shader) !void {
        try instance.shaders.append(s);

        const proj: Mat4 = .ortho(0, instance.size.w, instance.size.h, 0, 100, -1);

        s.setMat4("projection", proj);
        s.setFloat("screen_width", instance.size.w);
        s.setFloat("screen_height", instance.size.h);
    }

    pub fn resize(w: usize, h: usize) void {
        instance.size = .{ .w = @floatFromInt(w), .h = @floatFromInt(h) };

        zgl.viewport(0, 0, w, h);

        const proj: Mat4 = .ortho(0, @floatFromInt(w), @floatFromInt(h), 0, 100, -1);

        for (instance.shaders.items) |shader| {
            shader.setMat4("projection", proj);
            shader.setFloat("screen_width", @as(f32, @floatFromInt(w)));
            shader.setFloat("screen_height", @as(f32, @floatFromInt(h)));
        }
    }

    pub fn deinit() void {
        is_init = false;

        instance.shaders.deinit();
        instance.window.destroy();
        instance.events.deinit();
        wio.deinit();
    }
};
