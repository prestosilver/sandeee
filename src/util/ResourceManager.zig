const std = @import("std");

const util = @import("../util.zig");

const allocator = util.allocator;
const log = util.log;

pub fn ResourceManager(comptime T: type) type {
    return struct {
        const Self = @This();

        const Map = std.StringHashMap(*T);

        pub var lock: std.Io.Mutex = .init;
        pub var resources: Map = .init(allocator);

        pub fn deinit() void {
            lock.lock(util.io) catch @panic(@typeName(T) ++ "Manager lock failed");
            defer lock.unlock(util.io);

            var iter = resources.iterator();

            while (iter.next()) |entry| {
                allocator.free(entry.key_ptr.*);

                // destroy resource
                entry.value_ptr.*.deinit();
                allocator.destroy(entry.value_ptr.*);
            }

            resources.deinit();
        }

        pub fn remove(name: []const u8) void {
            lock.lock(util.io) catch @panic(@typeName(T) ++ "Manager lock failed");
            defer lock.unlock(util.io);

            if (resources.fetchRemove(name)) |val| {
                allocator.free(val.key);
                val.value.deinit();
                allocator.destroy(val.value);
            }
        }

        pub fn put(name: []const u8, resource: T) !void {
            lock.lock(util.io) catch @panic(@typeName(T) ++ "Manager lock failed");
            defer lock.unlock(util.io);

            if (resources.fetchRemove(name)) |val| {
                allocator.free(val.key);
                val.value.deinit();
                allocator.destroy(val.value);
            }

            const new = try allocator.dupe(u8, name);
            const adds = try allocator.create(T);
            adds.* = resource;

            try resources.put(new, adds);

            log.debug("New {s} '{f}'", .{ @typeName(T), std.ascii.hexEscape(name, .upper) });
        }

        pub fn putMem(name: []const u8, data: []const u8) !void {
            lock.lock(util.io) catch @panic(@typeName(T) ++ "Manager lock failed");
            defer lock.unlock(util.io);

            if (resources.fetchRemove(name)) |val| {
                allocator.free(val.key);
                val.value.deinit();
                allocator.destroy(val.value);
            }

            const new = try allocator.dupe(u8, name);
            const adds = try allocator.create(T);
            adds.* = T.init();

            try adds.*.loadMem(data);
            try adds.*.upload();

            try resources.put(new, adds);
        }

        pub fn get(name: []const u8) ?*T {
            if (std.mem.eql(u8, name, ""))
                return null;

            lock.lock(util.io) catch @panic(@typeName(T) ++ "Manager lock failed");
            defer lock.unlock(util.io);

            return resources.get(name);
        }

        pub fn iterator() Map.Iterator {
            return resources.iterator();
        }
    };
}
