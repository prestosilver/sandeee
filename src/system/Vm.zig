const std = @import("std");
const steam = @import("steam");
const builtin = @import("builtin");
const options = @import("options");

const system = @import("../system.zig");
const windows = @import("../windows.zig");
const states = @import("../states.zig");
const events = @import("../events.zig");
const util = @import("../util.zig");

const Stream = system.Stream;
const syscalls = system.syscalls;
const Telem = system.Telem;
const files = system.files;

const EventManager = events.EventManager;
const window_events = events.windows;
const system_events = events.system;

const Windowed = states.Windowed;

const Rope = util.Rope;
const log = util.log;

pub const Operation = @import("Vm/Operation.zig");
pub const Manager = @import("Vm/Manager.zig");
pub const Pool = @import("Vm/Pool.zig");

pub const MAIN_NAME = "_main";
pub const EXIT_NAME = "_quit";

// TODO: move stack stuff to settings?
const STACK_MAX = 2048;
const RET_STACK_MAX = 256;

pub const VmError = error{
    BadFileName,
    FolderNotFound,

    OutOfMemory,
    StackUnderflow,
    StackOverflow,
    CallStackUnderflow,
    CallStackOverflow,
    HeapOutOfBounds,
    NullHeapAccess,
    ValueMissing,
    StringMissing,
    FunctionMissing,
    PushEmpty,

    DivZero,

    InvalidOp,
    InvalidSys,
    InvalidPassword,
    InvalidStream,
    InvalidAsm,
    InvalidAddr,

    Unimplemented,
    UnknownFunction,
} || Stream.StreamError || if (options.is_steam) steam.Error else error{};

const StackEntryKind = enum {
    string,
    value,
};

pub const RetStackEntry = struct {
    function: ?[]const u8,
    location: usize,
};

pub const VmFunc = struct {
    string: []const u8,
    ops: []const Operation,
};

const Vm = @This();

allocator: std.mem.Allocator,
stack: [STACK_MAX]Pool.ObjectRef = undefined,
return_stack: [RET_STACK_MAX]RetStackEntry = undefined,

rsp: usize = 0,
return_rsp: u8 = 0,

functions: std.StringHashMap(VmFunc),
inside_fn: ?[]const u8 = null,

yield_data: ?struct {
    check: *const fn (yield_self: *anyopaque, vm: *Vm) VmError!bool,
    deinit: *const fn (yield_self: *anyopaque, vm: *Vm) void,
    data: *anyopaque,
} = null,

pc: usize = 0,
code: ?[]const Operation = null,
stopped: bool = false,
errored: bool = false,
yield: bool = false,
yield_timer: std.Io.Duration = .zero,
misc_data: std.StringHashMap([]const u8),
last_exec: usize = 0,

input: std.ArrayList(u8) = .empty,
streams: std.ArrayList(?*Stream) = .empty,
out: std.ArrayList(u8) = .empty,

args: [][]const u8,
root: files.FolderLink,
heap: []?Pool.ObjectRef,

name: []const u8,

checker: bool = false,

rnd: std.Random.DefaultPrng,

pub fn init(alloc: std.mem.Allocator, root: files.FolderLink, args: [][]const u8, comptime checker: bool) Vm {
    return .{
        .allocator = alloc,
        .functions = .init(alloc),
        .misc_data = .init(alloc),
        .heap = &.{},
        .args = args,
        .root = root,
        .checker = checker,
        .name = args[0],
        .rnd = std.Random.DefaultPrng.init(0),
    };
}

