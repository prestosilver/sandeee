// TODO: split to timing manager

const std = @import("std");
const builtin = @import("builtin");

const system = @import("../../system.zig");
const util = @import("../../util.zig");

const allocator = util.allocator;
const log = util.log;

const Vm = system.Vm;
const files = system.files;

const Self = @This();

pub var vm_time: f64 = 0.9;
pub var instance: Self = .{};

// fps tracking
pub var last_frame_time: std.Io.Duration = .zero;
pub var last_vm_time: std.Io.Duration = .zero;
pub var last_update_time: std.Io.Duration = .zero;
pub var last_render_time: std.Io.Duration = .zero;

pub const Handle = enum(u32) {
    _,

    pub fn inc(self: Handle) Handle {
        const id = @backingInt(self);
        return @fromBackingInt(@intCast(id +% 1));
    }
};

threads: std.array_list.Managed(std.Thread) = .init(allocator),
vms: std.AutoHashMap(Handle, Vm) = .init(allocator),
results: std.AutoHashMap(Handle, VMResult) = .init(allocator),
vm_index: Handle = @fromBackingInt(@intCast(0)),

pub const VMResult = struct {
    data: ?std.array_list.Managed(u8) = null,
    done: bool = false,
    failed: bool = false,

    pub fn initData(alloc: std.mem.Allocator, input_data: []const u8, failed: bool) !VMResult {
        var data: std.array_list.Managed(u8) = .init(alloc);
        try data.appendSlice(input_data);

        return .{
            .data = data,
            .failed = failed,
        };
    }

    pub fn getData(self: VMResult) []const u8 {
        return if (self.data) |data|
            data.items
        else
            "";
    }

    pub fn deinit(self: VMResult) void {
        if (self.data) |data|
            data.deinit();
    }

    pub fn appendSlice(self: *VMResult, slice: []const u8) !void {
        if (self.data == null)
            self.data = try .init(allocator);

        self.data.?.appendSlice(slice);
    }

    pub fn appendResult(self: *VMResult, other: VMResult) !void {
        if (other.data == null) return;

        if (self.data == null)
            self.data = .init(allocator);

        try self.data.?.appendSlice(other.data.?.items);
    }
};

pub fn logout() !void {
    var iter = instance.vms.iterator();

    while (iter.next()) |entry| {
        entry.value_ptr.*.deinit();
        _ = instance.vms.remove(entry.key_ptr.*);
    }
}

pub fn deinit(self: *Self) void {
    {
        var iter = instance.vms.iterator();

        while (iter.next()) |entry| {
            entry.value_ptr.*.deinit();
            _ = instance.vms.remove(entry.key_ptr.*);
        }

        self.vms.clearAndFree();
    }

    {
        var iter = self.results.iterator();

        while (iter.next()) |item| {
            item.value_ptr.deinit();
        }

        self.results.clearAndFree();
    }

    {
        for (self.threads.items) |item| {
            item.join();
        }

        self.threads.clearAndFree();
    }

    Vm.Pool.deinit();
}

pub const VMStats = struct {
    id: Handle,
    name: []const u8,
    meta_usage: usize,
    last_exec: usize,
};

pub fn getStats(self: *Self) ![]VMStats {
    const results = try allocator.alloc(VMStats, self.vms.count());

    var iter = self.vms.iterator();
    var idx: usize = 0;

    while (iter.next()) |entry| : (idx += 1) {
        const vm_instance = entry.value_ptr;
        results[idx] = .{
            .id = entry.key_ptr.*,
            .name = try allocator.dupe(u8, vm_instance.name),
            .meta_usage = try vm_instance.getMetaUsage(),
            .last_exec = vm_instance.last_exec,
        };
    }

    return results;
}

