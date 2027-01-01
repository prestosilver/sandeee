const std = @import("std");
const builtin = @import("builtin");

const TextureNames = enum { err, sad, none, window, ui, icons, big_icons, white, email_logo, bar, bios, logo, load, wallpaper, bar_logo, cursor };
const ShaderNames = enum { base, font, crt, clear };
const SoundNames = enum { bg, blip, select, message, login, logout };
const FontNames = enum { bios, main };

pub var io: std.Io = if (builtin.is_test)
    std.testing.io
else
    undefined;

pub var env: *const std.process.Environ = if (builtin.is_test)
    &.empty
else
    undefined;

pub const allocator = if (builtin.is_test)
    std.testing.allocator
else
    Allocator.allocator;

pub const ResourceManager = @import("util/ResourceManager.zig").ResourceManager;

pub const storage = @import("util/storage.zig");
pub const logger = @import("util/log.zig");
pub const panic = @import("util/panic.zig");
pub const http = @import("util/http.zig");
pub const meta = @import("util/meta.zig");
pub const log = @import("util/log.zig").log;
pub const TextureManager = ResourceManager(Texture, .{
    .StaticName = TextureNames,
    .index_bits = 16,
});
pub const ShaderManager = ResourceManager(Shader, .{
    .StaticName = ShaderNames,
    .index_bits = 4,
});
pub const SoundManager = ResourceManager(Audio.Sound, .{
    .StaticName = SoundNames,
    .index_bits = 16,
});
pub const FontManager = ResourceManager(Font, .{
    .StaticName = FontNames,
    .index_bits = 4,
});
pub const SpriteBatch = @import("util/SpriteBatch.zig");
pub const DiskSorter = @import("util/DiskSorter.zig");
pub const Allocator = @import("util/Allocator.zig");
pub const VertArray = @import("util/VertArray.zig");
pub const Graphics = @import("util/Graphics.zig");
pub const Texture = @import("util/Texture.zig");
pub const Shader = @import("util/Shader.zig");
pub const Audio = @import("util/Audio.zig");
pub const Crypt = @import("util/Crypt.zig");
pub const Rope = @import("util/RopeOld.zig");
pub const Font = @import("util/Font.zig");
pub const Url = @import("util/Url.zig");
pub const Eln = @import("util/Eln.zig");

pub inline fn deinitAllocator() void {
    if (!builtin.link_libc or !Allocator.useclib) {
        std.debug.assert(Allocator.gpa.deinit() == .ok);
    }
}

test {
    _ = Eln;
    _ = Rope;
    _ = storage;
    _ = Url;
    _ = Crypt;
}