pub fn yieldUntil(self: *Vm, comptime T: type, child: T) !void {
    const data = try self.allocator.create(T);
    data.* = child;

    const generic_yielder = struct {
        fn checkImpl(pointer: *anyopaque, vm: *Vm) VmError!bool {
            const yield_self: *T = @ptrCast(@alignCast(pointer));

            return @call(.always_inline, T.check, .{ yield_self, vm });
        }

        fn deinitImpl(pointer: *anyopaque, vm: *Vm) void {
            const yield_self: *T = @ptrCast(@alignCast(pointer));

            vm.allocator.destroy(yield_self);
        }
    };

    self.yield_data = .{
        .check = &generic_yielder.checkImpl,
        .deinit = &generic_yielder.deinitImpl,
        .data = @ptrCast(data),
    };

    self.yield = true;
}

pub fn pushStack(self: *Vm, entry: Pool.ObjectRef) VmError!void {
    if (self.rsp == STACK_MAX) return error.StackOverflow;
    self.stack[self.rsp] = entry;
    self.rsp += 1;
}

pub fn pushStackI(self: *Vm, value: u64) VmError!void {
    if (self.rsp == STACK_MAX) return error.StackOverflow;

    self.stack[self.rsp] = try Pool.new(.{ .value = value });
    self.rsp += 1;
}

pub fn pushStackS(self: *Vm, string: Rope) VmError!void {
    if (self.rsp == STACK_MAX) return error.StackOverflow;

    self.stack[self.rsp] = try Pool.new(.{ .string = string });
    self.rsp += 1;
}

pub fn popStack(self: *Vm) VmError!Pool.ObjectRef {
    if (self.rsp == 0) return error.StackUnderflow;
    self.rsp -= 1;
    return self.stack[self.rsp];
}

pub fn findStack(self: *Vm, idx: u64) VmError!Pool.ObjectRef {
    if (self.rsp <= idx) return error.StackUnderflow;
    return self.stack[self.rsp - 1 - @as(usize, @intCast(idx))];
}

pub fn replaceStack(self: *Vm, a: Pool.ObjectRef, b: Pool.ObjectRef) VmError!void {
    for (self.stack[0..self.rsp]) |*entry| {
        if (entry.* == a) {
            entry.* = b;
        }
    }
}

pub fn getMetaUsage(self: *Vm) !usize {
    var result = self.rsp;
    result += self.return_rsp;
    result += self.heap.len;

    return result;
}

pub fn deinit(self: *Vm) void {
    if (self.code) |code| {
        for (code) |entry| {
            if (entry.string) |str| {
                self.allocator.free(str);
            }
        }
        self.allocator.free(code);
    }

    var iter = self.functions.iterator();

    while (iter.next()) |entry| {
        self.allocator.free(entry.key_ptr.*);
        self.allocator.free(entry.value_ptr.ops);
        self.allocator.free(entry.value_ptr.string);
    }

    for (self.streams.items) |stream| {
        if (stream) |strm|
            strm.deinit();
    }

    for (self.args) |*item|
        self.allocator.free(item.*);

    var misc_iter = self.misc_data.iterator();

    while (misc_iter.next()) |entry|
        self.allocator.free(entry.value_ptr.*);

    self.allocator.free(self.args);
    self.allocator.free(self.heap);
    self.functions.deinit();
    self.misc_data.deinit();
    self.streams.deinit(self.allocator);
    self.out.deinit(self.allocator);
}

