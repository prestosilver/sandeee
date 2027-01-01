const std = @import("std");

const drawers = @import("../drawers.zig");
const windows = @import("../windows.zig");
const system = @import("../system.zig");
const events = @import("../events.zig");
const util = @import("../util.zig");
const math = @import("../math.zig");

const Color = math.Color;
const Size = math.Size;
const Vec2 = math.Vec2;
const Vec3 = math.Vec3;
const Rect = math.Rect;

const ShaderManager = util.ShaderManager;
const FontManager = util.FontManager;
const SpriteBatch = util.SpriteBatch;
const VertArray = util.VertArray;
const Texture = util.Texture;
const Shader = util.Shader;
const Font = util.Font;
const Eln = util.Eln;
const allocator = util.allocator;
const graphics = util.Graphics;

const Shell = system.Shell;
const files = system.files;
const Config = system.Config;

const EventManager = events.EventManager;
const window_events = events.windows;

const Window = drawers.Window;
const Sprite = drawers.Sprite;
const Popup = drawers.Popup;

const TOTAL_SPRITES = 13.0;

const TEX_SIZE = 32;
const ICON_SIZE = 64;
const ICON_SPACE = 3;

pub const BarData = struct {
    screendims: *const Size,
    height: f32,
    btn_active: bool = false,
    btns: i32 = 0,
    shell: Shell,

    pub fn drawName(self: *BarData, logoSprite: *Sprite, window_list: *const std.ArrayList(*Window)) !void {
        var pos = Rect{ .x = self.height, .y = self.screendims.h - self.height + 12, .w = self.screendims.w + self.height, .h = self.height };

        const font = FontManager.get(.static(.main)).?;
        const shader = ShaderManager.get(.static(.base)).?;

        try font.draw(.{
            .text = "APPS",
            .pos = pos.location(),
        });

        const ts = std.Io.Clock.real.now(util.io).toSeconds();
        const hours = @as(i64, @intCast(@as(u64, @intCast(ts)) / std.time.s_per_hour)) - (Config.getInt("hours_offset") orelse 0);
        const mins = @as(i64, @intCast(@as(u64, @intCast(ts)) / std.time.s_per_min)) - (Config.getInt("minutes_offset") orelse 0);
        const clock_text = try allocator.print("{d: >2}:{d:0>2}", .{
            @as(u8, @intCast(@rem(hours, 24))),
            @as(u8, @intCast(@rem(mins, 60))),
        });
        defer allocator.free(clock_text);

        const clock_size = font.sizeText(.{ .text = clock_text });
        const clock_pos = Vec2{ .x = self.screendims.w - clock_size.w - 10, .y = pos.y };

        try font.draw(.{
            .text = clock_text,
            .pos = clock_pos,
        });

        self.btns = 0;

        for (window_list.items) |window| {
            const title_color: Color = .mix(.black, .white, if (window.data.min) 0.5 else 0.0);

            pos.x = 3 * self.height + 10 + 4 * (self.height * @as(f32, @floatFromInt(window.data.idx)));
            try font.draw(.{
                .text = window.data.contents.props.info.name,
                .pos = pos.location(),
                .wrap = 4 * self.height - 16,
                .maxlines = 1,
                .color = title_color,
            });

            pos.x += 4 * self.height;
            self.btns += 1;
        }

        const apps = try getApps();
        defer allocator.free(apps);

        const total_height: f32 = @floatFromInt(apps.len * (ICON_SIZE + ICON_SPACE));

        if (self.btn_active) {
            logoSprite.data.size.h = total_height;

            try SpriteBatch.global.draw(Sprite, logoSprite, shader, .{ .x = 2, .y = self.screendims.h - total_height - self.height });

            for (apps, 0..) |app, i| {
                const icon_spr: Sprite = if (app.icon) |icn|
                    .override(icn, .{
                        .source = .{ .w = 1, .h = 1 },
                        .size = .{ .w = ICON_SIZE, .h = ICON_SIZE },
                    })
                else
                    .atlas(.static(.err), .{
                        .source = .{ .w = 1, .h = 1 },
                        .size = .{ .w = ICON_SIZE, .h = ICON_SIZE },
                    });
                const height = font.size * 1;
                const y = self.screendims.h - total_height - self.height + (ICON_SIZE + ICON_SPACE) * @as(f32, @floatFromInt(i));
                const text = app.name;
                const textpos = Vec2{ .x = 36 + ICON_SIZE + ICON_SPACE * 2, .y = y + std.math.floor((ICON_SIZE + ICON_SPACE - height) / 2) };
                const iconpos = Rect{ .x = 36, .y = y + 2, .w = ICON_SIZE, .h = ICON_SIZE };

                try SpriteBatch.global.draw(Sprite, &icon_spr, shader, .{ .x = iconpos.x, .y = iconpos.y });

                try font.draw(.{
                    .text = text,
                    .pos = textpos,
                });
            }
        }
    }

    pub fn getApps() ![]const Eln {
        const root = try files.FolderLink.resolve(.root);

        const file = root.getFile("conf/bar.cfg") catch return &.{};
        const apps = try root.getFolder("conf/apps");
        const list = try file.read(null);

        var iter = std.mem.splitScalar(u8, list, '\n');

        var result: std.array_list.Managed(Eln) = .init(allocator);
        defer result.deinit();

        while (iter.next()) |eln_name| {
            const file_name = try std.mem.concat(allocator, u8, &.{ eln_name, ".eln" });
            defer allocator.free(file_name);

            const eln_file = apps.getFile(file_name) catch continue;
            const eln_data = Eln.parse(eln_file) catch continue;
            try result.append(eln_data);
        }

        return result.toOwnedSlice();
    }

    pub fn doClick(self: *BarData, window_list: *std.ArrayList(*Window), pos: Vec2) !bool {
        const btn = Rect{ .y = self.screendims.h - self.height, .w = 3 * self.height, .h = self.height };

        var added = false;

        if (self.screendims.h - self.height <= pos.y) {
            var new_top: ?u32 = null;

            for (window_list.items, 0..) |window, idx| {
                const offset = 3 * self.height + 10 + 4 * (self.height * @as(f32, @floatFromInt(window.data.idx)));

                const button_bounds = Rect{ .x = offset, .y = self.screendims.h - self.height, .w = 4 * self.height, .h = self.height };

                if (button_bounds.contains(pos)) {
                    if (window.data.active or window.data.min) {
                        window.data.min = !window.data.min;
                    }
                    if (window.data.min) {
                        window.data.active = false;
                    } else {
                        window.data.active = true;
                        new_top = @as(u32, @intCast(idx));
                    }
                } else {
                    window.data.active = false;
                }
            }

            if (new_top) |top| {
                var swap = window_list.orderedRemove(@as(usize, @intCast(top)));
                try swap.data.contents.focus();
                window_list.appendAssumeCapacity(swap);
            }
        }

        const apps = try getApps();
        defer allocator.free(apps);

        const total_height: f32 = @floatFromInt(apps.len * (ICON_SIZE + ICON_SPACE));

        if (self.btn_active) {
            for (apps, 0..) |app, i| {
                const y = self.screendims.h - total_height - 2 - self.height + (ICON_SIZE + ICON_SPACE) * @as(f32, @floatFromInt(i));
                const item = Rect{ .x = 36, .y = y, .w = 160, .h = (ICON_SIZE + ICON_SPACE) };
                if (item.contains(pos)) {
                    added = true;
                    self.shell.root = .root;
                    try app.run(&self.shell);
                }
            }
        }

        self.btn_active = !self.btn_active and btn.contains(pos);
        if (!btn.contains(pos)) {
            self.btn_active = false;
        }

        const bnds = Rect{ .y = self.screendims.h - self.height, .w = self.screendims.w, .h = self.height };

        return bnds.contains(pos) or added;
    }

    pub fn submitPopup(_: ?*files.File, _: *anyopaque) !void {
        graphics.gContext.window.setShouldClose(1);
    }

    pub fn getVerts(self: *const BarData, _: Vec3) SpriteBatch.Error!VertArray {
        var result: VertArray = try .capacity(9 * 6 * 2);
        const pos = Rect{ .y = self.screendims.h - self.height, .w = self.screendims.w, .h = self.height };

        try result.appendUiQuad(pos, .{
            .sheet_size = .{ .x = 1, .y = TOTAL_SPRITES },
            .sprite_size = .{ .x = TEX_SIZE, .y = TEX_SIZE },
            .sprite = .{ .y = 0 },
            .draw_scale = 2,
            .borders = .{ .l = 3, .r = 3, .t = 3, .b = 3 },
        });

        const btn = Rect{ .y = self.screendims.h - self.height, .w = 3 * self.height, .h = self.height };

        try result.appendUiQuad(btn, .{
            .sheet_size = .{ .x = 1, .y = TOTAL_SPRITES },
            .sprite_size = .{ .x = TEX_SIZE, .y = TEX_SIZE },
            .sprite = .{ .y = 1 },
            .draw_scale = 2,
            .borders = .{ .l = 6, .r = 6, .t = 6, .b = 6 },
        });

        const icon = Rect{
            .x = btn.x + 3,
            .y = btn.y + 3,
            .w = btn.h - 6,
            .h = btn.h - 6,
        };

        try result.appendQuad(icon, .{ .y = 3.0 / TOTAL_SPRITES, .w = 1, .h = 1.0 / TOTAL_SPRITES }, .{});

        if (self.btn_active) {
            const apps = getApps() catch return result;
            defer allocator.free(apps);

            const total_height: f32 = @floatFromInt(apps.len * (ICON_SIZE + ICON_SPACE));

            const menu = Rect{ .y = self.screendims.h - total_height - 2 - self.height, .w = 300, .h = total_height + 2 };

            try result.appendUiQuad(menu, .{
                .sheet_size = .{ .x = 1, .y = TOTAL_SPRITES },
                .sprite_size = .{ .x = TEX_SIZE, .y = TEX_SIZE },
                .sprite = .{ .y = 4 },
                .draw_scale = 2,
                .borders = .{ .l = 3, .r = 3, .t = 3, .b = 3 },
            });
        }

        for (0..@as(usize, @intCast(self.btns))) |i| {
            const b = Rect{ .x = self.height * @as(f32, @floatFromInt(i * 4 + 3)), .y = self.screendims.h - self.height, .w = 4 * self.height, .h = self.height };

            try result.appendUiQuad(b, .{
                .sheet_size = .{ .x = 1, .y = TOTAL_SPRITES },
                .sprite_size = .{ .x = TEX_SIZE, .y = TEX_SIZE },
                .sprite = .{ .y = 1 },
                .draw_scale = 2,
                .borders = .{ .l = 6, .r = 6, .t = 6, .b = 6 },
            });
        }

        return result;
    }
};

pub const drawer = SpriteBatch.Drawer(BarData);
