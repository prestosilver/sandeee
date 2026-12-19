const std = @import("std");

const loaders = @import("../loaders.zig");

const Self = @This();

time: u64,

pub fn load(self: *const Self) loaders.Loader.LoaderError!void {
    std.time.sleep(self.time * 1_000_000);
}