pub fn runOp(self: *Vm, op: Operation) VmError!void {
    Telem.instance.instruction_calls += 1;

    self.pc += 1;

    switch (op.code) {
        .nop => {},
        .push => {
            if (op.string) |string| {
                try self.pushStackS(try .init(string));
            } else if (op.value) |value| {
                try self.pushStackI(value);
            } else {
                return error.PushEmpty;
            }
        },
        .add => {
            const a = try self.popStack();
            const b = try self.popStack();

            if (a.data().* != .value) return error.ValueMissing;

            if (b.data().* == .string) {
                try self.pushStackS(try b.data().string.subString(@intCast(a.data().value), null));

                return;
            }

            if (b.data().* == .value) {
                try self.pushStackI(a.data().value +% b.data().value);

                return;
            }
        },
        .sub => {
            const a = try self.popStack();
            const b = try self.popStack();

            if (a.data().* != .value) return error.ValueMissing;

            if (b.data().* == .string) {
                try self.pushStackS(try b.data().string.subString(0, @intCast(a.data().value)));

                return;
            }

            if (b.data().* == .value) {
                try self.pushStackI(b.data().value -% a.data().value);
                return;
            }
        },
        .size => {
            const a = try self.popStack();
            const b = try self.popStack();

            if (a.data().* != .value) return error.ValueMissing;
            if (b.data().* != .string) return error.StringMissing;

            const old_rope = b.data().string;
            const old = try self.allocator.print("{f}", .{old_rope});
            defer self.allocator.free(old);

            const new = try self.allocator.alloc(u8, @intCast(a.data().value));
            defer self.allocator.free(new);

            const len = @min(old.len, new.len);
            @memcpy(new[0..len], old[0..len]);

            try self.pushStackS(try .init(new));

            return;
        },
        .len => {
            const a = try self.popStack();

            if (a.data().* != .string) return error.StringMissing;

            try self.pushStackI(a.data().string.len());

            return;
        },
        .copy => {
            if (op.value == null) return error.ValueMissing;

            const a = try self.findStack(op.value.?);

            try self.pushStack(a);
        },
        .dup => {
            if (op.value == null) return error.ValueMissing;

            const a = try self.findStack(op.value.?);

            if (a.data().* == .string) {
                try self.pushStackS(try .initRef(a.data().string));
                return;
            }

            if (a.data().* == .value) {
                try self.pushStackI(a.data().value);
                return;
            }
        },
        .jmp => {
            if (op.value == null) return error.ValueMissing;

            self.pc = @as(usize, @intCast(op.value.?));
            return;
        },
        .jz => {
            const a = try self.popStack();

            if (a.data().* == .string) {
                if (a.data().string.len() == 0) {
                    self.pc = @as(usize, @intCast(op.value.?));
                }
                return;
            }

            if (a.data().* == .value) {
                if (a.data().value == 0) {
                    self.pc = @as(usize, @intCast(op.value.?));
                }
                return;
            }
        },
        .jnz => {
            const a = try self.popStack();

            if (a.data().* == .string) {
                if (a.data().string.len() != 0) {
                    self.pc = @as(usize, @intCast(op.value.?));
                }
                return;
            }

            if (a.data().* == .value) {
                if (a.data().value != 0) {
                    self.pc = @as(usize, @intCast(op.value.?));
                }
                return;
            }
        },
        .sys => {
            if (op.value) |index| {
                syscalls.SysCall.run(self, index) catch |err| {
                    switch (err) {
                        error.InvalidSys => {
                            switch (index) {
                                // panic
                                128 => {
                                    if (builtin.is_test)
                                        return error.InvalidSys
                                    else if (!Windowed.instance.debug_enabled)
                                        return error.InvalidSys
                                    else
                                        @panic("Vm Crash Called");
                                },
                                // secret
                                255 => {
                                    events.EventManager.event_syscall_run.send(.{
                                        .sysId = index,
                                    }) catch return error.InvalidSys;

                                    if (self.rsp == 0)
                                        return error.InvalidPassword;

                                    const pass = try self.popStack();

                                    if (pass.data().* != .string) return error.StringMissing;

                                    const input = try self.allocator.print("{f}", .{pass.data().string});
                                    defer self.allocator.free(input);

                                    if (std.mem.eql(u8, input, "Hi")) {
                                        try self.out.appendSlice(self.allocator, "Hello World!\n");

                                        return;
                                    }

                                    const dbg_pass = try Telem.getDebugPassword();
                                    defer self.allocator.free(dbg_pass);

                                    if (std.mem.eql(u8, input, dbg_pass)) {
                                        try self.out.appendSlice(self.allocator, "Debug Mode Enabled\n");

                                        events.EventManager.event_debug_set.send(.{
                                            .enabled = true,
                                        }) catch {
                                            return error.InvalidSys;
                                        };

                                        return;
                                    }

                                    log.warn("Debug password doesnt match {s}", .{dbg_pass});

                                    return error.InvalidPassword;
                                },
                                // misc
                                else => {
                                    return error.InvalidSys;
                                },
                            }
                        },
                        else => {
                            return err;
                        },
                    }
                };
                return;
            } else return error.ValueMissing;
        },
        .jmpf => {
            if (op.value == null) return error.ValueMissing;

            self.pc += @as(usize, @intCast(op.value.?));

            return;
        },
        .mul => {
            const a = try self.popStack();
            const b = try self.popStack();

            if (a.data().* != .value) return error.ValueMissing;
            if (b.data().* != .value) return error.ValueMissing;

            try self.pushStackI(a.data().value *% b.data().value);

            return;
        },
        .div => {
            const a = try self.popStack();
            const b = try self.popStack();

            if (a.data().* != .value) return error.ValueMissing;
            if (b.data().* != .value) return error.ValueMissing;

            if (a.data().value == 0) return error.DivZero;

            try self.pushStackI(b.data().value / a.data().value);

            return;
        },
        .mod => {
            const a = try self.popStack();
            const b = try self.popStack();

            if (a.data().* != .value) return error.ValueMissing;
            if (b.data().* != .value) return error.ValueMissing;

            if (a.data().value == 0) return error.DivZero;

            try self.pushStackI(b.data().value % a.data().value);

            return;
        },
        .land => {
            const a = try self.popStack();
            const b = try self.popStack();

            if (a.data().* != .value) return error.ValueMissing;
            if (b.data().* != .value) return error.ValueMissing;

            try self.pushStackI(a.data().value & b.data().value);

            return;
        },
        .lor => {
            const a = try self.popStack();
            const b = try self.popStack();

            if (a.data().* != .value) return error.ValueMissing;
            if (b.data().* != .value) return error.ValueMissing;

            try self.pushStackI(a.data().value | b.data().value);

            return;
        },
        .neg => {
            const a = try self.popStack();

            if (a.data().* != .value) return error.ValueMissing;

            try self.pushStackI(0 -% a.data().value);

            return;
        },
        .xor => {
            const a = try self.popStack();
            const b = try self.popStack();

            if (a.data().* != .value) return error.ValueMissing;
            if (b.data().* != .value) return error.ValueMissing;

            try self.pushStackI(a.data().value ^ b.data().value);

            return;
        },
        .lnot => {
            const a = try self.popStack();

            if (a.data().* != .value) return error.ValueMissing;

            const val: u64 = if (a.data().value == 0) 1 else 0;

            try self.pushStackI(val);

            return;
        },
        .sin => {
            const a = try self.popStack();

            if (a.data().* != .value) return error.ValueMissing;

            const val: u64 = @as(u64, @intFromFloat((std.math.sin(@as(f32, @floatFromInt(a.data().value)) * (std.math.pi * 2) / 255) + 1.0) * 127.0));

            try self.pushStackI(val);

            return;
        },
        .cos => {
            const a = try self.popStack();

            if (a.data().* != .value) return error.ValueMissing;

            const val: u64 = @as(u64, @intFromFloat((std.math.cos(@as(f32, @floatFromInt(a.data().value)) * (std.math.pi * 2) / 255) + 1.0) * 127.0));

            try self.pushStackI(val);

            return;
        },
        .asign => {
            const a = try self.popStack();
            const b = try self.popStack();

            try self.pushStack(a);

            try self.replaceStack(b, a);

            return;
        },
        .disc => {
            if (op.value == null) return error.ValueMissing;
            if (op.value.? > self.rsp) return error.StackUnderflow;

            switch (op.value.?) {
                0 => {
                    self.rsp -= 1;
                },
                else => {
                    const items = self.stack[self.rsp - @as(usize, @intCast(op.value.?)) .. self.rsp];
                    self.rsp -= @as(u8, @intCast(op.value.?)) + 1;
                    std.mem.copyForwards(Pool.ObjectRef, self.stack[self.rsp .. self.rsp + items.len], items);
                    self.rsp += items.len;
                },
            }
        },
        .eq => {
            const a = try self.popStack();
            const b = try self.popStack();

            if (a.data().* == .string) {
                if (b.data().* == .string) {
                    const val: u64 = if (a.data().string.eql(b.data().string)) 1 else 0;
                    try self.pushStackI(val);
                } else if (b.data().* == .value) {
                    var val: u64 = 0;
                    if (!a.data().string.empty() and a.data().string.index(0) == @as(u8, @intCast(@mod(b.data().value, 256)))) val = 1;
                    if (a.data().string.empty() and b.data().value == 0) val = 1;
                    try self.pushStackI(val);
                }
            }

            if (a.data().* == .value) {
                if (b.data().* == .string) {
                    var val: u64 = 0;
                    if (!b.data().string.empty() and b.data().string.index(0) == @as(u8, @intCast(@mod(a.data().value, 256)))) val = 1;
                    if (b.data().string.empty() and a.data().value == 0) val = 1;
                    try self.pushStackI(val);
                } else if (b.data().* == .value) {
                    const val: u64 = if (a.data().value == b.data().value) 1 else 0;
                    try self.pushStackI(val);
                }
            }
        },
        .less => {
            const a = try self.popStack();
            const b = try self.popStack();

            if (a.data().* != .value) return error.ValueMissing;
            if (b.data().* != .value) return error.ValueMissing;

            const val: u64 = if (a.data().value > b.data().value) 1 else 0;
            try self.pushStackI(val);
            return;
        },
        .greater => {
            const a = try self.popStack();
            const b = try self.popStack();

            if (a.data().* != .value) return error.ValueMissing;
            if (b.data().* != .value) return error.ValueMissing;

            const val: u64 = if (a.data().value < b.data().value) 1 else 0;
            try self.pushStackI(val);
            return;
        },
        .getb => {
            const a = try self.popStack();

            if (a.data().* == .string) {
                if (a.data().string.index(0)) |ch| {
                    const val = @as(u64, @intCast(ch));
                    try self.pushStackI(val);
                } else {
                    try self.pushStackI(0);
                }
                return;
            }

            if (a.data().* == .value) {
                try self.pushStackS(try .init(std.mem.asBytes(&a.data().value)[0..1]));

                return;
            }
        },
        .ret => {
            if (self.return_rsp == 0) return error.CallStackUnderflow;

            self.return_rsp -= 1;
            self.pc = @as(usize, @intCast(self.return_stack[self.return_rsp].location));
            self.inside_fn = self.return_stack[self.return_rsp].function;
            return;
        },
        .call => {
            if (self.return_rsp >= self.return_stack.len - 1) return error.CallStackOverflow;

            if (op.string) |string| {
                self.return_stack[self.return_rsp].location = self.pc;
                self.return_stack[self.return_rsp].function = self.inside_fn;
                self.pc = 0;
                self.inside_fn = string;
                self.return_rsp += 1;

                return;
            }

            if (op.value) |value| {
                self.return_stack[self.return_rsp].location = self.pc;
                self.return_stack[self.return_rsp].function = self.inside_fn;
                self.pc = @as(usize, @intCast(value));
                self.return_rsp += 1;

                return;
            }

            const name = try self.popStack();

            if (name.data().* != .string) return error.StringMissing;

            self.return_stack[self.return_rsp].location = self.pc;
            self.return_stack[self.return_rsp].function = self.inside_fn;
            self.pc = 0;

            const name_value = try self.allocator.print("{f}", .{name.data().string});
            defer self.allocator.free(name_value);

            if (self.functions.getEntry(name_value)) |entry| {
                self.inside_fn = entry.key_ptr.*;
            } else return error.FunctionMissing;

            self.return_rsp += 1;
        },
        .cat => {
            const b = try self.popStack();
            const a = try self.popStack();

            if (a.data().* != .string) return error.StringMissing;

            if (b.data().* == .string) {
                try self.pushStackS(try a.data().string.cat(b.data().string));
            } else if (b.data().* == .value) {
                const b_value = b.data();

                const b_item: Rope = try .init(std.mem.asBytes(&b_value.value));
                defer b_item.deinit();

                try self.pushStackS(try a.data().string.cat(b_item));
            }
        },
        .create => {
            const b = try self.popStack();

            if (b.data().* != .value) return error.ValueMissing;

            const adds = try self.allocator.alloc(u8, @intCast(b.data().value));
            defer self.allocator.free(adds);

            @memset(adds, 0);

            try self.pushStackS(try .init(adds));
        },
        .random => {
            const val: u64 = self.rnd.random().int(u64);

            try self.pushStackI(val);
        },
        .seed => {
            const seed = try self.popStack();

            if (seed.data().* != .value) return error.ValueMissing;

            self.rnd.seed(seed.data().value);
        },
        .zero => {
            const b = try self.findStack(0);

            if (b.data().* != .string) return error.ValueMissing;

            const adds = try self.allocator.alloc(u8, b.data().string.len());
            defer self.allocator.free(adds);

            @memset(adds, 0);

            try self.pushStackS(try .init(adds));
        },
        .mem => {
            const a = try self.popStack();

            if (a.data().* != .value) return error.ValueMissing;

            if (Pool.find(@intCast(a.data().value))) |obj| {
                try self.pushStack(obj);
            } else {
                return error.InvalidAddr;
            }
        },
        .disc_at => {
            if (op.value == null) return error.ValueMissing;
            if (op.value.? > self.rsp) return error.StackUnderflow;

            const start = try self.popStack();

            if (start.data().* != .value) return error.ValueMissing;

            const start_v: usize = @intCast(start.data().value);
            if (op.value.? + start_v > self.rsp) return error.StackUnderflow;

            const items = self.stack[self.rsp - start_v .. self.rsp];
            self.rsp -= start_v;
            self.rsp -= @intCast(op.value.?);

            std.mem.copyForwards(Pool.ObjectRef, self.stack[self.rsp .. self.rsp + items.len], items);
            self.rsp += items.len;
        },
        _ => return error.InvalidOp,
    }
}

