const std = @import("std");
const glfw = @import("glfw");

const windows = @import("../windows.zig");
const drawers = @import("../drawers.zig");
const system = @import("../system.zig");
const events = @import("../events.zig");
const math = @import("../math.zig");
const util = @import("../util.zig");
const data = @import("../data.zig");
const ui = @import("../ui.zig");

const Window = drawers.Window;
const Sprite = drawers.Sprite;
const Popup = drawers.Popup;

const Rect = math.Rect;
const Vec2 = math.Vec2;
const Color = math.Color;

const popups = windows.popups;

const SpriteBatch = util.SpriteBatch;
const VertArray = util.VertArray;
const Texture = util.Texture;
const Shader = util.Shader;
const Font = util.Font;
const Eln = util.Eln;
const allocator = util.allocator;
const graphics = util.graphics;
const log = util.log;

const Opener = system.Opener;
const Shell = system.Shell;
const config = system.config;
const files = system.files;

const EventManager = events.EventManager;
const window_events = events.windows;
const system_events = events.system;

pub const ExplorerData = struct {
    const ExplorerIcon = struct {
        name: []const u8,
        launches: []const u8,
        icon: Sprite,
    };

    const Self = @This();

    ui_data: ui.Context.Wrapper(@import("explorer.zon")) = undefined,

    shader: *Shader,
    icons: [2]Sprite,
    selected_sprite: Sprite,
    back_sprite: Sprite,
    text_box: [2]Sprite,
    menubar: Sprite,
    gray: Sprite,
    shell: Shell,

    focused: ?u64 = null,

    hover_idx: ?usize = 0,
    selected: ?usize = null,
    icon_data: []const ExplorerIcon = &.{},
    bnds: Rect = .{ .w = 0, .h = 0 },
    mousepos: Vec2 = .{},

    pub fn getIcons(self: *Self) ![]const ExplorerIcon {
        const shell_root = try self.shell.root.resolve();

        var result: std.array_list.Managed(ExplorerIcon) = .init(allocator);
        defer result.deinit();

        var sub_folder = try shell_root.getFolders();
        while (sub_folder) |folder| : (sub_folder = folder.next_sibling) {
            const name = folder.name[shell_root.name.len .. folder.name.len - 1];

            try result.append(ExplorerIcon{
                .name = try allocator.dupe(u8, name),
                .launches = try allocator.dupe(u8, name),
                .icon = self.icons[1],
            });
        }

        var sub_file = try shell_root.getFiles();
        while (sub_file) |file| : (sub_file = file.next_sibling) {
            const parsed = try Eln.parse(file);

            const icon_spr: Sprite = if (parsed.icon) |icon| .override(icon, .{
                .source = .{ .w = 1, .h = 1 },
                .size = .{ .x = 64, .y = 64 },
            }) else self.icons[0];

            const folder_idx = std.mem.lastIndexOf(u8, file.name, "/") orelse 0;

            try result.append(ExplorerIcon{
                .name = try allocator.dupe(u8, file.name[(folder_idx + 1)..]),
                .launches = try allocator.dupe(u8, parsed.launches),
                .icon = icon_spr,
            });
        }

        return try allocator.dupe(ExplorerIcon, result.items);
    }

    pub const ErrorData = struct {
        pub fn ok(_: *align(@alignOf(Self)) const anyopaque) !void {}
    };

    pub fn draw(self: *Self, font_shader: *Shader, bnds: *Rect, font: *Font, props: *Window.Data.WindowContents.WindowProps) !void {
        if (props.scroll == null) {
            props.scroll = .{
                .offset_start = 34,
            };
        }

        self.bnds = bnds.*;

        self.ui_data.context.font_shader = font_shader;
        self.ui_data.context.font = font;

        self.ui_data.context.arrange();
        self.ui_data.context.draw(bnds.getCorner(.top_left));

        const shell_root = try self.shell.root.resolve();

        try props.setTitle(shell_root.name);

        if (self.shell.vm != null) {
            const result = self.shell.getVMResult() catch null;
            if (result) |result_data| {
                allocator.free(result_data.data);
            }
        }

        var x: f32 = 0;
        var y: f32 = -props.scroll.?.value + 36;

        const hidden = config.SettingManager.instance.getBool("explorer_hidden") orelse false;

        self.hover_idx = null;
        for (self.icon_data, 0..) |icon, idx| {
            if (icon.name.len == 0) continue;
            if (!hidden and icon.name[0] == '_') continue;

            const size = font.sizeText(.{
                .text = icon.name,
                .wrap = 100,
            }).x;
            const xo = (128 - size) / 2;

            if (y + 64 + font.size > 0 and y < bnds.h) {
                try font.draw(.{
                    .shader = font_shader,
                    .text = icon.name,
                    .pos = .{ .x = bnds.x + x + xo - 14, .y = bnds.y + 64 + y + 6 },
                    .color = .black,
                    .wrap = 100,
                    .maxlines = 1,
                });

                try SpriteBatch.global.draw(Sprite, &icon.icon, self.shader, .{ .x = bnds.x + x + 6 + 16, .y = bnds.y + y + 6 });

                if (self.selected) |selected| {
                    if (selected == idx) {
                        try SpriteBatch.global.draw(Sprite, &self.selected_sprite, self.shader, .{ .x = bnds.x + x + 6 + 16, .y = bnds.y + y + 6 });
                    }
                }
            }

            if ((Rect{ .x = x + 2 + 16, .y = y + 2, .w = 64, .h = 64 }).contains(self.mousepos)) {
                self.hover_idx = idx;
            }

            x += 128;
            if (x + 128 > bnds.w) {
                y += 72 + font.size;
                x = 0;
            }
        }

        props.scroll.?.maxy = y + 64 + font.size + font.size + props.scroll.?.value - bnds.h;

        // draw menubar
        // self.menubar.data.size.x = bnds.w;
        // try SpriteBatch.global.draw(Sprite, &self.menubar, self.shader, .{ .x = bnds.x, .y = bnds.y });

        // self.text_box[0].data.size.x = bnds.w - 36;
        // self.text_box[1].data.size.x = bnds.w - 40;
        // try SpriteBatch.global.draw(Sprite, &self.text_box[0], self.shader, .{ .x = bnds.x + 36, .y = bnds.y + 2 });
        // try SpriteBatch.global.draw(Sprite, &self.text_box[1], self.shader, .{ .x = bnds.x + 38, .y = bnds.y + 4 });

        // {
        //     const old_scissor = SpriteBatch.global.scissor;
        //     defer SpriteBatch.global.scissor = old_scissor;

        //     SpriteBatch.global.scissor = .{ .x = bnds.x + 42, .y = bnds.y + 4, .w = bnds.w - 4 - 34, .h = 28 };
        //     try font.draw(.{
        //         .shader = font_shader,
        //         .text = shell_root.name,
        //         .pos = .{
        //             .x = bnds.x + 42,
        //             .y = bnds.y + 8,
        //         },
        //         .color = .black,
        //     });
        // }

        // try SpriteBatch.global.draw(Sprite, &self.back_sprite, self.shader, .{ .x = bnds.x + 2, .y = bnds.y + 2 });
    }

    pub fn deinit(self: *Self) void {
        self.shell.deinit();
        for (self.icon_data) |icon| {
            allocator.free(icon.name);
            allocator.free(icon.launches);
        }
        allocator.free(self.icon_data);
        allocator.destroy(self);
    }

    pub fn move(self: *Self, x: f32, y: f32) void {
        self.ui_data.context.mouseMove(.{ .x = x, .y = y });
        self.mousepos = .{ .x = x, .y = y };
    }

    pub fn moveResize(self: *Self, bounds: Rect) void {
        self.ui_data.context.resize(.{
            .x = @intFromFloat(bounds.w - 12),
            .y = @intFromFloat(bounds.h - 40),
        });
    }

    pub fn char(self: *Self, char_string: []const u8, _: i32) !void {
        self.ui_data.context.textInput(char_string);
    }

    pub fn click(self: *Self, _: Vec2, mousepos: Vec2, btn: i32, kind: events.input.ClickKind) !void {
        self.ui_data.context.mouseClick(kind, btn);

        if (self.shell.vm != null) return;
        if (kind == .down or kind == .up) return;

        const shell_root = try self.shell.root.resolve();

        if (mousepos.y < 36) {
            if ((Rect{ .w = 28, .h = 28 }).contains(mousepos) and
                kind == .single and
                btn == 0)
            {}

            return;
        }

        if (btn == 0 and kind == .single) {
            self.selected = self.hover_idx;
        } else if (btn == 0 and kind == .double) {
            if (self.hover_idx) |hover_idx| {
                const new_path = shell_root.getFolder(self.icon_data[hover_idx].name) catch null;
                if (new_path) |path| {
                    self.shell.root = .link(path);
                    try self.refresh();
                    self.selected = null;
                } else {
                    _ = self.shell.runBg(self.icon_data[hover_idx].launches) catch |err| {
                        const message = try allocator.print("Couldnt not launch the VM.\n    {s}", .{@errorName(err)});

                        const adds = try allocator.create(popups.confirm.PopupConfirm);
                        adds.* = .{
                            .data = self,
                            .message = message,
                            .buttons = popups.confirm.PopupConfirm.initButtonsFromStruct(ErrorData),
                            .shader = self.shader,
                        };

                        try events.EventManager.event_popup_create.send(.{
                            .popup = .atlas("win", .{
                                .title = "Error",
                                .source = .{ .w = 1, .h = 1 },
                                .pos = .initCentered(self.bnds, 350, 125),
                                .contents = .init(adds),
                            }),
                        });
                    };
                }
            }

            self.selected = null;
        }
    }

    pub fn refresh(self: *Self) !void {
        for (self.icon_data) |icon| {
            allocator.free(icon.name);
            allocator.free(icon.launches);
        }
        allocator.free(self.icon_data);
        self.icon_data = try self.getIcons();
    }

    pub const confirmData = struct {
        pub fn yes(popup_data: *align(@alignOf(Self)) const anyopaque) !void {
            const self = @as(*const Self, @ptrCast(popup_data));

            const shell_root = try self.shell.root.resolve();

            shell_root.removeFile(self.icon_data[self.selected.?].name) catch |err| {
                switch (err) {
                    error.FileNotFound => return,
                    else => return err,
                }
            };
        }

        pub fn no(_: *align(@alignOf(Self)) const anyopaque) !void {}
    };

    pub fn key(self: *Self, keycode: i32, mods: i32, down: bool) !void {
        self.ui_data.context.keyEvent(keycode, mods, down);

        if (self.shell.vm != null) return;
        if (!down) return;

        const shell_root = try self.shell.root.resolve();

        switch (keycode) {
            glfw.KeyDelete => {
                if (self.selected != null and (shell_root.getFile(self.icon_data[self.selected.?].name) catch null) != null) {
                    const adds = try allocator.create(popups.confirm.PopupConfirm);
                    adds.* = .{
                        .data = self,
                        .message = try allocator.dupe(u8, "Are you sure you want to delete this file."),
                        .buttons = popups.confirm.PopupConfirm.initButtonsFromStruct(confirmData),
                        .shader = self.shader,
                    };

                    try events.EventManager.event_popup_create.send(.{
                        .popup = .atlas("win", .{
                            .title = "File Picker",
                            .source = .{ .w = 1.0, .h = 1.0 },
                            .pos = .initCentered(self.bnds, 350, 125),
                            .contents = .init(adds),
                        }),
                    });
                }
            },
            glfw.KeyBackspace => try self.goBack(),
            else => {},
        }
    }

    pub fn goBack(self: *Self) !void {
        const shell_root = try self.shell.root.resolve();

        self.shell.root = shell_root.parent orelse .root;
        try self.refresh();
        self.selected = null;
    }
};

