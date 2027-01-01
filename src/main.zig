// modules
const std = @import("std");
const builtin = @import("builtin");
const options = @import("options");
const steam = @import("steam");
const wio = @import("wio");
const zgl = @import("zgl");
const flags = @import("flags");

const drawers = @import("drawers.zig");
const loaders = @import("loaders.zig");
const system = @import("system.zig");
const events = @import("events.zig");
const states = @import("states.zig");
const math = @import("math.zig");
const util = @import("util.zig");
const data = @import("data.zig");
const ui = @import("ui.zig");

// not-op programming lang
const al = @import("al");

// states
const GameState = states.GameState;
const StateManager = states.Manager;
const DiskState = states.Disks;
const LoadingState = states.Loading;
const WindowedState = states.Windowed;
const CrashState = states.Crashed;
const InstallState = states.Installer;
const RecoveryState = states.Recovery;
const LogoutState = states.Logout;

// utilities
const TextureManager = util.TextureManager;
const ShaderManager = util.ShaderManager;
const SoundManager = util.SoundManager;
const FontManager = util.FontManager;
const SpriteBatch = util.SpriteBatch;
const Graphics = util.Graphics;
const Texture = util.Texture;
const Shader = util.Shader;
const Audio = util.Audio;
const Font = util.Font;
const panic_handler = util.panic;
const allocator = util.allocator;

const storage = util.storage;
const log = util.logger;

// events
const EventManager = events.EventManager;
const input_events = events.input;
const window_events = events.windows;
const system_events = events.system;

// loader
const Loader = loaders.Loader;

// op math
const Color = math.Color;
const Rect = math.Rect;
const Vec2 = math.Vec2;
const Vec3 = math.Vec3;

// drawers
const Notification = drawers.Notification;
const Window = drawers.Window;
const Cursor = drawers.Cursor;
const Sprite = drawers.Sprite;
const Wall = drawers.Wall;
const Desk = drawers.Desk;
const Bar = drawers.Bar;

// misc system stuff
const Shell = system.Shell;
const Vm = system.Vm;
const headless = system.headless;
const config = system.config;
const files = system.files;
const Mail = system.Mail;

// data
const strings = data.strings;

pub const std_options = std.Options{
    // Define logFn to override the std implementation
    .logFn = log.sandEEELogFn,
    .log_level = .debug,
};

pub const opengl_error_handling = .log;

pub const steam_options = steam.Options{
    .fake_steam = options.fake_steam,
    .app_id = if (options.is_demo)
        4124370
    else if (builtin.mode == .debug)
        4401090
    else
        4124360,
    .allocator = util.allocator,
};

// embed shaders
const FRAG_SHADER = @embedFile("shaders/default.frag");
const VERT_SHADER = @embedFile("shaders/default.vert");

const FONT_FRAG_SHADER = @embedFile("shaders/font.frag");
const FONT_VERT_SHADER = @embedFile("shaders/font.vert");

const CRT_FRAG_SHADER = @embedFile("shaders/crt.frag");
const CRT_VERT_SHADER = @embedFile("shaders/crt.vert");

const CLEAR_FRAG_SHADER = @embedFile("shaders/clear.frag");
const CLEAR_VERT_SHADER = @embedFile("shaders/clear.vert");

// embed images
const LOGO_IMAGE = @embedFile("logo.eia");
const LOAD_IMAGE = @embedFile("load.eia");
const BIOS_IMAGE = @embedFile("bios.eia");
const SAD_IMAGE = @embedFile("sad.eia");
const ERROR_IMAGE = @embedFile("error.eia");
const WHITE_IMAGE = [_]u8{ 'e', 'i', 'm', 'g', 1, 0, 1, 0, 255, 255, 255, 255 };

const BIOS_FONT_DATA: []const u8 = @embedFile("bios.eff");

const BLIP_SOUND_DATA = @embedFile("bios-blip.era");
const SELECT_SOUND_DATA = @embedFile("bios-select.era");
const BACKGROUND_SOUND_DATA = @embedFile("bg.era");

const SHADER_FILES = [2]Shader.ShaderFile{
    Shader.ShaderFile{ .contents = FRAG_SHADER, .kind = .fragment },
    Shader.ShaderFile{ .contents = VERT_SHADER, .kind = .vertex },
};

const FONT_SHADER_FILES = [2]Shader.ShaderFile{
    Shader.ShaderFile{ .contents = FONT_FRAG_SHADER, .kind = .fragment },
    Shader.ShaderFile{ .contents = FONT_VERT_SHADER, .kind = .vertex },
};

const CRT_SHADER_FILES = [2]Shader.ShaderFile{
    Shader.ShaderFile{ .contents = CRT_FRAG_SHADER, .kind = .fragment },
    Shader.ShaderFile{ .contents = CRT_VERT_SHADER, .kind = .vertex },
};

