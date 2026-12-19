const std = @import("std");
const Mail = @import("sandeee").system.Mail;
const util = @import("sandeee").util;

var mail_lock = std.Thread.Mutex{};

pub fn main(init: std.process.Init) !void {
    util.io = init.io;

    var args = try init.minimal.args.iterateAllocator(init.gpa);
    defer args.deinit();

    _ = args.next();

    const output_file = args.next() orelse return error.MissingOutputFile;

    try Mail.init();
    defer Mail.deinit();

    while (args.next()) |kind| {
        if (std.mem.eql(u8, kind, "--file")) {
            const file_path = args.next() orelse return error.MissingFile;
            var f = try std.Io.Dir.cwd().openFile(init.io, file_path, .{});
            defer f.close(init.io);
            try Mail.append(try Mail.Email.parseTxt(f));
        } else if (std.mem.eql(u8, kind, "--dir")) {
            const mail_path = args.next() orelse return error.MissingDir;

            var root = try std.Io.Dir.cwd().openDir(init.io, mail_path, .{ .iterate = true });
            var walker = try root.walk(init.gpa);
            defer walker.deinit();

            while (try walker.next(init.io)) |file| {
                switch (file.kind) {
                    .file => {
                        var f = try root.openFile(init.io, file.path, .{});
                        defer f.close(init.io);
                        try Mail.append(try Mail.Email.parseTxt(f));
                    },
                    else => {},
                }
            }
        } else {
            std.log.info("{s}", .{kind});
            return error.UnknownArg;
        }
    }

    const appends = try Mail.exportData();

    var file = try std.Io.Dir.cwd().createFile(init.io, output_file, .{});
    defer file.close(init.io);

    var writer = file.writer(init.io, &.{});
    try writer.interface.writeAll(appends);
}
