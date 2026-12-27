pub const Stream = @import("system/Stream.zig");
pub const Opener = @import("system/Opener.zig");
pub const Config = @import("system/Config.zig");
pub const Shell = @import("system/Shell.zig");
pub const Telem = @import("system/Telem.zig");
pub const Mail = @import("system/Mail.zig");
pub const Vm = @import("system/Vm.zig");
pub const Io = @import("system/Io.zig");
pub const syscalls = @import("system/syscalls.zig");
pub const headless = @import("system/headless.zig");
pub const files = @import("system/files.zig");
pub const pseudo = @import("system/pseudo.zig");

test {
    _ = headless;
    _ = Shell;
    _ = Vm;
    _ = Config;
}
