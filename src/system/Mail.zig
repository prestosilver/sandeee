const std = @import("std");

const system = @import("../system.zig");
const windows = @import("../windows.zig");
const eee_data = @import("../data.zig");
const events = @import("../events.zig");
const util = @import("../util.zig");

const allocator = util.allocator;
const storage = util.files;
const log = util.log;

const files = system.files;

const email_window = windows.email;

const EventManager = events.EventManager;
const window_events = events.windows;
const system_events = events.system;

const strings = eee_data.strings;

const Mail = @This();

pub const Email = struct {
    const ConditionKind = enum(u8) {
        none,
        view,
        submit_contains,
        submit_runs,
        submit_lib,
        shell_run,
        logins,
        sys_call,
        debug,
    };

    const Condition = union(ConditionKind) {
        const Self = @This();

        none,
        view,
        submit_contains: struct {
            conts: []const u8,
        },
        submit_runs: struct {
            input: ?[]const u8,
            conts: []const u8,
        },
        submit_lib: struct {
            input: ?[]const u8,
            libfn: []const u8,
            conts: []const u8,
        },
        shell_run: struct {
            cmd: []const u8,
        },
        logins: struct {
            count: u64,
        },
        sys_call: struct {
            id: u8,
        },
        debug,

        pub fn format(self: Self, writer: anytype) !void {
            try writer.print("{c}", .{@backingInt(self)});

            switch (self) {
                .none, .view, .debug => {},
                .submit_contains => |r| try writer.print("{s}", .{r.conts}),
                .shell_run => |r| try writer.print("{s}", .{r.cmd}),
                .submit_runs => |r| if (r.input) |input|
                    try writer.print(">{s}||{s}", .{ input, r.conts })
                else
                    try writer.print("{s}", .{r.conts}),
                .submit_lib => |r| if (r.input) |input|
                    try writer.print(">{s}||{s}||{s}", .{ input, r.libfn, r.conts })
                else
                    try writer.print("{s}||{s}", .{ r.libfn, r.conts }),
                .logins => |r| try writer.print("{}", .{r.count}),
                .sys_call => |r| try writer.print("{}", .{r.id}),
            }
        }

        pub fn deinit(self: *const Self) void {
            switch (self.*) {
                .shell_run => |runs| {
                    allocator.free(runs.cmd);
                },
                .submit_contains => |contains| {
                    allocator.free(contains.conts);
                },
                .submit_runs => |runs| {
                    if (runs.input) |input|
                        allocator.free(input);
                    allocator.free(runs.conts);
                },
                .submit_lib => |lib| {
                    if (lib.input) |input|
                        allocator.free(input);
                    allocator.free(lib.libfn);
                    allocator.free(lib.conts);
                },
                else => {},
            }
        }
    };

    from: []const u8,
    to: []const u8,
    subject: []const u8,
    contents: []const u8,
    deps: []u8,

    tags: packed struct(u8) {
        viewed: bool = false,
        is_complete: bool = false,
        _: u6 = undefined,
    } = .{},
    show: bool = true,
    condition: []Condition = &.{},
    box: u8 = 0,
    id: u8 = 0,

    pub fn format(self: Email, writer: anytype) !void {
        try writer.print(
            \\{{ .from = "{s}", .to = "{s}", .subject = "{s}", .contents = "
            \\{s}
            \\", .deps = {any}, .id = {} }}
        , .{ self.from, self.to, self.subject, self.contents, self.deps, self.id });
    }

    pub fn lessThan(_: bool, a: Email, b: Email) bool {
        return a.id < b.id;
    }

    pub fn parseTxt(file: std.Io.File) !Email {
        var result = Email{
            .to = "",
            .from = "",
            .subject = "",
            .contents = "",
            .deps = &.{},
            .condition = &.{},
        };

        var reader_buffer: [1024]u8 = undefined;
        var reader = file.reader(util.io, &reader_buffer);
        var input: ?[]const u8 = null;

        var contents: std.ArrayList(u8) = .empty;
        defer contents.deinit(allocator);

        var deps: std.ArrayList(u8) = .empty;
        defer deps.deinit(allocator);

        var condition: std.ArrayList(Condition) = .empty;
        defer condition.deinit(allocator);

        while (try reader.interface.takeDelimiter('\n')) |raw_line| {
            const line = try strings.unescapeEEEchRT(raw_line);
            defer allocator.free(line);

            if (std.mem.startsWith(u8, line, "id: ")) {
                result.id = try std.fmt.parseInt(u8, line[4..], 0);
            } else if (std.mem.startsWith(u8, line, "box: ")) {
                result.box = try std.fmt.parseInt(u8, line[5..], 0);
            } else if (std.mem.startsWith(u8, line, "to: ")) {
                result.to = try allocator.dupe(u8, line[4..]);
            } else if (std.mem.startsWith(u8, line, "from: ")) {
                result.from = try allocator.dupe(u8, line[6..]);
            } else if (std.mem.startsWith(u8, line, "sub: ")) {
                result.subject = try allocator.dupe(u8, line[5..]);
            } else if (std.mem.startsWith(u8, line, "deps: ")) {
                try deps.append(allocator, try std.fmt.parseInt(u8, line[6..], 0));
            } else if (std.mem.startsWith(u8, line, "submit: ")) {
                return error.BadParse;
            } else if (std.mem.startsWith(u8, line, "input: ")) {
                input = try allocator.dupe(u8, line[7..]);
            } else if (std.mem.startsWith(u8, line, "shell: ")) {
                try condition.append(allocator, .{
                    .shell_run = .{
                        .cmd = try allocator.dupe(u8, line[7..]),
                    },
                });
            } else if (std.mem.startsWith(u8, line, "runs: ")) {
                try condition.append(allocator, .{
                    .submit_runs = .{
                        .input = input,
                        .conts = try allocator.dupe(u8, line[6..]),
                    },
                });

                input = null;
            } else if (std.mem.startsWith(u8, line, "libruns: ")) {
                if (std.mem.indexOf(u8, line[9..], ":")) |idx| {
                    try condition.append(allocator, .{
                        .submit_lib = .{
                            .input = input,
                            .libfn = try allocator.dupe(u8, line[9 .. 9 + idx]),
                            .conts = try allocator.dupe(u8, line[9 + idx + 1 ..]),
                        },
                    });
                }

                input = null;
            } else if (std.mem.startsWith(u8, line, "contains: ")) {
                try condition.append(allocator, .{
                    .submit_contains = .{
                        .conts = try allocator.dupe(u8, line[10..]),
                    },
                });
            } else if (std.mem.startsWith(u8, line, "sys: ")) {
                try condition.append(allocator, .{
                    .sys_call = .{
                        .id = try std.fmt.parseInt(u8, line[5..], 10),
                    },
                });
            } else if (std.mem.startsWith(u8, line, "logins: ")) {
                try condition.append(allocator, .{
                    .logins = .{
                        .count = try std.fmt.parseInt(u64, line[8..], 10),
                    },
                });
            } else if (std.mem.eql(u8, line, "view")) {
                try condition.append(allocator, .view);
            } else if (std.mem.eql(u8, line, "hide")) {
                result.show = false;
            } else if (std.mem.eql(u8, line, "debug")) {
                try condition.append(allocator, .debug);
            } else {
                try contents.print(allocator, "{s}\n", .{line});
            }
        }

        result.contents = try contents.toOwnedSlice(allocator);
        result.deps = try deps.toOwnedSlice(allocator);
        result.condition = try condition.toOwnedSlice(allocator);

        return result;
    }
};

var emails: std.ArrayList(Email) = .empty;
var boxes: std.ArrayList([]const u8) = .empty;

pub inline fn getEmails() []const Email {
    return emails.items;
}

pub inline fn getBoxes() []const []const u8 {
    return boxes.items;
}

pub fn init() !void {
    emails.clearAndFree(allocator);
    boxes.clearAndFree(allocator);
}

pub fn deinit() void {
    for (emails.items) |email| {
        allocator.free(email.to);
        allocator.free(email.deps);
        allocator.free(email.from);
        allocator.free(email.subject);
        allocator.free(email.contents);
        for (email.condition) |condition|
            condition.deinit();
        allocator.free(email.condition);
    }

    boxes.clearAndFree(allocator);
    emails.clearAndFree(allocator);
}

pub fn getPc(box: usize) u8 {
    var total: f32 = 0;
    var comp: f32 = 0;
    for (emails.items) |email| {
        if (email.box != box) continue;
        total += 1;
        if (email.is_complete) comp += 1;
    }

    if (total == 0) return 100;

    return @as(u8, @intFromFloat(comp / total * 100));
}

pub fn getEmailUnlocks(email: *const Email) bool {
    for (emails.items) |dep| {
        if (dep.box != email.box) continue;
        if (std.mem.indexOf(u8, dep.deps, &.{email.id})) |_| {
            if (Mail.getEmailVisible(email, "admin@eee.org")) return true;
        }
    }

    return false;
}

pub fn getEmailVisible(email: *const Email, user: []const u8) bool {
    if (!email.show) return false;
    if (!(std.mem.eql(u8, user, email.from) or std.mem.eql(u8, user, "admin@eee.org") or std.mem.eql(u8, user, email.to) or std.mem.eql(u8, "prestosilver", email.from))) return false;

    for (emails.items) |dep| {
        if (dep.box != email.box) continue;
        if (std.mem.indexOf(u8, email.deps, &.{dep.id})) |_| {
            if (!dep.tags.is_complete) return false;
        }
    }

    return true;
}

pub fn setEmailComplete(email: *Email) !void {
    email.tags.is_complete = true;
    if (Mail.getEmailUnlocks(email)) {
        for (emails.items) |*dep| {
            if (dep.box != email.box) continue;
            if (std.mem.indexOf(u8, dep.deps, &.{email.id})) |_| {
                if (Mail.getEmailVisible(dep, "admin@eee.org"))
                    try events.EventManager.event_notification_send.send(.{
                        .title = "New mail decrypted",
                        .text = dep.subject,
                        .icon = email_window.notif,
                    });
            }
        }
        try events.EventManager.event_email_recv.send(.{});
    }
}

pub fn viewEmail(email: *Email) !void {
    if (!email.viewed) {
        email.viewed = true;

        for (email.condition) |condition| {
            if (condition == .view) {
                try Mail.setEmailComplete(email);
            }
        }
    }
}

pub fn updateDebug() !void {
    for (emails.items) |*email| {
        for (email.condition) |condition| {
            if (condition == .debug) {
                try Mail.setEmailComplete(email);
            }
        }
    }
}

pub fn updateLogins(logins: u64) !void {
    for (emails.items) |*email| {
        for (email.condition) |condition| {
            if (condition == .logins and logins >= condition.logins.count) {
                try Mail.setEmailComplete(email);
            }
        }
    }
}

pub fn cmdRunEvent(event: system_events.EventCmdRun) !void {
    for (Mail.emails.items) |*email| {
        if (!Mail.getEmailVisible(email, "admin@eee.org")) continue;

        for (email.condition) |condition| {
            if (condition != .shell_run) continue;

            if (std.ascii.eqlIgnoreCase(condition.shell_run.cmd, event.cmd)) {
                try Mail.setEmailComplete(email);
            }
        }
    }
}

pub fn syscallRunEvent(event: system_events.EventSyscallRun) !void {
    for (Mail.emails.items) |*email| {
        if (!Mail.getEmailVisible(email, "admin@eee.org")) continue;
        for (email.condition) |condition| {
            if (condition != .sys_call) continue;

            const num = condition.sys_call.id;

            if (num == event.sysId) {
                try Mail.setEmailComplete(email);
            }
        }
    }
}

pub fn saveStateFile(path: []const u8) !void {
    var cont: std.ArrayList(u8) = .empty;
    defer cont.deinit(allocator);

    try cont.append(allocator, @intCast(boxes.items.len));

    for (boxes.items) |boxname| {
        try cont.append(allocator, @intCast(boxname.len));
        try cont.appendSlice(allocator, boxname);
    }

    const header_len = cont.items.len;

    try cont.resize(allocator, header_len + 256 * boxes.items.len);
    @memset(cont.items[header_len..], 0);

    for (emails.items) |*email| {
        const box_id: usize = @intCast(email.box);

        cont.items[header_len + box_id * 256 + email.id] = @backingInt(email.tags);
    }

    const root = try files.FolderLink.resolve(.root);

    _ = root.newFile(path) catch |err| switch (err) {
        error.FileExists => {},
        else => return err,
    };

    try root.writeFile(path, cont.items, null);
}

pub fn loadStateFile(path: []const u8) !void {
    const files_root = try files.FolderLink.resolve(.root);
    const file = try files_root.getFile(path);

    const conts = try file.read(null);
    var idx: usize = 0;

    const total = conts[idx];
    idx += 1;

    const names = try allocator.alloc([]const u8, total);
    defer allocator.free(names);

    for (names) |*name| {
        const len = conts[idx];
        idx += 1;

        name.* = conts[idx .. idx + len];
        idx += len;
    }

    const startidx = idx;

    for (names, 0..) |name, nameidx| {
        for (boxes.items, 0..) |boxname, boxidx| {
            if (std.mem.eql(u8, boxname, name)) {
                for (emails.items) |*email| {
                    if (email.box != boxidx) continue;

                    email.tags = @fromBackingInt(conts[startidx + email.id + 256 * nameidx]);
                }
            }
        }
    }
}

pub fn append(e: Email) !void {
    try emails.append(allocator, e);
}

pub fn exportData() ![]const u8 {
    var result: std.ArrayList(u8) = .empty;
    defer result.deinit(allocator);

    const len = std.mem.toBytes(emails.items.len)[0..4];
    try result.appendSlice(allocator, len);

    for (emails.items) |email| {
        // TODO: fix conds
        const id_string = std.mem.toBytes(email.id);
        const show = std.mem.toBytes(email.show);
        const to_length = std.mem.toBytes(email.to.len)[0..4];
        const from_length = std.mem.toBytes(email.from.len)[0..4];
        const deps_length = std.mem.toBytes(email.deps.len)[0..4];
        const conds_length = std.mem.toBytes(email.condition.len)[0..4];
        const subject_length = std.mem.toBytes(email.subject.len)[0..4];
        const content_length = std.mem.toBytes(email.contents.len)[0..4];

        try result.appendSlice(allocator, &id_string);
        try result.appendSlice(allocator, &show);

        try result.appendSlice(allocator, conds_length);
        for (email.condition) |input| try result.print(allocator, "{f}\x00", .{input});

        try result.appendSlice(allocator, deps_length);
        try result.appendSlice(allocator, email.deps);

        try result.appendSlice(allocator, to_length);
        try result.appendSlice(allocator, email.to);

        try result.appendSlice(allocator, from_length);
        try result.appendSlice(allocator, email.from);

        try result.appendSlice(allocator, subject_length);
        try result.appendSlice(allocator, email.subject);

        try result.appendSlice(allocator, content_length);
        try result.appendSlice(allocator, email.contents);
    }

    return try result.toOwnedSlice(allocator);
}

pub fn loadFromFolder(path: []const u8) !void {
    const root_path = try files.FolderLink.resolve(.root);
    const folder = try root_path.getFolder(path);

    boxes.clearAndFree(allocator);

    var current: ?*files.File = folder.files;
    var boxid: usize = 0;

    while (current) |file| : ({
        boxid += 1;
        current = file.next_sibling;
    }) {
        log.info("Load email file {s}", .{file.name});

        try boxes.append(allocator, file.name[folder.name.len .. file.name.len - 4]);

        const conts = try file.read(null);

        var fidx: usize = 0;

        const start = emails.items.len;

        const count: usize = @intCast(@as(*align(1) const u32, @ptrCast(&conts[fidx])).*);

        try emails.resize(allocator, start + count);

        fidx += 4;

        for (start..start + count) |idx| {
            emails.items[idx].tags.viewed = false;
            emails.items[idx].tags.is_complete = false;

            emails.items[idx].id = conts[fidx];
            fidx += 1;

            emails.items[idx].show = conts[fidx] != 0;
            fidx += 1;

            emails.items[idx].box = @as(u8, @intCast(boxid));

            const conds_length = @as(*align(1) const u32, @ptrCast(&conts[fidx])).*;
            fidx += 4;

            emails.items[idx].condition = try allocator.alloc(Email.Condition, conds_length);

            for (0..conds_length) |cond_idx| {
                const cond_kind: Email.ConditionKind = @fromBackingInt(@intCast(conts[fidx]));
                fidx += 1;

                var data: std.ArrayList(u8) = .empty;
                defer data.deinit(allocator);

                while (conts[fidx] != '\x00') : (fidx += 1) {
                    try data.append(allocator, conts[fidx]);
                }
                fidx += 1;

                emails.items[idx].condition[cond_idx] = switch (cond_kind) {
                    .view => .view,
                    .submit_contains => .{
                        .submit_contains = .{
                            .conts = try allocator.dupe(u8, data.items),
                        },
                    },
                    .submit_runs => if (data.items[0] == '>') blk: {
                        var iter = std.mem.splitSequence(u8, data.items[1..], "||");

                        break :blk .{
                            .submit_runs = .{
                                .input = try allocator.dupe(u8, iter.next() orelse ""),
                                .conts = try allocator.dupe(u8, iter.next() orelse ""),
                            },
                        };
                    } else .{
                        .submit_runs = .{
                            .input = null,
                            .conts = try allocator.dupe(u8, data.items),
                        },
                    },
                    .submit_lib => if (data.items[0] == '>') blk: {
                        var iter = std.mem.splitSequence(u8, data.items[1..], "||");

                        break :blk .{
                            .submit_lib = .{
                                .input = try allocator.dupe(u8, iter.next() orelse ""),
                                .libfn = try allocator.dupe(u8, iter.next() orelse ""),
                                .conts = try allocator.dupe(u8, iter.next() orelse ""),
                            },
                        };
                    } else blk: {
                        var iter = std.mem.splitSequence(u8, data.items, "||");

                        break :blk .{
                            .submit_lib = .{
                                .input = null,
                                .libfn = try allocator.dupe(u8, iter.next() orelse ""),
                                .conts = try allocator.dupe(u8, iter.next() orelse ""),
                            },
                        };
                    },
                    .shell_run => .{
                        .shell_run = .{
                            .cmd = try allocator.dupe(u8, data.items),
                        },
                    },
                    .logins => .{
                        .logins = .{
                            .count = try std.fmt.parseInt(u64, data.items, 0),
                        },
                    },
                    .sys_call => .{
                        .sys_call = .{
                            .id = try std.fmt.parseInt(u8, data.items, 0),
                        },
                    },
                    .debug => .debug,
                    else => .none,
                };

                if (emails.items[idx].condition[cond_idx] != cond_kind)
                    log.debug("Email {} has condition {} with data '{s}'", .{ idx, cond_kind, data.items });
            }

            var len = @as(*align(1) const u32, @ptrCast(&conts[fidx])).*;
            fidx += 4;

            emails.items[idx].deps = try allocator.dupe(u8, conts[fidx .. fidx + len]);
            fidx += len;

            len = @as(*align(1) const u32, @ptrCast(&conts[fidx])).*;
            fidx += 4;

            emails.items[idx].to = try allocator.dupe(u8, conts[fidx .. fidx + len]);
            fidx += len;

            len = @as(*align(1) const u32, @ptrCast(&conts[fidx])).*;
            fidx += 4;

            emails.items[idx].from = try allocator.dupe(u8, conts[fidx .. fidx + len]);
            fidx += len;

            len = @as(*align(1) const u32, @ptrCast(&conts[fidx])).*;
            fidx += 4;

            emails.items[idx].subject = try allocator.dupe(u8, conts[fidx .. fidx + len]);
            fidx += len;

            len = @as(*align(1) const u32, @ptrCast(&conts[fidx])).*;
            fidx += 4;

            emails.items[idx].contents = try allocator.dupe(u8, conts[fidx .. fidx + len]);
            fidx += len;
        }

        std.sort.insertion(Email, emails.items[start..], false, Email.lessThan);
    }

    try boxes.append(allocator, "outbox");

    log.debug("Loaded {} total emails", .{emails.items.len});
}
