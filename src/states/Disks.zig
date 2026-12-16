const builtin = @import("builtin");
const options = @import("options");
const std = @import("std");
const wio = @import("wio");

const drawers = @import("../drawers.zig");
const windows = @import("../windows.zig");
const loaders = @import("../loaders.zig");
const system = @import("../system.zig");
const events = @import("../events.zig");
const states = @import("../states.zig");
const math = @import("../math.zig");
const util = @import("../util.zig");
const data = @import("../data.zig");

const Color = math.Color;
const Size = math.Size;
const Rect = math.Rect;
const Vec2 = math.Vec2;
const Vec3 = math.Vec3;

const Sprite = drawers.Sprite;

const files = system.files;

const ShaderManager = util.ShaderManager;
const SpriteBatch = util.SpriteBatch;
const DiskSorter = util.DiskSorter;
const Shader = util.Shader;
const Font = util.Font;
const allocator = util.allocator;
const graphics = util.graphics;
const storage = util.storage;
const audio = util.audio;
const log = util.log;

const EventManager = events.EventManager;
const system_events = events.system;

const strings = data.strings;

const Recovery = states.Recovery;

const GSDisks = @This();

const TEXT_COLOR: Color = .gray(0.75);
const TOTAL_LINES = 10;

const DISK_LIST = "0123456789ABCDEF";

pub var autoload_disk: ?[]const u8 = null;
pub var autorecover_disk: ?[]const u8 = null;

face: *Font,
logo_sprite: Sprite,
disk: *?[]u8,
blip_sound: *audio.Sound,
select_sound: *audio.Sound,

remaining: f32 = 10,
sel: usize = 0,
auto: bool = true,
disks: std.array_list.Managed([]const u8) = .init(allocator),
start: usize = 0,

pub fn setup(self: *GSDisks) !void {
    graphics.Context.instance.color = .black;

    self.sel = 0;
    self.auto = true;
    self.remaining = 10;
    self.disks.clearAndFree();

    var disks_dir = try std.Io.Dir.cwd().openDir(util.io, "disks", .{
        .iterate = true,
    });
    defer disks_dir.close(util.io);

    var iter = disks_dir.iterate();
    while (try iter.next(util.io)) |item| {
        if (!std.mem.endsWith(u8, item.name, ".eee")) continue;

        const entry = try allocator.dupe(u8, item.name);

        try self.disks.append(entry);
    }

    std.sort.insertion([]const u8, self.disks.items, DiskSorter{
        .disks_dir = &disks_dir,
    }, DiskSorter.sort);

    for (self.disks.items, 0..) |_, idx| {
        const copy = self.disks.items[idx];
        defer allocator.free(copy);

        const ch = if (idx < DISK_LIST.len) DISK_LIST[idx] else ' ';

        self.disks.items[idx] = try allocator.print("{c} {s}", .{ ch, copy });
    }

    try self.disks.append("N New Disk");
    if (self.disks.items.len > 1)
        try self.disks.append("R Recovery");
    try self.disks.append("X Quit");
}

pub fn deinit(self: *GSDisks) void {
    if (self.disks.items.len > 2) {
        for (self.disks.items[0 .. self.disks.items.len - 3]) |item| {
            allocator.free(item);
        }
    }

    self.disks.clearAndFree();
}