const CLEAR_SHADER_FILES = [2]Shader.ShaderFile{
    Shader.ShaderFile{ .contents = CLEAR_FRAG_SHADER, .kind = .fragment },
    Shader.ShaderFile{ .contents = CLEAR_VERT_SHADER, .kind = .vertex },
};

const FULL_QUAD = [_]zgl.Float{
    -0.5, -0.5, 0.0,
    0.5,  -0.5, 0.0,
    -0.5, 0.5,  0.0,
    -0.5, 0.5,  0.0,
    0.5,  -0.5, 0.0,
    0.5,  0.5,  0.0,
};

var state_refresh_rate: std.Io.Duration = .fromMilliseconds(500);

// misc state data
var game_states: std.EnumArray(system_events.State, GameState) = .initUndefined();
var current_state: system_events.State = .disks;

// the selected disk
var disk: ?[]u8 = null;

// wallpaper stuff
var wallpaper: Wall = undefined;

// for panic
var error_message: []const u8 = "Error: Unknown Error";
var error_state: u8 = 0;
var paniced = false;

// for Shader rect
var framebuffer_name: zgl.Framebuffer = .invalid;
var quad_vertex_array_id: zgl.Buffer = .invalid;
var rendered_texture: zgl.Texture = .invalid;
var depth_render_buffer: zgl.Renderbuffer = .invalid;

// fps tracking
var final_fps: f32 = 60;
var show_fps: bool = false;

var crt_enable = true;

fn blit(hidden: bool) !void {
    const start_time: std.Io.Timestamp = std.Io.Clock.awake.now(util.io);

    // actual gl calls start here
    Graphics.lock();
    defer Graphics.unlock();

    if (hidden) {
        // for when minimized render nothing
        Graphics.clear();
        Graphics.swap();

        return;
    }

    if (show_fps) block: {
        const bios_font = FontManager.get(.static(.bios)) orelse break :block;

        var text_buf: [1024]u8 = undefined;
        const text = try std.mem.print(&text_buf, "{s}FPS: {}\n{s}VMS: {}\n{s}VMT: {}%\nSTA: {}", .{
            if (final_fps < Graphics.getRefreshRate() - 6.0)
                strings.COLOR_RED
            else
                strings.COLOR_WHITE,
            final_fps,
            if (Vm.Manager.getCount() == 0)
                strings.COLOR_GRAY
            else
                strings.COLOR_WHITE,
            Vm.Manager.getCount(),
            strings.COLOR_WHITE,
            @as(u8, @intFromFloat(Vm.Manager.vm_time * 100)),
            @backingInt(current_state),
        });
        try bios_font.draw(.{
            .text = text,
            .pos = .{},
            .color = .white,
        });
    }

    if (crt_enable)
        framebuffer_name.bind(.buffer);

    Graphics.clear();

    // finish render
    try SpriteBatch.global.render();

    if (crt_enable) {
        const crt_shader = ShaderManager.get(.static(.crt)).?;

        zgl.Framebuffer.bind(.invalid, .buffer);
        quad_vertex_array_id.bind(.array_buffer);
        rendered_texture.bind(.@"2d");

        crt_shader.program.use();
        crt_shader.setFloat("time", @as(f32, @floatFromInt(start_time.toMilliseconds())) / std.time.ms_per_s);

        zgl.disable(.blend);

        zgl.vertexAttribPointer(0, 3, .float, false, 3 * @sizeOf(zgl.Float), 0);
        zgl.enableVertexAttribArray(0);
        zgl.drawArrays(.triangles, 0, 6);
        zgl.enable(.blend);

        zgl.bindBuffer(.invalid, .array_buffer);
    }

    Vm.Manager.last_render_time = start_time.durationTo(std.Io.Clock.awake.now(util.io));

    // swap buffer
    Graphics.swap();
}

fn stateChange(event: system_events.EventStateChange) !void {
    current_state = event.target_state;
}

fn keyDown(event: input_events.EventKeyDown) !void {
    if (event.key == .f12) {
        show_fps = !show_fps;
    }

    if (event.key == .f10) {
        ui.Context.debug = !ui.Context.debug;
    }

    if (event.key == .f12 and event.mods.control) {
        const foo: ?*u32 = null;
        log.log.info("{}", foo.?);
    }

    if (event.key == .v and event.mods.control) {
        try events.EventManager.event_clipboard_paste.send(.{});

        return;
    }

    try game_states.getPtr(current_state).keypress(event.key, event.mods, true);
}

fn keyUp(event: input_events.EventKeyUp) !void {
    try game_states.getPtr(current_state).keypress(event.key, event.mods, false);
}