fn onBackClick(_: *ui.Element, _: *ui.Context.Event, userdata: *anyopaque) bool {
    const self: *ExplorerData = @ptrCast(@alignCast(userdata));
    self.goBack() catch unreachable;

    log.info("Fdsa", .{});

    return true;
}

pub fn init(shader: *Shader) !Window.Data.WindowContents {
    const self = try allocator.create(ExplorerData);

    self.* = .{
        .gray = .atlas("ui", .{
            .source = .{ .x = 3.0 / 8.0, .y = 4.0 / 8.0, .w = 1.0 / 8.0, .h = 1.0 / 8.0 },
            .size = .{ .x = 72.0, .y = 72.0 },
        }),
        .menubar = .atlas("ui", .{
            .source = .{ .x = 4.0 / 8.0, .y = 0.0 / 8.0, .w = 1.0 / 8.0, .h = 4.0 / 8.0 },
            .size = .{ .y = 40.0 },
        }),
        .text_box = .{
            .atlas("ui", .{
                .source = .{ .x = 2.0 / 8.0, .y = 3.0 / 8.0, .w = 1.0 / 8.0, .h = 1.0 / 8.0 },
                .size = .{ .x = 2.0, .y = 32.0 },
            }),
            .atlas("ui", .{
                .source = .{ .x = 3.0 / 8.0, .y = 3.0 / 8.0, .w = 1.0 / 8.0, .h = 1.0 / 8.0 },
                .size = .{ .x = 2.0, .y = 28.0 },
            }),
        },
        .icons = undefined,
        .back_sprite = .atlas("icons", .{
            .source = .{ .x = 3.0 / 8.0, .y = 0.0 / 8.0, .w = 1.0 / 8.0, .h = 1.0 / 8.0 },
            .size = .{ .x = 32, .y = 32 },
        }),
        .selected_sprite = .atlas("big_icons", .{
            .source = .{ .x = 2.0 / 8.0, .y = 0.0 / 8.0, .w = 1.0 / 8.0, .h = 1.0 / 8.0 },
            .size = .{ .x = 64, .y = 64 },
        }),
        .shader = shader,
        .shell = .{
            .root = .home,
            .vm = null,
        },
    };
    self.ui_data.init(
        &SpriteBatch.global,
        shader,
        undefined,
        undefined,
        .{ .x = 600, .y = 350 },
    );
    try self.ui_data.getElem("$").onEvent(.resize, ui.Element.Handlers.resizeWithMax, undefined);
    try self.ui_data.getElem("$/menubar/back").onEvent(.mouse_click, onBackClick, self);

    for (self.icons, 0..) |_, idx| {
        const i = @as(f32, @floatFromInt(idx));

        self.icons[idx] = .atlas("big_icons", .{
            .source = .{ .x = i / 8.0, .y = 0.0 / 8.0, .w = 1.0 / 8.0, .h = 1.0 / 8.0 },
            .size = .{ .x = 64, .y = 64 },
        });
    }

    try self.refresh();

    return Window.Data.WindowContents.init(self, "explorer", "Files", .white);
}
