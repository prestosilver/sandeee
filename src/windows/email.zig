const std = @import("std");
const wio = @import("wio");
const builtin = @import("builtin");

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
const Texture = util.Texture;
const Shader = util.Shader;
const Font = util.Font;
const allocator = util.allocator;
const log = util.log;

const Vm = system.Vm;
const Mail = system.Mail;
const files = system.files;

const EventManager = events.EventManager;
const ClickKind = events.input.ClickKind;
const window_events = events.windows;

const strings = data.strings;

// TODO: remove var
pub var notif: Sprite = undefined;

const EmailData = struct {
    const Self = @This();

    ui_data: ui.Context.Wrapper(@import("email.zon")) = undefined,

    backbg: Sprite,
    reply: Sprite,
    divx: Sprite,
    dive: Sprite,
    back: Sprite,
    sel: Sprite,
    text_box: [2]Sprite,
    button: [2]Sprite,

    shader: *Shader,

    scroll_top: bool = false,
    box: usize = 0,
    viewing: ?*Mail.Email = null,
    selected: ?*Mail.Email = null,
    offset: *f32 = undefined,
    rowsize: f32 = 0,
    bnds: Rect = .{ .w = 0, .h = 0 },

    login: ?[]const u8 = null,

    emails: std.ArrayList(ui.List.Entry) = .empty,
    boxes: std.ArrayList(ui.List.Entry) = .empty,

    pub fn draw(self: *Self, bnds: *Rect, props: *Window.Data.WindowContents.WindowProps) !void {
        self.bnds = bnds.*;

        props.clear_color = .gray(0.75);

        self.ui_data.context.animationTick(1.0 / 60.0);
        self.ui_data.context.arrange();
        self.ui_data.context.draw(bnds.getCorner(.top_left));

        // if (self.login == null) {
        //     return;
        // }

        // props.clear_color = .white;

        // if (props.scroll == null) {
        //     props.scroll = .{
        //         .offset_start = 0,
        //     };
        // }

        // self.offset = &props.scroll.?.value;

        // if (self.scroll_top) {
        //     props.scroll.?.value = 0;
        //     self.scroll_top = false;
        // }

        // props.scroll.?.offset_start = if (self.viewing == null) 0 else 38;

        // self.divx.data.size.y = bnds.h;

        // try SpriteBatch.global.draw(Sprite, &self.divx, self.shader, .{ .x = bnds.x + 100, .y = bnds.y });

        // self.dive.data.size.x = bnds.w - 102;

        // if (self.viewing == null) {
        //     var y: f32 = bnds.y + 4.0 - props.scroll.?.value;

        //     for (mail.EmailManager.instance.emails.items) |*email| {
        //         var inbox = false;

        //         if (std.mem.eql(u8, email.from, self.login.?)) {
        //             inbox = true;

        //             if (self.box != mail.EmailManager.instance.boxes.items.len - 1) continue;
        //         } else if (email.box != self.box) continue;
        //         var color: Color = .black;
        //         if (builtin.mode == .debug) {
        //             if (!mail.EmailManager.instance.getEmailVisible(email, self.login.?)) color.a = 0.5;
        //         } else {
        //             if (!mail.EmailManager.instance.getEmailVisible(email, self.login.?)) continue;
        //         }

        //         const text = try allocator.print("{s} - {s}", .{ email.from, email.subject });
        //         defer allocator.free(text);

        //         if (email.is_complete or inbox) {
        //             try font.draw(.{
        //                 .text = strings.CHECK,
        //                 .pos = .{ .x = bnds.x + 108, .y = y - 2 },
        //                 .color = .green,
        //             });
        //         }

        //         try font.draw(.{
        //             .text = text,
        //             .pos = .{ .x = bnds.x + 108 + 20, .y = y - 2 },
        //             .color = color,
        //             .wrap = bnds.w - 108 - 20 - 20,
        //             .maxlines = 1,
        //         });

        //         if (self.selected != null and email == self.selected.?) {
        //             self.sel.data.size.x = bnds.w - 102;
        //             self.sel.data.size.y = font.size + 8 - 2;

        //             try SpriteBatch.global.draw(Sprite, &self.sel, self.shader, .{ .x = bnds.x + 102, .y = y - 4 });
        //         }

        //         try SpriteBatch.global.draw(Sprite, &self.dive, self.shader, .{ .x = bnds.x + 102, .y = y + font.size + 2 });

        //         y += font.size + 8;
        //     }

        //     self.rowsize = font.size + 8;

        //     props.scroll.?.maxy = y - bnds.y - bnds.h + props.scroll.?.value - 6;
        // } else {
        //     self.backbg.data.size.x = bnds.w - 102;

        //     try SpriteBatch.global.draw(Sprite, &self.backbg, self.shader, .{ .x = bnds.x + 102, .y = bnds.y - 2 });
        //     try SpriteBatch.global.draw(Sprite, &self.reply, self.shader, .{ .x = bnds.x + 104, .y = bnds.y });
        //     try SpriteBatch.global.draw(Sprite, &self.back, self.shader, .{ .x = bnds.x + 144, .y = bnds.y });

        //     const email = self.viewing.?;

        //     const from = try allocator.print("from: {s}", .{email.from});
        //     defer allocator.free(from);
        //     try font.draw(.{
        //         .text = from,
        //         .pos = .{ .x = bnds.x + 108, .y = bnds.y + 44 },
        //     });

        //     const subject = try allocator.print("subject: {s}", .{email.subject});
        //     defer allocator.free(subject);
        //     try font.draw(.{
        //         .text = subject,
        //         .pos = .{ .x = bnds.x + 108, .y = bnds.y + 44 + font.size },
        //     });

        //     const y = bnds.y + 44 + font.size * 2 - props.scroll.?.value;

        //     try SpriteBatch.global.draw(Sprite, &self.dive, self.shader, .{ .x = bnds.x + 102, .y = bnds.y + 44 + font.size * 2 });

        //     {
        //         const old_scissor = SpriteBatch.global.scissor;
        //         defer SpriteBatch.global.scissor = old_scissor;

        //         SpriteBatch.global.scissor.?.y = bnds.y + 48 + font.size * 2;
        //         SpriteBatch.global.scissor.?.h = bnds.h - 48 - font.size * 2;

        //         try font.draw(.{
        //             .text = email.contents,
        //             .pos = .{ .x = bnds.x + 108, .y = y + 2 },
        //             .wrap = bnds.w - 116.0 - 20,
        //         });
        //     }

        //     props.scroll.?.maxy = font.sizeText(.{
        //         .text = email.contents,
        //         .wrap = bnds.w - 116.0 - 20,
        //     }).y;
        // }

        // for (mail.EmailManager.instance.boxes.items, 0..) |box, idx| {
        //     if (idx == self.box) {
        //         const text = try allocator.print("{s} {d:0>3}%", .{ box[0..@min(3, box.len)], mail.EmailManager.instance.getPc(idx) });
        //         defer allocator.free(text);

        //         try font.draw(.{
        //             .text = text,
        //             .pos = .{
        //                 .x = bnds.x + 2,
        //                 .y = bnds.y + font.size * @as(f32, @floatFromInt(idx)),
        //             },
        //         });
        //     } else {
        //         try font.draw(.{
        //             .text = box,
        //             .pos = .{
        //                 .x = bnds.x + 2,
        //                 .y = bnds.y + font.size * @as(f32, @floatFromInt(idx)),
        //             },
        //         });
        //     }
        // }

        // self.sel.data.size.x = 100;
        // self.sel.data.size.y = font.size;

        // try SpriteBatch.global.draw(Sprite, &self.sel, self.shader, .{ .x = bnds.x, .y = bnds.y + font.size * @as(f32, @floatFromInt(self.box)) });
    }

    pub fn submitFile(self: *Self) !void {
        const home = try files.FolderLink.resolve(.home);

        const adds = try allocator.create(popups.filepick.PopupFilePick);
        adds.* = .{
            .path = .fromOwnedSlice(allocator, try allocator.dupe(u8, home.name)),
            .data = self,
            .submit = @ptrCast(&submit),
        };

        try events.EventManager.event_popup_create.send(.{
            .popup = .atlas(.static(.window), .{
                .title = "Send Attachment",
                .source = .{ .w = 1, .h = 1 },
                .pos = .initCentered(self.bnds, 350, 125),
                .contents = .init(adds),
            }),
        });
    }

    pub fn key(self: *Self, keycode: wio.Key, mods: wio.Modifiers, down: bool) !void {
        self.ui_data.context.keyEvent(keycode, mods, down);
    }

    // TODO: reimplement old
    pub fn submit_thread(conts: []const u8, cond: []const u8, good: *bool) !void {
        const idx = std.mem.indexOf(u8, cond, "=") orelse cond.len - 1;
        const name = cond[0..idx];
        if (std.mem.eql(u8, name, "conts")) {
            const target_text = cond[idx + 1 ..];
            const target_conts = std.mem.trim(u8, conts, &.{'\n'});

            good.* = std.ascii.eqlIgnoreCase(target_text, target_conts);
        } // else if (std.mem.eql(u8, name, "input")) {
        // input.clearAndFree();
        // try input.appendSlice(cond[idx + 1 ..]);
        // } else if (std.mem.eql(u8, name, "libfn")) {
        //     libfn = cond[idx + 1 ..];
        // }
        else if (std.mem.eql(u8, name, "runs")) {
            const target_text = cond[idx + 1 ..];

            // if (libfn) |fnname| {
            //     if (!std.mem.startsWith(u8, conts, "elib")) return;
            //     var library_idx: usize = 7;
            //     var start_idx: usize = 256 * @as(usize, @intCast(conts[4])) + @as(usize, @intCast(conts[5]));

            //     for (0..@as(usize, @intCast(conts[6]))) |_| {
            //         const name_len: usize = @intCast(conts[library_idx]);
            //         library_idx += 1;
            //         if (library_idx + name_len < conts.len and std.mem.eql(u8, fnname, conts[library_idx .. library_idx + name_len])) {
            //             const fnsize = @as(usize, @intCast(conts[library_idx + 1 + name_len])) * 256 + @as(usize, @intCast(conts[library_idx + 2 + name_len]));

            //             var vm_instance = try Vm.init(allocator, files.home, "", true);
            //             defer vm_instance.deinit();

            //             vm_instance.loadString(conts[start_idx .. start_idx + fnsize]) catch {
            //                 return;
            //             };
            //             vm_instance.return_stack[0] = .{
            //                 .function = null,
            //                 .location = vm_instance.code.?.len + 1,
            //             };
            //             vm_instance.return_rsp = 1;

            //             vm_instance.runAll() catch {
            //                 good = false;
            //                 break :blk;
            //             };

            //             const result = try vm_instance.popStack();

            //             good.* = result.data().* == .string and std.mem.eql(u8, result.data().string, target_text);

            //             break :blk;
            //         }
            //         library_idx += 1 + name_len;
            //         start_idx += @as(usize, @intCast(conts[library_idx])) * 256;
            //         library_idx += 1;
            //         start_idx += @intCast(conts[library_idx]);
            //         library_idx += 1;
            //     }

            //     good.* = false;
            //     continue;
            // }

            if (!std.mem.startsWith(u8, conts, "EEEp")) return;
            var vmInstance = try Vm.init(allocator, files.home, "", true);
            defer vmInstance.deinit();

            // try vmInstance.input.appendSlice(input.items);
            try vmInstance.input.append('\n');

            try vmInstance.loadString(conts[4..]);

            try vmInstance.runAll();
            const trimmed = std.mem.trimLeft(u8, vmInstance.out.items, " \n");

            good.* = std.ascii.endsWithIgnoreCase(trimmed, target_text);
        }
    }

    pub fn submit(file: ?*files.File, self: *Self) !void {
        if (file) |target| {
            const conts = try target.read(null);

            if (self.viewing) |selected| {
                var good = true;

                for (selected.condition) |condition| {
                    switch (condition) {
                        .submit_contains => |contains| {
                            const target_text = contains.conts;
                            const target_conts = std.mem.trim(u8, conts, &.{'\n'});

                            good = good and std.ascii.eqlIgnoreCase(target_text, target_conts);
                        },
                        .submit_runs => |runs| blk: {
                            if (!std.mem.startsWith(u8, conts, "EEEp")) break :blk;

                            const name = try allocator.dupe(u8, "runs.eep");
                            const args = try allocator.dupe([]const u8, &.{name});

                            var vm_instance: Vm = .init(allocator, .home, args, true);
                            defer vm_instance.deinit();

                            if (runs.input) |input|
                                try vm_instance.input.appendSlice(input);
                            try vm_instance.input.append('\n');

                            try vm_instance.loadString(conts[4..]);
                            try vm_instance.runAll();
                            const trimmed = std.mem.trimStart(u8, vm_instance.out.items, " \n");

                            good = good and std.ascii.eqlIgnoreCase(trimmed, runs.conts);
                        },
                        .submit_lib => |runs| blk: {
                            if (!std.mem.startsWith(u8, conts, "elib")) break :blk;
                            var library_idx: usize = 7;
                            var start_idx: usize = 256 * @as(usize, @intCast(conts[4])) + @as(usize, @intCast(conts[5]));

                            for (0..conts[6]) |_| {
                                const name_len: usize = @intCast(conts[library_idx]);
                                library_idx += 1;
                                if (library_idx + name_len < conts.len and std.mem.eql(u8, runs.libfn, conts[library_idx .. library_idx + name_len])) {
                                    const fnsize = @as(usize, @intCast(conts[library_idx + 1 + name_len])) * 256 + @as(usize, @intCast(conts[library_idx + 2 + name_len]));

                                    var vm_instance: Vm = .init(allocator, .home, &.{}, true);
                                    defer vm_instance.deinit();

                                    try vm_instance.loadString(conts[start_idx .. start_idx + fnsize]);
                                    vm_instance.return_stack[0] = .{
                                        .function = null,
                                        .location = vm_instance.code.?.len + 1,
                                    };
                                    vm_instance.return_rsp = 1;

                                    try vm_instance.runAll();

                                    const result = try vm_instance.popStack();

                                    var result_string: []const u8 = &.{};
                                    defer allocator.free(result_string);
                                    if (result.data().* == .value) {
                                        allocator.free(result_string);
                                        result_string = try allocator.print("{}", .{result.data().value});
                                    } else if (result.data().* == .string) {
                                        allocator.free(result_string);
                                        result_string = try allocator.print("{f}", .{result.data().string});
                                    }

                                    good = good and std.ascii.eqlIgnoreCase(result_string, runs.conts);

                                    break :blk;
                                }

                                library_idx += 1 + name_len;
                                start_idx += @as(usize, @intCast(conts[library_idx])) * 256;
                                library_idx += 1;
                                start_idx += @intCast(conts[library_idx]);
                                library_idx += 1;
                            }
                        },
                        else => {},
                    }
                }

                if (good) {
                    try Mail.setEmailComplete(selected);
                }

                // var iter = std.mem.split(u8, selected.condition.Submit.req, ";");

                // var good = true;
                // var input = std.ArrayList(u8).init(allocator);
                // defer input.deinit();

                // const total = std.mem.count(u8, selected.condition.Submit.req, ";") + 1;
                // var threads = try allocator(std.Thread, total);
                // var outputs = try allocator(bool, total);
                // defer allocator.free(threads);
                // defer allocator.free(outputs);

                // var idx: usize = 0;

                // while (iter.next()) |cond| : (idx += 1) {
                //     threads[idx] = try std.Thread.spawn(.{}, submit_thread, .{
                //         conts,
                //         cond,
                //         &outputs[idx],
                //     });
                // }

                // for (threads) |thread| {
                //     thread.join();
                // }

                // for (outputs) |o| {
                //     if (!o) good = false;
                // }
            }
        }
    }

    pub fn updateList(self: *Self) !void {
        self.emails.clearRetainingCapacity();

        for (Mail.getEmails()) |*email| {
            if (!Mail.getEmailVisible(email, self.login.?)) continue;

            try self.emails.append(allocator, .{ .name = email.subject });
        }

        self.ui_data.getChild("$/list/emails/email_list").items = self.emails.items;

        self.boxes.clearRetainingCapacity();

        for (Mail.getBoxes()) |box| {
            try self.boxes.append(allocator, .{ .name = box });
        }

        self.ui_data.getChild("$/list/boxes/list/box_list").items = self.boxes.items;
    }

    pub fn onLogin(self: *Self) void {
        const username_box: *ui.Input = self.ui_data.getChild("$/login/username");
        const password_box: *ui.Input = self.ui_data.getChild("$/login/password");
        const error_message: *ui.Label = self.ui_data.getChild("$/login/error_message");

        const username = username_box.input.items;
        const password = password_box.input.items;

        inline for (data.email.LOGINS) |login| {
            if (std.mem.eql(u8, username, login.user)) {
                if (std.mem.eql(u8, password, login.password)) {
                    self.login = login.user;
                    error_message.setText("");

                    log.debug("Logged into email as `{s}`", .{login.user});

                    self.updateList() catch unreachable; // out of memory

                    // show email list
                    self.ui_data.getElem("$/login").setVisible(false);
                    self.ui_data.getElem("$/list").setVisible(true);
                } else {
                    error_message.setText("Invalid Password");
                }

                break;
            }
        } else {
            log.info("Email does not exist: `{s}`", .{username});

            error_message.setText("Account doesnt exist");
        }
    }

    pub fn click(self: *Self, _: Size, _: Vec2, btn: wio.MouseButton, kind: ClickKind) !void {
        self.ui_data.context.mouseClick(kind, btn);
    }

    pub fn scroll(self: *Self, x: f32, y: f32) void {
        self.ui_data.context.mouseWheel(.{ .x = x, .y = y });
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

    pub fn deinit(self: *Self) void {
        allocator.destroy(self);
    }
};

fn clickLogin(_: *ui.Element, _: *ui.Context.Event, userdata: *anyopaque) bool {
    const self: *EmailData = @ptrCast(@alignCast(userdata));

    self.onLogin();

    return true;
}

pub fn init() !Window.Data.WindowContents {
    const self = try allocator.create(EmailData);

    self.* = .{
        // .ui_list_scroll = .{
        //     .base = .init(&self.ui_context, "scroll", ui.Scroll, .{
        //         .expand_w = true,
        //         .expand_h = true,
        //     }),
        //     .flags = .{},
        // },
        // .ui_list_scroll_root = .{
        //     .base = .init(&self.ui_context, "list_root", ui.Panel, .{}),
        //     .flags = .{},
        // },
        // .ui_list_text = .{
        //     .base = .init(&self.ui_context, "error", ui.Label, .{
        //         .padding = .all(5),
        //         .margin = .all(5),
        //         .min_size = .{ .y = 600 },
        //     }),
        //     .text = "Test",
        //     .color = .red,
        // },
        // .ui_context = .{
        //     .sprite_batch = &SpriteBatch.global,
        //     .shader = shader,
        //     .font = undefined,
        //     .window_size = .{ .x = 640, .y = 480 },
        //     .clip_stack = .initBuffer(&self.ui_context.clip_stack_buf),
        //     .root = &self.ui_root.base,
        // },
        .divx = .atlas(.static(.ui), .{
            .source = .{ .x = 2.0 / 8.0, .y = 0.0 / 8.0, .w = 1.0 / 8.0, .h = 1.0 / 8.0 },
            .size = .{ .w = 2 },
        }),
        .dive = .atlas(.static(.ui), .{
            .source = .{ .x = 2.0 / 8.0, .y = 0.0 / 8.0, .w = 1.0 / 8.0, .h = 1.0 / 8.0 },
            .size = .{ .h = 2 },
        }),
        .sel = .atlas(.static(.ui), .{
            .source = .{ .x = 3.0 / 8.0, .y = 4.0 / 8.0, .w = 1.0 / 8.0, .h = 1.0 / 8.0 },
            .size = .{ .h = 6 },
            .color = .red,
        }),
        .reply = .atlas(.static(.icons), .{
            .source = .{ .x = 1.0 / 8.0, .y = 1.0 / 8.0, .w = 1.0 / 8.0, .h = 1.0 / 8.0 },
            .size = .{ .w = 32, .h = 32 },
        }),
        .back = .atlas(.static(.icons), .{
            .source = .{ .x = 3.0 / 8.0, .y = 0.0 / 8.0, .w = 1.0 / 8.0, .h = 1.0 / 8.0 },
            .size = .{ .w = 32, .h = 32 },
        }),
        .backbg = .atlas(.static(.ui), .{
            .source = .{ .x = 4.0 / 8.0, .y = 0.0 / 8.0, .w = 1.0 / 8.0, .h = 4.0 / 8.0 },
            .size = .{ .w = 28, .h = 40 },
        }),
        .text_box = .{
            .atlas(.static(.ui), .{
                .source = .{ .x = 2.0 / 8.0, .y = 3.0 / 8.0, .w = 1.0 / 8.0, .h = 1.0 / 8.0 },
                .size = .{ .w = 2, .h = 32 },
            }),
            .atlas(.static(.ui), .{
                .source = .{ .x = 3.0 / 8.0, .y = 3.0 / 8.0, .w = 1.0 / 8.0, .h = 1.0 / 8.0 },
                .size = .{ .w = 2, .h = 28 },
            }),
        },
        .button = .{
            .atlas(.static(.ui), .{
                .source = .{ .x = 2.0 / 8.0, .y = 3.0 / 8.0, .w = 1.0 / 8.0, .h = 1.0 / 8.0 },
                .size = .{ .w = 2, .h = 32 },
            }),
            .atlas(.static(.ui), .{
                .source = .{ .x = 3.0 / 8.0, .y = 3.0 / 8.0, .w = 1.0 / 8.0, .h = 1.0 / 8.0 },
                .size = .{ .w = 2, .h = 28 },
                .color = .gray(0.75),
            }),
        },
        .shader = ShaderManager.get(.static(.base)).?,
    };
    self.ui_data.init(
        &SpriteBatch.global,
        ShaderManager.get(.static(.base)).?,
        FontManager.get(.static(.main)).?,
        ShaderManager.get(.static(.font)).?,
        .{ .x = 600, .y = 350 },
    );

    try self.ui_data.getElem("$").onEvent(.resize, ui.Element.Handlers.resizeWithMax, undefined);
    try self.ui_data.getElem("$/login/submit").onEvent(.mouse_click, clickLogin, self);

    try self.ui_data.getElem("$/login/username").onEvent(.submit, clickLogin, self);
    try self.ui_data.getElem("$/login/password").onEvent(.submit, clickLogin, self);

    return Window.Data.WindowContents.init(self, "email", strings.EEE ++ "Mail", .gray(0.75));
}