fn keyChar(event: input_events.EventKeyChar) !void {
    const char_string: []const u8 = std.mem.asBytes(&event.codepoint);
    const encoded_string = try strings.encode(char_string, .ansi, .eeech);
    defer allocator.free(encoded_string);

    try game_states.getPtr(current_state).keychar(encoded_string, event.mods);
}

fn mouseClick(event: input_events.EventMouseClick) !void {
    try game_states.getPtr(current_state).mousepress(event.btn, event.kind);
}

fn mouseMove(event: input_events.EventMouseMove) !void {
    try game_states.getPtr(current_state).mousemove(event.pos);
}

fn mouseScroll(event: input_events.EventMouseScroll) !void {
    try game_states.getPtr(current_state).mousescroll(switch (event.direction) {
        .vertical => .{ .x = 0, .y = event.magnitude },
        .horizontal => .{ .x = event.magnitude, .y = 0 },
    });
}

fn notificationSend(_: system_events.EventNotificationSend) !void {
    try SoundManager.get(.static(.message)).?.play();
}

fn settingSet(event: system_events.EventSettingSet) !void {
    if (std.mem.eql(u8, event.setting, "wallpaper_mode")) {
        wallpaper.data.mode = .color;

        if (std.ascii.eqlIgnoreCase(event.value, "tile")) {
            wallpaper.data.mode = .tile;
        }

        if (std.ascii.eqlIgnoreCase(event.value, "center")) {
            wallpaper.data.mode = .center;
        }

        if (std.ascii.eqlIgnoreCase(event.value, "stretch")) {
            wallpaper.data.mode = .stretch;
        }

        if (std.ascii.eqlIgnoreCase(event.value, "fill")) {
            wallpaper.data.mode = .fill;
        }

        return;
    }

    if (std.mem.eql(u8, event.setting, "refresh_rate")) {
        state_refresh_rate = .fromMilliseconds(@intFromFloat(std.fmt.parseFloat(f64, event.value) catch 0.5 * std.time.ms_per_s));

        return;
    }

    if (std.mem.eql(u8, event.setting, "sound_volume")) {
        Audio.setVolume(@as(f32, @floatFromInt(std.fmt.parseInt(i32, event.value, 0) catch 100)) / 100.0) catch |err| {
            log.log.warn("Failed to set volume {s} ({s})", .{ event.value, @errorName(err) });
        };

        return;
    }

    if (std.mem.eql(u8, event.setting, "sound_muted")) {
        Audio.setMuted(std.ascii.eqlIgnoreCase("yes", event.value)) catch |err| {
            log.log.warn("Failed to set volume {s} ({s})", .{ event.value, @errorName(err) });
        };

        return;
    }

    if (std.mem.eql(u8, event.setting, "crt_shader")) {
        const val: c_int = if (std.ascii.eqlIgnoreCase("yes", event.value)) 1 else 0;

        if (is_crt) {
            Graphics.lock();
            defer Graphics.unlock();

            const crt_shader = ShaderManager.get(.static(.crt)).?;

            crt_shader.setInt("crt_enable", val);
            crt_shader.setInt("dither_enable", val);

            crt_enable = val == 1;
        } else {
            crt_enable = false;
        }

        return;
    }
}

fn drawLoading(self: *LoadingState) void {
    while (!self.done.load(.monotonic) and !paniced) {
        {
            Graphics.lock();
            defer Graphics.unlock();

            if (!Graphics.poll())
                self.done.store(true, .monotonic);

            if (paniced)
                self.done.store(true, .monotonic);
        }

        // render loading screen
        self.draw(Graphics.getSize()) catch {};

        if (!self.done.load(.monotonic) and !paniced) {
            blit(false) catch {};
        }

        std.Thread.yield() catch {};
    }
}

fn displayResize(event: input_events.EventDisplayResize) !void {
    Graphics.lock();
    defer Graphics.unlock();

    Graphics.resize(@intCast(event.w), @intCast(event.h));

    // clear the window
    rendered_texture.bind(.@"2d");

    const graphics_size = Graphics.getSize();
    zgl.textureImage2D(.@"2d", 0, .rgb, @intFromFloat(graphics_size.w), @intFromFloat(graphics_size.h), .rgb, .unsigned_byte, null);

    // Poor filtering. Needed !
    zgl.texParameter(.@"2d", .mag_filter, .linear);
    zgl.texParameter(.@"2d", .min_filter, .linear);
    zgl.texParameter(.@"2d", .wrap_s, .clamp_to_edge);
    zgl.texParameter(.@"2d", .wrap_t, .clamp_to_edge);

    depth_render_buffer.bind(.buffer);
    depth_render_buffer.storage(.buffer, @fromBackingInt(0x88F0), @intFromFloat(graphics_size.w), @intFromFloat(graphics_size.h));
}