pub fn update(self: *GSDisks, dt: f32) !void {
    if (autoload_disk) |load| {
        if (autorecover_disk) |recover| {
            try files.Folder.recoverDisk(load, recover, false);
        }

        self.disk.* = try allocator.dupe(u8, load);

        try events.EventManager.event_state_change.send(.{ .target_state = .loading });

        return;
    }

    if (self.auto) self.remaining -= dt;

    if (self.remaining <= 0) {
        try self.select_sound.play();
        self.disk.* = null;

        if (self.disks.items.len > 2) {
            if (self.sel < self.disks.items.len - 2) {
                const sel = self.disks.items[self.sel];

                self.disk.* = try allocator.dupe(u8, sel[2..]);
            }

            if (self.sel == self.disks.items.len - 1) {
                // glfw.setWindowShouldClose(graphics.Context.instance.window, true);
                // TODO: quit game
            } else if (self.sel == self.disks.items.len - 2) {
                try events.EventManager.event_state_change.send(.{ .target_state = .recovery });
            } else if (self.sel == self.disks.items.len - 3) {
                try events.EventManager.event_state_change.send(.{ .target_state = .installer });
            } else {
                try events.EventManager.event_state_change.send(.{ .target_state = .loading });
            }
        } else {
            if (self.sel == 0) {
                try events.EventManager.event_state_change.send(.{ .target_state = .installer });
            } else {
                // TODO: glfw.setWindowShouldClose(graphics.Context.instance.window, true);
            }
            return;
        }
    }
}

pub fn draw(self: *GSDisks, _: Size) !void {
    var pos = Vec2{ .x = 100, .y = 100 };
    var line_buf: [256]u8 = undefined;

    const shader = ShaderManager.get("base").?;

    try SpriteBatch.global.draw(Sprite, &self.logo_sprite, shader, .{ .x = pos.x, .y = pos.y });
    pos.y += self.logo_sprite.data.size.h;

    {
        const line = if (self.auto)
            try std.mem.print(&line_buf, "{s}\nFor SandEEE v_{s}\nBooting to default in {}s", .{ strings.BOOTEEE_VERSION_TEXT, strings.SANDEEE_VERSION_TEXT, @as(i32, @intFromFloat(self.remaining + 0.5)) })
        else
            try std.mem.print(&line_buf, "{s}\nFor SandEEE v_{s}\nAutoboot canceled", .{ strings.BOOTEEE_VERSION_TEXT, strings.SANDEEE_VERSION_TEXT });

        try self.face.draw(.{
            .text = line,
            .wrap = graphics.Context.instance.size.w - 200,
            .pos = pos,
            .color = TEXT_COLOR,
        });

        pos.y += self.face.sizeText(.{
            .text = line,
            .wrap = graphics.Context.instance.size.w - 200,
        }).h;
    }

    try self.face.draw(.{
        .text = "Select a disk",
        .pos = pos,
        .color = TEXT_COLOR,
    });
    pos.y += self.face.size * 1;

    if (self.disks.items.len != 0) {
        for (self.disks.items[self.start..@min(self.start + TOTAL_LINES, self.disks.items.len)], self.start..) |disk, idx| {
            const line = try std.mem.print(&line_buf, "  {s}", .{disk});
            if (idx == self.sel) {
                line[0] = '>';
            }

            try self.face.draw(.{
                .text = line,
                .pos = pos,
                .color = TEXT_COLOR,
            });
            pos.y += self.face.size * 1;
        }
    }
}

pub fn keypress(self: *GSDisks, key: wio.Key, _: wio.Modifiers, down: bool) !void {
    if (!down) return;

    self.auto = false;
    switch (key) {
        .enter => {
            self.remaining = 0;
        },
        .down => {
            if (self.sel < self.disks.items.len - 1) {
                if (self.sel + 1 == self.start + TOTAL_LINES - 1) {
                    self.start += 1;
                }
                self.sel += 1;
                try self.blip_sound.play();
            }
        },
        .up => {
            if (self.sel > 0) {
                if (self.sel - 1 == self.start) {
                    if (self.start > 0)
                        self.start -= 1;
                }

                self.sel -= 1;
                try self.blip_sound.play();
            }
        },
        else => {
            const name = @tagName(key);
            for (self.disks.items, 0..) |disk, idx| {
                if (std.ascii.toUpper(name[0]) == disk[0]) {
                    self.sel = idx;
                    self.remaining = 0;
                }
            }
        },
    }

    return;
}