pub fn loadList(self: *Vm, ops: []const Operation) !void {
    const list = try self.allocator.alloc(Operation, ops.len);

    for (ops, 0..) |_, idx| {
        list[idx] = ops[idx];

        if (ops[idx].string) |string| {
            const str = try self.allocator.alloc(u8, string.len);

            for (string, 0..) |_, jdx| {
                str[jdx] = string[jdx];
            }

            list[idx].string = str;
        }
    }

    self.code = list;
}

pub fn stringToOps(self: *Vm, conts: []const u8) VmError![]const Operation {
    var ops: std.ArrayList(Operation) = .empty;
    errdefer {
        var temp: std.ArrayList(u8) = .empty;
        defer temp.deinit(self.allocator);

        temp.print(self.allocator, "{{", .{}) catch unreachable;
        for (ops.items, 0..) |item, idx| {
            if (idx != 0)
                temp.print(self.allocator, ", ", .{}) catch unreachable;

            temp.print(self.allocator, "{f}", .{item}) catch unreachable;
        }
        temp.print(self.allocator, "}}", .{}) catch unreachable;

        // Dont need this log when im testing as the test implies it works
        if (!builtin.is_test)
            log.warn("Vm operation parsing failed at {s}", .{temp.items});

        ops.deinit(self.allocator);
    }

    var parse_ptr: usize = 0;
    while (parse_ptr < conts.len) {
        if (parse_ptr >= conts.len) {
            return error.InvalidAsm;
        }
        const code: Operation.Code = std.enums.fromInt(Operation.Code, conts[parse_ptr]) orelse {
            log.warn("Couldnt grab operation code", .{});
            return error.InvalidAsm;
        };
        parse_ptr += 1;
        if (parse_ptr >= conts.len) {
            log.warn("Incomplete operation parameters", .{});
            return error.InvalidAsm;
        }
        const kind = conts[parse_ptr];
        parse_ptr += 1;

        if (kind == 1) {
            if (parse_ptr + 7 >= conts.len) {
                return error.InvalidAsm;
            }
            const value = @as(u64, @bitCast(conts[parse_ptr..][0..8].*));

            parse_ptr += 8;

            try ops.append(self.allocator, Vm.Operation{
                .code = code,
                .value = value,
            });
        } else if (kind == 2) {
            var buff_ptr: usize = 0;
            while (parse_ptr + buff_ptr < conts.len and conts[parse_ptr + buff_ptr] != 0) {
                buff_ptr += 1;
                if (buff_ptr + parse_ptr >= conts.len) {
                    return error.InvalidAsm;
                }
            }
            try ops.append(self.allocator, Vm.Operation{
                .code = code,
                .string = conts[parse_ptr .. parse_ptr + buff_ptr],
            });
            parse_ptr += buff_ptr + 1;
        } else if (kind == 3) {
            if (parse_ptr >= conts.len) {
                return error.InvalidAsm;
            }
            const value = conts[parse_ptr];
            parse_ptr += 1;

            try ops.append(self.allocator, Vm.Operation{
                .code = code,
                .value = @as(u64, @intCast(value)),
            });
        } else if (kind == 0) {
            try ops.append(self.allocator, Vm.Operation{
                .code = code,
            });
        } else {
            log.warn("Invalid operation kind", .{});
            return error.InvalidAsm;
        }
    }

    return ops.toOwnedSlice(self.allocator);
}

