const std = @import("std");
const zgl = @import("zgl");

const util = @import("../util.zig");
const system = @import("../system.zig");

const allocator = util.allocator;
const graphics = util.graphics;

const log = util.log;

const Self = @This();

pub const LoaderError = std.mem.Allocator.Error ||
    util.Shader.ShaderError || std.Io.Cancelable || system.files.DiskError || error{
    // Mail errors
    InvalidCharacter,
    Overflow,
} || error{
    // Graphics errors
    UnsupportedContextOptions,
    InvalidUtf8,
};

const Vtable = struct {
    load: *const fn (*const anyopaque) LoaderError!void,
    unload: *const fn (*const anyopaque) void,
};

ptr: *const anyopaque,
vtable: *const Vtable,
loaded: bool = false,
deps: std.ArrayList(*Self) = .empty,
name: []const u8,

pub fn init(data: anytype) !Self {
    const Ptr = @TypeOf(data);
    const ptr_info = @typeInfo(*Ptr);

    const ptr = try allocator.create(Ptr);
    ptr.* = data;

    const gen = struct {
        fn loadImpl(pointer: *const anyopaque) LoaderError!void {
            const self: *const Ptr = @ptrCast(@alignCast(pointer));

            return try @call(.always_inline, ptr_info.pointer.child.load, .{self});
        }

        fn unloadImpl(pointer: *const anyopaque) void {
            const self: *const Ptr = @ptrCast(@alignCast(pointer));

            @call(.always_inline, ptr_info.pointer.child.unload, .{self});

            allocator.destroy(self);
        }

        const vtable = Vtable{
            .load = loadImpl,
            .unload = unloadImpl,
        };
    };

    return Self{
        .ptr = ptr,
        .vtable = &gen.vtable,
        .name = try allocator.print("{f}", .{data}),
    };
}

pub fn require(self: *Self, other: *Self) !void {
    try self.deps.append(allocator, other);
}

pub fn load(self: *Self, prog: *f32, start: f32, total: f32) !Unloader {
    var result = Unloader{
        .vtable = self.vtable,
        .ptr = self.ptr,
        .name = self.name,
    };

    if (self.deps.items.len > 0) {
        const prog_step = (total - start) / @as(f32, @floatFromInt(self.deps.items.len + 1));

        for (self.deps.items, 0..) |dep, i| {
            const item_prog = prog_step * @as(f32, @floatFromInt(i));

            if (!dep.loaded)
                try result.add(try dep.load(prog, start + item_prog, start + item_prog + prog_step));
        }
    }

    log.info("Load {s} {}%", .{ self.name, @as(usize, @intFromFloat(total * 100)) });

    try self.vtable.load(self.ptr);
    self.loaded = true;

    log.info("Loaded {s} {}%", .{ self.name, @as(usize, @intFromFloat(total * 100)) });

    prog.* = total;

    self.deps.clearAndFree(allocator);

    return result;
}

pub const Unloader = struct {
    deps: std.ArrayList(Unloader) = .empty,
    vtable: *const Vtable,
    ptr: *const anyopaque,
    name: []const u8,

    pub fn add(self: *Unloader, other: Unloader) !void {
        try self.deps.append(allocator, other);
    }

    pub fn run(self: *Unloader) void {
        self.vtable.unload(self.ptr);
        log.info("unloaded {s}", .{self.name});

        var iter = std.mem.reverseIterator(self.deps.items);

        while (iter.nextPtr()) |dep|
            dep.run();

        self.deps.clearAndFree(allocator);
    }
};