const panic = std.debug.FullPanic(
    if (builtin.is_test or options.default_panic)
        std.debug.defaultPanic
    else
        fullPanic,
);

pub fn fullPanic(msg: []const u8, first_trace_addr: ?usize) noreturn {
    defer {
        log.deinit();

        util.deinitAllocator();
    }

    if (paniced) std.process.exit(1);

    paniced = true;

    SpriteBatch.global.scissor = null;

    error_state = @backingInt(current_state);

    // panic log asap
    const st = panic_handler.log(msg, first_trace_addr);
    error_message = allocator.print("{s}\n{s}\n", .{ msg, st }) catch {
        std.process.exit(1);
    };

    std.Io.Dir.cwd().writeFile(util.io, .{
        .sub_path = "CrashLog.txt",
        .data = error_message,
    }) catch {};

    // no display on headless
    // if (!Graphics.is_init) {
    //     std.process.exit(1);
    // }

    // update game state
    current_state = .crash;

    // run setup
    game_states.getPtr(.crash).setup() catch {};

    SpriteBatch.global.clear() catch {};

    while (true) {
        Graphics.poll();

        // get crash state
        const state = game_states.getPtr(.crash);

        state.update(1.0 / Graphics.getRefreshRate()) catch |err| {
            log.log.err("The crash state failed to update {}", .{err});

            break;
        };
        state.draw(Graphics.getSize()) catch |err| {
            log.log.err("The crash state failed to draw {}", .{err});

            break;
        };

        blit(false) catch |err| {
            log.log.err("The crash state failed to blit {}", .{err});

            break;
        };
    }

    log.log.info("Exiting durring panic state", .{});

    std.process.exit(1);
}

var is_crt = true;
var fullscreen_mode: enum { disabled, enabled, real } = .enabled;

pub fn main(init: std.process.Init.Minimal) void {
    var threaded: std.Io.Threaded = .init(allocator, .{
        .argv0 = .init(init.args),
        .environ = init.environ,
    });
    defer threaded.deinit();

    util.io = threaded.io();

    util.env = &init.environ;

    defer log.deinit();

    // setup the headless command
    var headless_cmd: ?[]const u8 = null;
    var cwd_change = false;

    const args = init.args.toSlice(allocator) catch std.debug.panic("Out of memory", .{});
    defer allocator.free(args);

    const cli = flags.parse(
        util.io,
        args,
        "SandEEE",

        struct {
            pub const description =
                \\SandEEE OS: a virtual fantasy desktop.
            ;

            pub const descriptions = .{
                .no_crt = "Disable the crt filter.",
                .no_threads = "Disable loading threads.",
                .real_fullscreen = "Use real fullscreen instead of borderless windowed.",
                .windowed = "Force windowed mode",
                .cwd = "Set the working directory before loading anything.",
                .disk = "Automatically load a disk.",
                .recover = "Automatically recover from a disk.",
                .extr_files = "Enable extr file system (Unsandboxed).",
                .headless = "Enable headless mode.",
                .headless_script = "Automatically run a script in headless mode.",
            };

            no_crt: bool,
            no_threads: bool,
            real_fullscreen: bool,
            windowed: bool,
            cwd: ?[]const u8,
            disk: ?[]const u8,
            recover: ?[]const u8,
            extr_files: bool,
            headless: bool,
            headless_script: ?[]const u8,
        },

        .{},
    );

    is_crt = wio.backend_name != .android and !cli.no_crt;
    headless.is_headless = cli.headless;
    LoadingState.no_load_thread = cli.no_threads;

    fullscreen_mode = if (cli.windowed) .disabled else if (cli.real_fullscreen) .real else .enabled;
    files.enable_extr = cli.extr_files;
    if (cli.disk) |new_disk| {
        headless.disk = new_disk;
        DiskState.autoload_disk = new_disk;
    }

    if (cli.recover) |recover_disk| {
        DiskState.autorecover_disk = recover_disk;
    }

    if (cli.cwd) |new_cwd| {
        const dir = std.Io.Dir.cwd().openDir(util.io, new_cwd, .{}) catch |err| {
            log.log.err("Failed to change cwd to '{s}' {}", .{ new_cwd, err });
            return;
        };
        defer dir.close(util.io);

        std.process.setCurrentDir(util.io, dir) catch |err| {
            log.log.err("Failed to change cwd to '{s}' {}", .{ new_cwd, err });
            return;
        };
        cwd_change = true;
    }

    if (cli.headless_script) |script| {
        var file = std.Io.Dir.cwd().openFile(util.io, script, .{}) catch |err| {
            log.log.err("Failed to load headless script '{s}' {}", .{ script, err });
            return;
        };
        defer file.close(util.io);

        var reader = file.reader(util.io, &.{});
        headless_cmd = reader.interface.allocRemaining(allocator, .unlimited) catch {
            log.log.err("Out of memory", .{});
            return;
        };
    }

    // switch to headless main function if nessessary
    if (headless.is_headless) {
        return headless.main(headless_cmd orelse &.{}, false, null) catch |err| {
            const name = switch (err) {
                else => "PLEASE REPORT THIS ERROR, EEE HAS NOT SEEN IT.",
            };

            std.debug.panic("{s}\n{s}", .{ @errorName(err), name });
        };
    }

    const cwd: std.Io.Dir = .cwd();

    cwd.access(util.io, "disks", .{}) catch
        cwd.createDir(util.io, "disks", .default_dir) catch
        {}; //  std.debug.panic("Cannot make disks directory.", .{});

    runGame() catch |err| {
        std.log.err("fatal {s}", .{@errorName(err)});

        const name = switch (err) {
            error.FramebufferSetupFail, error.ShaderCompileError => "Your GPU might not support SandEEE.",
            error.NoDevice => "Your audio hardware might not support SandEEE.",
            error.TextureMissing => "Failed to load an internal texture.",
            error.ThreadQuotaExceeded => "Your cpu does not support sandEEE",
            error.LockedMemoryLimitExceeded, error.OutOfMemory => "You do not have enough memory for sandeee",
            // error.NoProfFolder => "There is no prof folder on your disk.",
            // error.NoExecFolder => "There is no exec folder on your disk.",
            error.BadFile => "Your disk is problaby corrupt.",
            error.InvalidCharacter, error.Overflow => "Unhandlable error",
            else => "PLEASE REPORT THIS ERROR, EEE HAS NOT SEEN IT.",
        };

        std.debug.panic("{s}\n{s}", .{ @errorName(err), name });
    };

    log.log.info("Process done exiting", .{});
}