pub fn loadString(self: *Vm, conts: []const u8) !void {
    const ops = try self.stringToOps(conts);
    defer self.allocator.free(ops);

    try self.loadList(ops);
}

pub fn done(self: *Vm) bool {
    return self.code == null or self.stopped or (self.pc >= self.code.?.len and self.inside_fn == null);
}

pub fn backtrace(self: *Vm, i: u8) ![]const u8 {
    if (i == 0)
        return self.allocator.print("{}: {s} {}", .{ i, self.inside_fn orelse MAIN_NAME, self.pc });

    const bt = try self.backtrace(i - 1);
    defer self.allocator.free(bt);

    return self.allocator.print("{}: {s} {}\n{s}", .{ i, self.return_stack[i - 1].function orelse MAIN_NAME, self.return_stack[i - 1].location, bt });
}

pub fn getOp(self: *Vm) ![]u8 {
    const bt = try self.backtrace(self.return_rsp);
    defer self.allocator.free(bt);

    const oper = if (self.inside_fn) |inside|
        if (self.functions.getPtr(inside)) |func|
            func.*.ops[self.pc - 1]
        else {
            return self.allocator.print(
                "In function '{s}?' @ {}:\n  Operation: ?\n\n{s}",
                .{ self.inside_fn orelse MAIN_NAME, self.pc, bt },
            );
        }
    else if (self.code) |code|
        if (self.pc != 0)
            code[self.pc - 1]
        else
            Operation{ .code = .nop }
    else
        Operation{ .code = .nop };

    return self.allocator.print(
        "In function '{s}' @ {}:\n  Operation: {f}\n{s}",
        .{ self.inside_fn orelse MAIN_NAME, self.pc, oper, bt },
    );
}

