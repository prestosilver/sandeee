const std = @import("std");

const util = @import("../util.zig");

const allocator = util.allocator;
const log = util.log;

pub fn ResourceManager(comptime T: type) type {
    return struct {
        const Self = @This();

        pub var instance: Self = .{};

        lock: std.Io.Mutex = .init,
        resources: std.StringHashMap(*T) = .init(allocator),

        pub fn deinit() void {
            instance.lock.lock(util.io) catch @panic(@typeName(T) ++ "Manager lock failed");
            defer instance.lock.unlock(util.io);

            var iter = instance.resources.iterator();

            while (iter.next()) |entry| {
                allocator.free(entry.key_ptr.*);

                // destroy resource
                entry.value_ptr.*.deinit();
                allocator.destroy(entry.value_ptr.*);
            }

            instance.resources.deinit();
        }

        pub fn remove(name: []const u8) void {
            instance.lock.lock(util.io) catch @panic(@typeName(T) ++ "Manager lock failed");
            defer instance.lock.unlock(util.io);

            if (instance.resources.fetchRemove(name)) |val| {
                allocator.free(val.key);
                val.value.deinit();
                allocator.destroy(val.value);
            }
        }

        pub fn put(name: []const u8, resource: T) !void {
            instance.lock.lock(util.io) catch @panic(@typeName(T) ++ "Manager lock failed");
            defer instance.lock.unlock(util.io);

            if (instance.resources.fetchRemove(name)) |val| {
                allocator.free(val.key);
                val.value.deinit();
                allocator.destroy(val.value);
            }

            const new = try allocator.dupe(u8, name);
            const adds = try allocator.create(T);
            adds.* = resource;

            try instance.resources.put(new, adds);

            log.debug("New {s} '{f}'", .{ @typeName(T), std.ascii.hexEscape(name, .upper) });
        }

        pub fn putMem(name: []const u8, data: []const u8) !void {
            instance.lock.lock(util.io) catch @panic(@typeName(T) ++ "Manager lock failed");
            defer instance.lock.unlock(util.io);

            if (instance.resources.fetchRemove(name)) |val| {
                allocator.free(val.key);
                val.value.deinit();
                allocator.destroy(val.value);
            }

            const new = try allocator.dupe(u8, name);
            const adds = try allocator.create(T);
            adds.* = T.init();

            try adds.*.loadMem(data);
            try adds.*.upload();

            try instance.resources.put(new, adds);
        }

        pub fn get(name: []const u8) ?*T {
            if (std.mem.eql(u8, name, ""))
                return null;

            instance.lock.lock(util.io) catch @panic(@typeName(T) ++ "Manager lock failed");
            defer instance.lock.unlock(util.io);

            return instance.resources.get(name);
        }
    };
}
