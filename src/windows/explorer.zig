const std = @import("std");
const wio = @import("wio");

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
const Size = math.Size;
const Color = math.Color;

const popups = windows.popups;

const ShaderManager = util.ShaderManager;
const FontManager = util.FontManager;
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

    icons: [2]Sprite,
    // selected_sprite: Sprite,
    // back_sprite: Sprite,
    // text_box: [2]Sprite,
    // menubar: Sprite,
    // gray: Sprite,
    shell: Shell,

    // focused: ?u64 = null,

    // hover_idx: ?usize = 0,
    // selected: ?usize = null,
    // icon_data: []const ExplorerIcon = &.{},
    // bnds: Rect = .{ .w = 0, .h = 0 },
    // mousepos: Vec2 = .{},
    items: std.ArrayList(ui.List.Entry) = .empty,

    pub fn populate(self: *Self) !void {
        self.items.clearRetainingCapacity();

        const shell_root = try self.shell.root.resolve();

        var sub_folder = try shell_root.getFolders();
        while (sub_folder) |folder| : (sub_folder = folder.next_sibling) {
            const name = folder.name[shell_root.name.len .. folder.name.len - 1];

            try self.items.append(allocator, .{
                .name = try allocator.dupe(u8, name),
                .icon = self.icons[1],
            });
        }

        var sub_file = try shell_root.getFiles();
        while (sub_file) |file| : (sub_file = file.next_sibling) {
            const parsed = try Eln.parse(file);

            const icon_spr: Sprite = if (parsed.icon) |icon| .override(icon, .{
                .source = .{ .w = 1, .h = 1 },
                .size = .{ .w = 64, .h = 64 },
            }) else self.icons[0];

            const folder_idx = std.mem.lastIndexOf(u8, file.name, "/") orelse 0;

            try self.items.append(allocator, .{
                .name = try allocator.dupe(u8, file.name[(folder_idx + 1)..]),
                .icon = icon_spr,
            });
        }

        self.ui_data.getChild("$/scroll/list").items = self.items.items;
    }

    // pub fn getIcons(self: *Self) ![]const ExplorerIcon {
    //     const shell_root = try self.shell.root.resolve();

    //     var result: std.array_list.Managed(ExplorerIcon) = .init(allocator);
    //     defer result.deinit();

    //     var sub_folder = try shell_root.getFolders();
    //     while (sub_folder) |folder| : (sub_folder = folder.next_sibling) {
    //         const name = folder.name[shell_root.name.len .. folder.name.len - 1];

    //         try result.append(ExplorerIcon{
    //             .name = try allocator.dupe(u8, name),
    //             .launches = try allocator.dupe(u8, name),
    //             .icon = self.icons[1],
    //         });
    //     }

    //     var sub_file = try shell_root.getFiles();
    //     while (sub_file) |file| : (sub_file = file.next_sibling) {
    //         const parsed = try Eln.parse(file);

    //         const icon_spr: Sprite = if (parsed.icon) |icon| .override(icon, .{
    //             .source = .{ .w = 1, .h = 1 },
    //             .size = .{ .w = 64, .h = 64 },
    //         }) else self.icons[0];

    //         const folder_idx = std.mem.lastIndexOf(u8, file.name, "/") orelse 0;

    //         try result.append(ExplorerIcon{
    //             .name = try allocator.dupe(u8, file.name[(folder_idx + 1)..]),
    //             .launches = try allocator.dupe(u8, parsed.launches),
    //             .icon = icon_spr,
    //         });
    //     }

    //     return try allocator.dupe(ExplorerIcon, result.items);
    // }

    pub const ErrorData = struct {
        pub fn ok(_: *align(@alignOf(Self)) const anyopaque) !void {}
    };

    pub fn draw(self: *Self, bnds: *Rect, props: *Window.Data.WindowContents.WindowProps) !void {
        if (props.scroll == null) {
            props.scroll = .{
                .offset_start = 34,
            };
        }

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

        // self.bnds = bnds.*;

        // const shader = ShaderManager.get(.static(.base)).?;

        // var x: f32 = 0;
        // var y: f32 = -props.scroll.?.value + 36;

        // const hidden = Config.getBool("explorer_hidden") orelse false;

        // self.hover_idx = null;
        // for (self.icon_data, 0..) |icon, idx| {
        //     if (icon.name.len == 0) continue;
        //     if (!hidden and icon.name[0] == '_') continue;

        //     const size = font.sizeText(.{
        //         .text = icon.name,
        //         .wrap = 100,
        //     }).w;
        //     const xo = (128 - size) / 2;

        //     if (y + 64 + font.size > 0 and y < bnds.h) {
        //         try font.draw(.{
        //             .text = icon.name,
        //             .pos = .{ .x = bnds.x + x + xo - 14, .y = bnds.y + 64 + y + 6 },
        //             .color = .black,
        //             .wrap = 100,
        //             .maxlines = 1,
        //         });

        //         try SpriteBatch.global.draw(Sprite, &icon.icon, shader, .{ .x = bnds.x + x + 6 + 16, .y = bnds.y + y + 6 });

        //         if (self.selected) |selected| {
        //             if (selected == idx) {
        //                 try SpriteBatch.global.draw(Sprite, &self.selected_sprite, shader, .{ .x = bnds.x + x + 6 + 16, .y = bnds.y + y + 6 });
        //             }
        //         }
        //     }

        //     if ((Rect{ .x = x + 2 + 16, .y = y + 2, .w = 64, .h = 64 }).contains(self.mousepos)) {
        //         self.hover_idx = idx;
        //     }

        //     x += 128;
        //     if (x + 128 > bnds.w) {
        //         y += 72 + font.size;
        //         x = 0;
        //     }
        // }

        // props.scroll.?.maxy = y + 64 + font.size + font.size + props.scroll.?.value - bnds.h;

        // draw menubar
        // self.menubar.data.size.x = bnds.w;
        // try SpriteBatch.global.draw(Sprite, &self.menubar, shader, .{ .x = bnds.x, .y = bnds.y });

        // self.text_box[0].data.size.x = bnds.w - 36;
        // self.text_box[1].data.size.x = bnds.w - 40;
        // try SpriteBatch.global.draw(Sprite, &self.text_box[0], shader, .{ .x = bnds.x + 36, .y = bnds.y + 2 });
        // try SpriteBatch.global.draw(Sprite, &self.text_box[1], shader, .{ .x = bnds.x + 38, .y = bnds.y + 4 });

        // {
        //     const old_scissor = SpriteBatch.global.scissor;
        //     defer SpriteBatch.global.scissor = old_scissor;

        //     SpriteBatch.global.scissor = .{ .x = bnds.x + 42, .y = bnds.y + 4, .w = bnds.w - 4 - 34, .h = 28 };
        //     try font.draw(.{
        //         .text = shell_root.name,
        //         .pos = .{
        //             .x = bnds.x + 42,
        //             .y = bnds.y + 8,
        //         },
        //         .color = .black,
        //     });
        // }

        // try SpriteBatch.global.draw(Sprite, &self.back_sprite, shader, .{ .x = bnds.x + 2, .y = bnds.y + 2 });
    }

    pub fn deinit(self: *Self) void {
        self.shell.deinit();
        for (self.items.items) |item| {
            allocator.free(item.name);
        }
        self.items.deinit(allocator);
        allocator.destroy(self);
    }

    pub fn move(self: *Self, x: f32, y: f32) void {
        self.ui_data.context.mouseMove(.{ .x = x, .y = y });
    }

    pub fn moveResize(self: *Self, bounds: Rect) void {
        self.ui_data.context.resize(.{
            .x = @intFromFloat(bounds.w - 12),
            .y = @intFromFloat(bounds.h - 40),
        });
    }

    pub fn char(self: *Self, char_string: []const u8, _: wio.Modifiers) !void {
        self.ui_data.context.textInput(char_string);
    }

    pub fn click(self: *Self, _: Size, mousepos: Vec2, btn: wio.MouseButton, kind: events.input.ClickKind) !void {
        self.ui_data.context.mouseClick(kind, btn);

        _ = mousepos;
        // if (self.shell.vm != null) return;
        // if (kind == .down or kind == .up) return;

        // const shell_root = try self.shell.root.resolve();

        // if (mousepos.y < 36) {
        //     if ((Rect{ .w = 28, .h = 28 }).contains(mousepos) and
        //         kind == .single and
        //         btn == .left)
        //     {}

        //     return;
        // }

        // if (btn == .left and kind == .single) {
        //     self.selected = self.hover_idx;
        // } else if (btn == .left and kind == .double) {
        //     if (self.hover_idx) |hover_idx| {
        //         const new_path = shell_root.getFolder(self.icon_data[hover_idx].name) catch null;
        //         if (new_path) |path| {
        //             self.shell.root = .link(path);
        //             try self.refresh();
        //             try self.updatePath();
        //             self.selected = null;
        //         } else {
        //             _ = self.shell.runBg(self.icon_data[hover_idx].launches) catch |err| {
        //                 const message = try allocator.print("Couldnt not launch the VM.\n    {s}", .{@errorName(err)});
        //
        //                 const adds = try allocator.create(popups.confirm.PopupConfirm);
        //                 adds.* = .{
        //                     .data = self,
        //                     .message = message,
        //                     .buttons = popups.confirm.PopupConfirm.initButtonsFromStruct(ErrorData),
        //                 };

        //                 try events.EventManager.event_popup_create.send(.{
        //                     .popup = .atlas(.static(.window), .{
        //                         .title = "Error",
        //                         .source = .{ .w = 1, .h = 1 },
        //                         .pos = .initCentered(self.bnds, 350, 125),
        //                         .contents = .init(adds),
        //                     }),
        //                 });
        //             };
        //         }
        //     }

        //     self.selected = null;
        // }
    }

    pub fn updatePath(self: *Self) !void {
        const path_bar: *ui.Input = self.ui_data.getChild("$/menubar/path");
        path_bar.input.clearRetainingCapacity();
        path_bar.input.printAssumeCapacity("{f}", .{self.shell.root});
        path_bar.cursor = @min(path_bar.cursor, path_bar.input.items.len);
        path_bar.sel_end = @min(path_bar.sel_end, path_bar.input.items.len);
        if (path_bar.sel_start) |sel_start|
            path_bar.sel_start = @min(sel_start, path_bar.input.items.len);
    }

    pub fn refresh(self: *Self) !void {
        // for (self.icon_data) |icon| {
        //     allocator.free(icon.name);
        //     allocator.free(icon.launches);
        // }
        // allocator.free(self.icon_data);
        // self.icon_data = try self.getIcons();
        try self.populate();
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

    pub fn key(self: *Self, keycode: wio.Key, mods: wio.Modifiers, down: bool) !void {
        self.ui_data.context.keyEvent(keycode, mods, down);

        if (self.shell.vm != null) return;
        if (!down) return;

        switch (keycode) {
            //.delete => {
            //    if (self.selected != null and (shell_root.getFile(self.icon_data[self.selected.?].name) catch null) != null) {
            //        const adds = try allocator.create(popups.confirm.PopupConfirm);
            //        adds.* = .{
            //            .data = self,
            //            .message = try allocator.dupe(u8, "Are you sure you want to delete this file."),
            //            .buttons = popups.confirm.PopupConfirm.initButtonsFromStruct(confirmData),
            //        };

            //        try events.EventManager.event_popup_create.send(.{
            //            .popup = .atlas(.static(.window), .{
            //                .title = "File Picker",
            //                .source = .{ .w = 1.0, .h = 1.0 },
            //                .pos = .initCentered(self.bnds, 350, 125),
            //                .contents = .init(adds),
            //            }),
            //        });
            //    }
            //},
            //.backspace => try self.goBack(),
            else => {},
        }
    }

    pub fn goBack(self: *Self) !void {
        const shell_root = try self.shell.root.resolve();

        self.shell.root = shell_root.parent orelse .root;
        try self.updatePath();
        try self.refresh();
        // self.selected = null;
    }
};