pub fn getOper(self: *Vm) !?Operation {
    if (self.inside_fn) |inside| {
        if (self.functions.getPtr(inside)) |func| {
            if (func.*.ops.len <= self.pc) return .{
                .code = .ret,
            };

            return func.*.ops[self.pc];
        }

        log.err("Could not find function '{s}' while inside {any}", .{ inside, self.functions.get(inside) });

        return error.UnknownFunction;
    } else {
        return if (self.code) |code|
            if (code.len <= self.pc)
                null
            else
                code[self.pc]
        else
            null;
    }

    return null;
}

pub fn runStep(self: *Vm) !bool {
    const oper = try self.getOper() orelse return true;

    try self.runOp(oper);

    std.Thread.yield() catch {};

    return self.done();
}

pub fn runAll(self: *Vm) !void {
    while (!try self.runStep()) {}
}

pub fn runTime(self: *Vm, time: std.Io.Duration, comptime _: bool) !bool {
    if (self.code == null) return error.InvalidASM;

    if (self.code.?.len == 0) {
        self.stopped = true;
        return true;
    }

    if (self.yield_data) |yield_data| {
        self.yield_timer = .fromMicroseconds(self.yield_timer.toMicroseconds() + time.toMicroseconds());
        if (self.yield_timer.toMilliseconds() > 500) {
            self.yield_timer = .fromMicroseconds(self.yield_timer.toMicroseconds() - 500 * std.time.us_per_ms);
            if (try yield_data.check(yield_data.data, self)) {
                yield_data.deinit(yield_data.data, self);

                self.yield_data = null;
            } else return self.done();
        } else return self.done();
    }

    const start = std.Io.Clock.awake.now(util.io);
    const target = start.addDuration(time);

    var exec: usize = 0;

    while (!self.done() and !self.yield) {
        const current = std.Io.Clock.awake.now(util.io);
        if (current.compare(.gte, target))
            break;

        if (try self.runStep()) {
            self.stopped = true;
            return true;
        }

        exec += 1;
    }

    self.last_exec = exec;
    self.yield = false;

    return self.done();
}