fn runGame() !void {
    if (options.is_steam) {
        if (steam.restartIfNeeded(.this_app)) {
            log.log.err("Steam requires a restart, doing so", .{});
            return; // steam will relaunch the game from the steam client.
        }

        try steam.init();

        // TODO: cleanup downloads maybe?
    }
    defer if (options.is_steam)
        steam.deinit();

    try log.setLogFile("SandEEE.log");

    log.log.info("SandEEE " ++ strings.SANDEEE_VERSION_TEXT, .{});

    // init graphics
    var graphics_loader: Loader = try .init(loaders.Graphics{
        .fullscreen = fullscreen_mode != .disabled,
        .real_fullscreen = fullscreen_mode == .real,
    });

    var audio_loader: Loader = try .init(loaders.Audio{});

    var texture_manager_loader: Loader = try .init(loaders.ResourceManager(TextureManager){});
    try texture_manager_loader.require(&graphics_loader);

    var font_manager_loader: Loader = try .init(loaders.ResourceManager(FontManager){});
    try font_manager_loader.require(&graphics_loader);

    var shader_manager_loader: Loader = try .init(loaders.ResourceManager(ShaderManager){});
    try shader_manager_loader.require(&graphics_loader);

    var sound_manager_loader: Loader = try .init(loaders.ResourceManager(SoundManager){});
    try sound_manager_loader.require(&audio_loader);

    var blip_sound_loader: Loader = try .init(loaders.Sound{
        .name = .static(.blip),
        .data = .{ .memory = BLIP_SOUND_DATA },
    });
    try blip_sound_loader.require(&sound_manager_loader);

    var select_sound_loader: Loader = try .init(loaders.Sound{
        .data = .{ .memory = SELECT_SOUND_DATA },
        .name = .static(.select),
    });
    try select_sound_loader.require(&sound_manager_loader);

    var background_sound_loader: Loader = try .init(loaders.Sound{
        .data = .{ .memory = BACKGROUND_SOUND_DATA },
        .name = .static(.bg),
    });
    try background_sound_loader.require(&sound_manager_loader);

    var sound_loader: Loader = try .init(loaders.Group{
        .sleep = .fromMilliseconds(0),
        .name = "Sounds",
    });
    try sound_loader.require(&blip_sound_loader);
    try sound_loader.require(&select_sound_loader);
    try sound_loader.require(&background_sound_loader);

    // create the loaders queue
    var base_shader_loader: Loader = try .init(loaders.Shader{
        .files = SHADER_FILES,
        .name = .static(.base),
    });
    try base_shader_loader.require(&shader_manager_loader);

    var font_shader_loader: Loader = try .init(loaders.Shader{
        .files = FONT_SHADER_FILES,
        .name = .static(.font),
    });
    try font_shader_loader.require(&shader_manager_loader);

    var crt_shader_loader: Loader = try .init(loaders.Shader{
        .files = CRT_SHADER_FILES,
        .name = .static(.crt),
    });
    try crt_shader_loader.require(&shader_manager_loader);

    var clear_shader_loader: Loader = try .init(loaders.Shader{
        .files = CLEAR_SHADER_FILES,
        .name = .static(.clear),
    });
    try clear_shader_loader.require(&shader_manager_loader);

    var shader_loader: Loader = try .init(loaders.Group{
        .sleep = .fromMilliseconds(0),
        .name = "Shaders",
    });
    try shader_loader.require(&base_shader_loader);
    try shader_loader.require(&font_shader_loader);
    try shader_loader.require(&crt_shader_loader);
    try shader_loader.require(&clear_shader_loader);

    // textures
    var bios_image_loader: Loader = try .init(loaders.Texture{
        .data = .{ .memory = BIOS_IMAGE },
        .name = .static(.bios),
    });
    try bios_image_loader.require(&texture_manager_loader);

    var logo_image_loader: Loader = try .init(loaders.Texture{
        .data = .{ .memory = LOGO_IMAGE },
        .name = .static(.logo),
    });
    try logo_image_loader.require(&texture_manager_loader);

    var load_image_loader: Loader = try .init(loaders.Texture{
        .data = .{ .memory = LOAD_IMAGE },
        .name = .static(.load),
    });
    try load_image_loader.require(&texture_manager_loader);

    var sad_image_loader: Loader = try .init(loaders.Texture{
        .data = .{ .memory = SAD_IMAGE },
        .name = .static(.sad),
    });
    try sad_image_loader.require(&texture_manager_loader);

    var error_image_loader: Loader = try .init(loaders.Texture{
        .data = .{ .memory = ERROR_IMAGE },
        .name = .static(.err),
    });
    try error_image_loader.require(&texture_manager_loader);

    var white_image_loader: Loader = try .init(loaders.Texture{
        .data = .{ .memory = &WHITE_IMAGE },
        .name = .static(.white),
    });
    try white_image_loader.require(&texture_manager_loader);

    var texture_loader: Loader = try .init(loaders.Group{
        .sleep = .fromMilliseconds(0),
        .name = "Textures",
    });
    try texture_loader.require(&bios_image_loader);
    try texture_loader.require(&logo_image_loader);
    try texture_loader.require(&load_image_loader);
    try texture_loader.require(&sad_image_loader);
    try texture_loader.require(&error_image_loader);
    try texture_loader.require(&white_image_loader);

    // fonts
    var font_loader: Loader = try .init(loaders.Font{
        .data = .{ .data = BIOS_FONT_DATA },
        .name = .static(.bios),
    });
    try font_loader.require(&graphics_loader);

    var loader: Loader = try .init(loaders.Group{
        .sleep = .fromMilliseconds(0),
        .name = "Initialize",
    });
    try loader.require(&sound_loader);
    try loader.require(&shader_loader);
    try loader.require(&font_loader);
    try loader.require(&texture_loader);

    // load bios
    var prog: f32 = 0;
    var unloader = try loader.load(&prog, 0.0, 1.0);
    defer unloader.run();

    {
        const bg_sound = SoundManager.get(.static(.bg)).?;
        bg_sound.setLooping(true);
        bg_sound.setVolume(0.25);
        try bg_sound.play();
    }

    // start setup states
    Graphics.lock();

    // enable crt by default
    {
        const crt_shader = ShaderManager.get(.static(.crt)).?;
        crt_shader.setInt("crt_enable", if (is_crt) 1 else 0);
        crt_shader.setInt("dither_enable", if (is_crt) 1 else 0);
    }

    // create framebuffer
    {
        // setup render texture for shaders
        framebuffer_name = zgl.genFramebuffer();
        framebuffer_name.bind(.buffer);

        quad_vertex_array_id = zgl.genBuffer();
        quad_vertex_array_id.bind(.array_buffer);
        zgl.bufferData(.array_buffer, zgl.Float, &FULL_QUAD, .dynamic_draw);

        // create color texture
        rendered_texture = zgl.genTexture();

        // clear the windo
        rendered_texture.bind(.@"2d");

        const graphics_size = Graphics.getSize();

        // poor filtering needed
        zgl.texParameter(.@"2d", .mag_filter, .linear);
        zgl.texParameter(.@"2d", .min_filter, .linear);
        zgl.texParameter(.@"2d", .wrap_s, .clamp_to_edge);
        zgl.texParameter(.@"2d", .wrap_t, .clamp_to_edge);
        zgl.textureImage2D(.@"2d", 0, .rgb8, @intFromFloat(graphics_size.w), @intFromFloat(graphics_size.h), .rgb, .unsigned_byte, null);

        zgl.Texture.invalid.bind(.@"2d");

        // create depth texture
        depth_render_buffer = zgl.genRenderbuffer();

        depth_render_buffer.storage(.buffer, @fromBackingInt(0x88F0), @intFromFloat(graphics_size.w), @intFromFloat(graphics_size.h));

        framebuffer_name.renderbuffer(.buffer, .depth, .buffer, depth_render_buffer);
        framebuffer_name.texture(.buffer, .color0, rendered_texture, 0);

        zgl.drawBuffers(&.{.color0});

        const status = zgl.checkFramebufferStatus(.buffer);
        if (status != .complete) {
            log.log.err("frame buffer status {x}", .{@backingInt(status)});

            return error.FramebufferSetupFail;
        }
    }

    // give spritebatch size
    SpriteBatch.global.size = Graphics.getSizePtr();

    // done states setup
    Graphics.unlock();

    wallpaper = .atlas(.static(.wallpaper), .{
        .dims = Graphics.getSizePtr(),
        .mode = .center,
    });

    // disks state
    var gs_disks = DiskState{
        .disk = &disk,
        .logo_sprite = .atlas(.static(.bios), .{
            .source = .{ .w = 1, .h = 1 },
            .size = .{ .w = 168, .h = 84 },
        }),
    };

    // loading state
    var gs_loading = LoadingState{
        .logo_sprite = .atlas(.static(.logo), .{
            .source = .{ .w = 1, .h = 1 },
            .size = .{ .w = 320, .h = 64 },
        }),
        .load_sprite = .atlas(.static(.load), .{
            .source = .{ .w = 1, .h = 1 },
            .size = .{ .w = 0, .h = 16 },
        }),
        .disk = &disk,
    };

    // windowed state
    WindowedState.instance = WindowedState{
        .shell = .{
            .root = .root,
        },
        .bar_logo_sprite = .atlas(.static(.bar_logo), .{
            .source = .{ .w = 1, .h = 1 },
            .size = .{ .w = 36, .h = 464 },
        }),
        .desk = .atlas(.static(.big_icons), .{
            .shell = .{
                .root = .home,
            },
        }),
        .cursor = .atlas(.static(.cursor), .{
            .source = .{ .w = 1, .h = 1 },
            .total = 6,
        }),
        .wallpaper = &wallpaper,
        .bar = .atlas(.static(.bar), .{
            .height = 38,
            .screendims = Graphics.getSizePtr(),
            .shell = .{
                .root = .home,
            },
        }),
        .windows = .initBuffer(&WindowedState.instance.windows_buf),
        .popups = .initBuffer(&WindowedState.instance.popups_buf),
        .notifs = .initBuffer(&WindowedState.instance.notifs_buf),
    };

    // crashed state
    const gs_crash = try allocator.create(CrashState);
    gs_crash.* = .{
        .message = &error_message,
        .prev_state = &error_state,
        .sad_sprite = .atlas(.static(.sad), .{
            .source = .{ .w = 1, .h = 1 },
            .size = .{ .w = 150, .h = 150 },
        }),
    };

    // install state
    var gs_install = InstallState{
        .load_sprite = .atlas(.static(.white), .{
            .source = .{ .w = 1, .h = 1 },
            .size = .{ .w = 20, .h = 32 },
        }),
    };

    // logout statpapere
    var gs_logout = LogoutState{
        .wallpaper = &wallpaper,
    };

    // recovery state
    var gsRecovery = RecoveryState{};

    // add input management event handlers
    events.EventManager.event_display_resize.attach(displayResize);
    events.EventManager.event_mouse_scroll.attach(mouseScroll);
    events.EventManager.event_mouse_move.attach(mouseMove);
    events.EventManager.event_mouse_click.attach(mouseClick);
    events.EventManager.event_key_down.attach(keyDown);
    events.EventManager.event_key_up.attach(keyUp);
    events.EventManager.event_key_char.attach(keyChar);
    events.EventManager.event_clipboard_copy.attach(Graphics.copyEvent);
    events.EventManager.event_clipboard_paste.attach(Graphics.pasteEvent);

    // add system event handlers
    events.EventManager.event_setting_set.attach(settingSet);
    events.EventManager.event_state_change.attach(stateChange);
    events.EventManager.event_notification_send.attach(notificationSend);
    events.EventManager.event_cmd_run.attach(Mail.cmdRunEvent);
    events.EventManager.event_syscall_run.attach(Mail.syscallRunEvent);

    // setup game states
    game_states.set(.disks, states.GameState.init(&gs_disks));
    game_states.set(.loading, states.GameState.init(&gs_loading));
    game_states.set(.windowed, states.GameState.init(&WindowedState.instance));
    game_states.set(.crash, states.GameState.init(gs_crash));
    game_states.set(.logout, states.GameState.init(&gs_logout));
    game_states.set(.recovery, states.GameState.init(&gsRecovery));
    game_states.set(.installer, states.GameState.init(&gs_install));

    // run setup
    try game_states.getPtr(.disks).setup();

    // setup state machine
    var prev = current_state;

    // fps tracker stats
    var fps: f32 = 0;
    var last_tick: std.Io.Timestamp = std.Io.Clock.awake.now(util.io);
    var last_frame_end: std.Io.Timestamp = std.Io.Clock.awake.now(util.io);

    log.log.info("Target fps = {}", .{Graphics.getRefreshRate()});

    var hidden: bool = false;

    // main loop
    main_loop: while (true) {
        const start_time = std.Io.Clock.awake.now(util.io);

        // get the current state
        const state = game_states.getPtr(prev);

        // pause the game on minimize
        if (!hidden) {
            // update the game state
            try state.update(@max(1 / Graphics.getRefreshRate(), @as(f32, @floatFromInt(Vm.Manager.last_frame_time.toMilliseconds())) / std.time.ms_per_s));

            // get tris
            try state.draw(Graphics.getSize());
        }

        // track fps
        const time = std.Io.Clock.awake.now(util.io);
        const since_last_tick = last_tick.durationTo(time);
        if (since_last_tick.toMilliseconds() > state_refresh_rate.toMilliseconds()) {
            try events.EventManager.event_telem_update.send(.{});

            last_tick = time;

            try state.refresh();

            // Make sure this doesnt run on release, a print every frame problaby has overhead
            if (builtin.mode == .debug) {
                const counter = struct {
                    var idx: usize = 0;
                };
                if (counter.idx % 100 == 0)
                    log.log.debug("Rendered in {f}", .{Vm.Manager.last_render_time});
                counter.idx += 1;
            }

            try Vm.Manager.runGc();

            // (ms / 1) / (ms / s) = s / 1
            final_fps = fps / @as(f32, @floatFromInt(since_last_tick.toMilliseconds())) * std.time.ms_per_s;
            if (Vm.Manager.getCount() != 0 and final_fps != 0) {
                // TODO: move these into settings
                if (final_fps < Graphics.getRefreshRate() - 10.0) Vm.Manager.vm_time -= 0.01;
                if (final_fps > Graphics.getRefreshRate() + 1.0) Vm.Manager.vm_time += 0.01;

                // limit goals for auto vm time calibration
                Vm.Manager.vm_time = std.math.clamp(Vm.Manager.vm_time, 0.1, 0.9);
            }

            fps = 0;
        }

        // get the time & update
        Graphics.poll();
        while (Graphics.nextEvent()) |event| {
            try input_events.processEvent(event);

            switch (event) {
                .close => break :main_loop,
                .visible => {
                    try Audio.setHidden(false);
                    hidden = false;
                },
                .hidden => {
                    try Audio.setHidden(true);
                    hidden = true;
                },
                else => {},
            }
        }

        { // draw
            // the state changed
            if (current_state != prev) {
                prev = current_state;

                state.deinit();

                // run setup
                try game_states.getPtr(current_state).setup();
            } else {
                // track update time
                Vm.Manager.last_update_time = start_time.durationTo(std.Io.Clock.awake.now(util.io));

                // this render is in else to fix single frame bugs
                try blit(hidden);
                fps += 1;

                // update the time
                const frame_time = last_frame_end.durationTo(std.Io.Clock.awake.now(util.io));
                if (frame_time.toMicroseconds() != 0) {
                    Vm.Manager.last_frame_time = frame_time;
                    last_frame_end = std.Io.Clock.awake.now(util.io);
                }
            }
        }
    }

    log.log.info("Exiting game", .{});

    // deinit vm manager
    Vm.Manager.deinit();

    log.log.debug("VmManager deinit", .{});

    // deinit the current state
    game_states.getPtr(current_state).deinit();

    if (LogoutState.unloader) |*ul|
        ul.run();

    LogoutState.unloader = null;

    log.log.debug("LogoutState deinit", .{});

    // free crash state bc game can no longer crash
    allocator.destroy(gs_crash);

    log.log.debug("Game crash deinit", .{});

    // deinit sb
    SpriteBatch.global.deinit();

    log.log.debug("global SpriteBatch deinit", .{});
}

test {
    _ = util;
    _ = system;
}

comptime {
    _ = wio;
}
