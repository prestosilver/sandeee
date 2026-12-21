const std = @import("std");

const ui = @import("../ui.zig");

const Element = ui.Element;

pub const Ease = enum {
    linear,
    in_quad,
    out_quad,
    in_out_quad,
    in_cubic,
    out_cubic,
    in_out_cubic,
    out_bounce,
    out_elastic,
    out_back,

    pub fn apply(self: Ease, pc: f32) f32 {
        return switch (self) {
            .linear => pc,
            .in_quad => pc * pc,
            .out_quad => pc * (2.0 - pc),
            .in_out_quad => if (pc < 0.5) 2.0 * pc * pc else -1.0 + (4.0 - 2.0 * pc) * pc,
            .in_cubic => pc * pc * pc,
            .out_cubic => blk: {
                const rpc = pc - 1.0;
                break :blk rpc * rpc * rpc + 1.0;
            },
            .in_out_cubic => if (pc < 0.5) 4.0 * pc * pc * pc else (pc - 1.0) * (2.0 * pc - 2.0) * (2.0 * pc - 2.0) + 1.0,
            .out_bounce => blk: {
                var t = pc;
                const n1 = 7.5625;
                const d1 = 2.75;
                if (t < 1.0 / d1) break :blk n1 * t * t;
                if (t < 2.0 / d1) {
                    t -= 1.5 / d1;
                    break :blk n1 * t * t + 0.75;
                }
                if (t < 2.5 / d1) {
                    t -= 2.25 / d1;
                    break :blk n1 * t * t + 0.9375;
                }
                t -= 2.625 / d1;
                break :blk n1 * t * t + 0.984375;
            },
            .out_elastic => blk: {
                if (pc == 0.0 or pc == 1.0) break :blk pc;
                const c4 = (2.0 * std.math.pi) / 3.0;
                break :blk std.math.pow(f32, 2.0, -10.0 * pc) * std.math.sin((pc * 10.0 - 0.75) * c4) + 1.0;
            },
            .out_back => blk: {
                const c1 = 1.70158;
                const c3 = c1 + 1.0;
                const rpc = pc - 1.0;
                break :blk 1.0 + c3 * rpc * rpc * rpc + c1 * rpc * rpc;
            },
        };
    }
};

const Self = @This();

target: *f32,
from: f32,
to: f32,

elapsed: std.Io.Duration = .zero,
duration: std.Io.Duration,

ease: Ease = .linear,

done: bool = false,
owner: *Element,
on_complete_data: ?*anyopaque = null,
on_complete_fn: ?*const fn (*Element, ?*anyopaque) void = null,

pub fn tick(self: *Self, dt: f32) void {
    const elapsed_us: f32 = @floatFromInt(self.elapsed.toMicroseconds());
    const total_us: f32 = @floatFromInt(self.duration.toMicroseconds());

    const new_elapsed_us = elapsed_us + dt * std.time.us_per_s;
    self.elapsed = .fromMicroseconds(@intFromFloat(new_elapsed_us));

    const elapsed_pc = @min(1.0, new_elapsed_us / total_us);
    const eased_pc = self.ease.apply(elapsed_pc);

    self.target.* = self.from + (self.to - self.from) * eased_pc; // lerp
    self.done = elapsed_pc >= 1.0;
}

pub fn onComplete(self: *const Self) void {
    if (self.on_complete_fn) |on_complete| {
        on_complete(self.owner, self.on_complete_data);
    }
}