fn onKeyDown(_: *ui.Element, event: *ui.Context.Event, userdata: *anyopaque) bool {
    const self: *ExplorerData = @ptrCast(@alignCast(userdata));
    _ = self;

    switch (event.data.key.key) {
        // .delete => {
        //     const shell_root = try self.shell.root.resolve();
        //     if (self.selected != null and (shell_root.getFile(self.icon_data[self.selected.?].name) catch null) != null) {
        //         const adds = try allocator.create(popups.confirm.PopupConfirm);
        //         adds.* = .{
        //             .data = self,
        //             .message = try allocator.dupe(u8, "Are you sure you want to delete this file."),
        //             .buttons = popups.confirm.PopupConfirm.initButtonsFromStruct(confirmData),
        //         };

        //         try events.EventManager.event_popup_create.send(.{
        //             .popup = .atlas(.static(.window), .{
        //                 .title = "File Picker",
        //                 .source = .{ .w = 1.0, .h = 1.0 },
        //                 .pos = .initCentered(self.bnds, 350, 125),
        //                 .contents = .init(adds),
        //             }),
        //         });
        //     }
        // },
        // .backspace => self.goBack() catch unreachable,
        else => return false,
    }

    return true;
}

fn onBackClick(_: *ui.Element, _: *ui.Context.Event, userdata: *anyopaque) bool {
    const self: *ExplorerData = @ptrCast(@alignCast(userdata));
    self.goBack() catch unreachable;

    return true;
}