pub fn spawn(self: *Self, root: files.FolderLink, params: []const u8, code: []const u8) !Handle {
    const id = self.vm_index;

    self.vm_index = self.vm_index.inc();

    const count = std.mem.count(u8, params, " ");
    const input = try allocator.alloc([]const u8, count + 1);

    var iter = std.mem.splitScalar(u8, params, ' ');

    var idx: usize = 0;
    while (iter.next()) |item| : (idx += 1)
        input[idx] = try allocator.dupe(u8, item);

    var vm_instance: Vm = .init(allocator, root, input, false);

    vm_instance.loadString(code) catch |err| {
        vm_instance.deinit();

        return err;
    };

    try self.vms.put(id, vm_instance);

    log.debug("Spawned vm #{}", .{@backingInt(id)});

    return id;
}

pub fn destroy(self: *Self, handle: Handle) void {
    if (self.vms.getPtr(handle)) |entry| {
        entry.deinit();
        _ = self.vms.remove(handle);

        log.debug("Destroy vm #{}", .{@backingInt(handle)});
    } else {
        log.warn("Failed to destroy empty vm #{}", .{@backingInt(handle)});
    }
}

pub fn updateVmThread(vm_instance: *Vm, frame_end: std.Io.Timestamp) !void {
    const time = std.Io.Clock.awake.now(util.io);

    if (frame_end.compare(.lt, time)) {
        return;
    }

    _ = vm_instance.runTime(time.durationTo(frame_end), builtin.mode == .debug) catch |err| {
        vm_instance.stopped = true;
        vm_instance.errored = true;

        const error_string = try allocator.print("Error: {s}\n", .{@errorName(err)});
        defer allocator.free(error_string);

        try vm_instance.out.appendSlice(error_string);

        const message_string = try vm_instance.getOp();
        defer allocator.free(message_string);

        try vm_instance.out.appendSlice(message_string);
    };
}

pub fn appendInputSlice(self: *Self, handle: Handle, data: []const u8) !void {
    if (self.vms.getPtr(handle)) |vm_instance| {
        try vm_instance.input.appendSlice(data);
    }
}

pub fn getOutput(self: *Self, handle: Handle) !VMResult {
    return if (self.results.fetchRemove(handle)) |item| item.value else .{
        .done = !self.vms.contains(handle),
    };
}

pub fn runGc(self: *Self) !void {
    var iter = self.vms.iterator();

    while (iter.next()) |entry| {
        try entry.value_ptr.markData();
    }

    try Vm.Pool.collect();
}

pub fn update(self: *Self) !void {
    const frame_start: std.Io.Timestamp = if (builtin.is_test)
        .zero
    else
        std.Io.Clock.awake.now(util.io);

    const frame_end: std.Io.Timestamp = if (builtin.is_test)
        frame_start.addDuration(.fromSeconds(600)) // 10 minutes
    else
        frame_start.addDuration(.fromNanoseconds(@intFromFloat(@as(f32, @floatFromInt(last_frame_time.toNanoseconds())) * std.time.ns_per_s * vm_time)));

    var iter = self.vms.iterator();

    while (iter.next()) |entry| {
        const vm_id = entry.key_ptr.*;
        const vm_instance = entry.value_ptr;

        if (vm_instance.stopped) {
            var result: VMResult = try .initData(
                allocator,
                vm_instance.out.items,
                vm_instance.errored,
            );

            self.destroy(vm_id);

            if (self.results.getPtr(vm_id)) |old_result| {
                defer result.deinit();

                try old_result.appendResult(result);

                old_result.done = result.done;
            } else {
                try self.results.put(vm_id, result);
            }

            continue;
        }

        var result: VMResult = .{
            .data = .fromOwnedSlice(allocator, try allocator.dupe(u8, vm_instance.out.items)),
            .failed = false,
            .done = false,
        };

        vm_instance.out.clearAndFree();

        try self.threads.append(try std.Thread.spawn(.{}, updateVmThread, .{ vm_instance, frame_end }));

        if (self.results.getPtr(vm_id)) |old_result| {
            defer result.deinit();

            try old_result.appendResult(result);

            old_result.done = false;
        } else {
            try self.results.put(vm_id, result);
        }
    }

    for (self.threads.items) |thread| {
        thread.join();
    }

    self.threads.clearAndFree();

    last_vm_time = if (builtin.is_test)
        .zero
    else
        frame_start.durationTo(std.Io.Clock.awake.now(util.io));
}