pub fn runNum(self: *Vm, num: u64) !bool {
    for (0..num) |_| {
        if (self.runStep() catch |err| {
            return err;
        }) {
            return true;
        }
    }

    return self.done();
}

pub fn markData(self: *Vm) !void {
    if (self.stopped) return;

    for (self.stack[0..self.rsp]) |entry| {
        try entry.mark();
    }

    for (self.heap) |entry|
        if (entry) |e|
            try e.mark();
}

test "Vm Compile bad returns error" {
    const cmd_args = try std.testing.allocator.dupe(u8, "test");
    const vm_args = try std.testing.allocator.dupe([]const u8, &.{cmd_args});

    var vm = Vm.init(std.testing.allocator, .root, vm_args, false);
    defer vm.deinit();

    try std.testing.expectError(error.InvalidAsm, vm.stringToOps("\x00"));
    try std.testing.expectError(error.InvalidAsm, vm.stringToOps("\x00\x02\x01"));
    try std.testing.expectError(error.InvalidAsm, vm.stringToOps("\x00\x01\x01"));
    try std.testing.expectError(error.InvalidAsm, vm.stringToOps("\x00\x03"));
}

test "Vm input fuzzing" {
    const Context = struct {
        vm: *Vm,

        fn testStringToOps(context: @This(), smith: *std.testing.Smith) !void {
            var input_buf: [1024]u8 = undefined;
            const input_len = smith.slice(&input_buf);
            const input = input_buf[0..input_len];

            const ops = context.vm.stringToOps(input) catch |err| switch (err) {
                error.InvalidAsm => return,
                else => |e| return e,
            };
            defer std.testing.allocator.free(ops);
        }
    };

    const cmd_args = try std.testing.allocator.dupe(u8, "test");
    const vm_args = try std.testing.allocator.dupe([]const u8, &.{cmd_args});

    var vm = Vm.init(std.testing.allocator, .root, vm_args, false);
    defer vm.deinit();

    try std.testing.fuzz(Context{ .vm = &vm }, Context.testStringToOps, .{});
}

// TODO: vm operation fuzzing