fn onInputSubmit(_: *ui.Element, _: *ui.Context.Event, userdata: *anyopaque) bool {
    const self: *ExplorerData = @ptrCast(@alignCast(userdata));
    const path_bar: *ui.Input = self.ui_data.getChild("$/menubar/path");

    const root = files.FolderLink.root.resolve() catch unreachable;
    if (root.getFolder(path_bar.input.items)) |new_root| {
        self.shell.root = .link(new_root);

        self.refresh() catch unreachable;
        self.updatePath() catch unreachable;
    } else |_| {}

    return true;
}

pub fn init() !Window.Data.WindowContents {
    const self = try allocator.create(ExplorerData);

    self.* = .{
        .icons = undefined,
        .shell = .{
            .root = .home,
            .vm = null,
        },
    };
    self.ui_data.init(
        &SpriteBatch.global,
        ShaderManager.get(.static(.base)).?,
        FontManager.get(.static(.main)).?,
        ShaderManager.get(.static(.font)).?,
        .{ .x = 600, .y = 350 },
    );
    try self.ui_data.getElem("$").onEvent(.resize, ui.Element.Handlers.resizeWithMax, undefined);
    try self.ui_data.getElem("$").onEvent(.key_down, onKeyDown, self);
    try self.ui_data.getElem("$/menubar/back").onEvent(.mouse_click, onBackClick, self);
    try self.ui_data.getElem("$/menubar/path").onEvent(.submit, onInputSubmit, self);

    for (self.icons, 0..) |_, idx| {
        const i = @as(f32, @floatFromInt(idx));

        self.icons[idx] = .atlas(.static(.big_icons), .{
            .source = .{ .x = i / 8.0, .y = 0.0 / 8.0, .w = 1.0 / 8.0, .h = 1.0 / 8.0 },
            .size = .{ .w = 64, .h = 64 },
        });
    }

    try self.refresh();
    try self.updatePath();

    return Window.Data.WindowContents.init(self, "explorer", "Files", .white);
}
