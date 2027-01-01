const std = @import("std");

const util = @import("../util.zig");
const loaders = @import("../loaders.zig");

const allocator = util.allocator;
const log = util.log;

const DataSource = loaders.DataSource;

pub fn ResourceManager(comptime T: type, comptime options: struct {
    StaticName: type,
    index_bits: usize,
}) type {
    const info = @typeInfo(options.StaticName).@"enum";

    const DYNAMIC_START = if (info.field_values.len == 0) 0 else max: {
        var max_val = info.field_values[0];
        for (info.field_values[1..]) |val| {
            max_val = @max(max_val, val + 1);
        }

        break :max max_val;
    };

    return struct {
        const Self = @This();

        const IndexBacking = @Int(.unsigned, options.index_bits);

        pub const Index = enum(IndexBacking) {
            _,

            const max: Index = @fromBackingInt(std.math.maxInt(IndexBacking));

            pub fn static(name: options.StaticName) Index {
                return @fromBackingInt(@backingInt(name));
            }

            pub fn dynamic(name: IndexBacking) Index {
                return @fromBackingInt(name + DYNAMIC_START);
            }

            pub fn format(self: Index, writer: anytype) !void {
                const idx = @backingInt(self);
                if (idx < DYNAMIC_START) {
                    try writer.print("{s}", .{
                        @tagName(@as(options.StaticName, @fromBackingInt(@intCast(idx)))),
                    });
                } else {
                    try writer.print("{x}({x})", .{ idx - DYNAMIC_START, idx });
                }
            }
        };

        const IDX_COUNT = std.math.maxInt(IndexBacking);

        pub const T_NAME = blk: {
            const name = @typeName(T);
            const last_period = if (std.mem.findLast(u8, name, ".")) |idx| idx + 1 else 0;

            break :blk name[last_period..];
        };

        var lock: std.Io.Mutex = .init;
        var static_resources: [IDX_COUNT]T = undefined;
        var valid_resources: std.bit_set.Static(IDX_COUNT) = .empty;

        pub fn deinit() void {
            lock.lock(util.io) catch @panic(T_NAME ++ "Manager lock failed");
            defer lock.unlock(util.io);

            var iter = iterator();
            while (iter.next()) |entry| {
                entry.*.deinit();
            }
        }

        pub fn remove(name: Index) void {
            lock.lock(util.io) catch @panic(T_NAME ++ "Manager lock failed");
            defer lock.unlock(util.io);

            const idx = @backingInt(name);

            if (valid_resources.isSet(idx)) {
                static_resources[idx].deinit();
                valid_resources.unset(idx);
            }

            log.debug("Remove {s} '{f}'", .{ T_NAME, name });
        }

        pub inline fn put(name: Index, resource: T) !void {
            lock.lock(util.io) catch @panic(T_NAME ++ "Manager lock failed");
            defer lock.unlock(util.io);

            const idx = @backingInt(name);

            if (valid_resources.isSet(idx))
                static_resources[idx].deinit();

            static_resources[idx] = resource;
            valid_resources.set(idx);

            log.debug("New {s} '{f}'", .{ T_NAME, name });
        }

        pub fn load(name: Index, data: DataSource) !void {
            const bytes = try data.getBytes();

            var adds = T.init();
            try adds.loadMem(bytes);
            try adds.upload();

            try Self.put(name, adds);
        }

        pub inline fn get(name: Index) ?*T {
            lock.lock(util.io) catch @panic(T_NAME ++ "Manager lock failed");
            defer lock.unlock(util.io);

            const idx = @backingInt(name);

            if (!valid_resources.isSet(idx))
                return null;

            return &static_resources[idx];
        }

        const Iterator = struct {
            idx: IndexBacking = 0,

            pub fn next(self: *Iterator) ?*T {
                if (self.idx == @backingInt(Index.max))
                    return null;

                if (!valid_resources.isSet(self.idx)) {
                    self.idx += 1;

                    // non tail calls will stack overflow
                    return @call(.always_tail, next, .{self});
                }

                defer self.idx += 1;

                return &static_resources[self.idx];
            }
        };

        pub fn iterator() Iterator {
            return .{};
        }
    };
}
