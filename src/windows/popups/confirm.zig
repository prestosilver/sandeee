const std = @import("std");

const drawers = @import("../../drawers.zig");
const system = @import("../../system.zig");
const events = @import("../../events.zig");
const math = @import("../../math.zig");
const util = @import("../../util.zig");

const Sprite = drawers.Sprite;
const Popup = drawers.Popup;

const Rect = math.Rect;
const Vec2 = math.Vec2;
const Color = math.Color;

const ShaderManager = util.ShaderManager;
const FontManager = util.FontManager;
const SpriteBatch = util.SpriteBatch;
const Shader = util.Shader;
const Font = util.Font;
const allocator = util.allocator;

const files = system.files;

const EventManager = events.EventManager;
const window_events = events.windows;

var outline_sprites = [_]Sprite{
    .atlas(.static(.ui), .{
        .source = .{ .x = 2.0 / 8.0, .y = 0.0 / 8.0, .w = 1.0 / 8.0, .h = 1.0 / 8.0 },
        .size = .{ .w = 32, .h = 32 },
    }),
    .atlas(.static(.ui), .{
        .source = .{ .x = 3.0 / 8.0, .y = 0.0 / 8.0, .w = 1.0 / 8.0, .h = 1.0 / 8.0 },
        .size = .{ .w = 32, .h = 32 },
    }),
};

const SubmitError = std.mem.Allocator.Error || system.files.FileError;

pub const PopupConfirm = struct {
    const Self = @This();

    pub const ConfirmButton = struct {
        text: []const u8,
        calls: *const fn (*const anyopaque) SubmitError!void,
    };

    pub fn initButtonsFromStruct(comptime T: anytype) []const ConfirmButton {
        const type_info = @typeInfo(T);
        if (type_info != .@"struct")
            @compileError("expected struct");

        const len: usize = comptime blk: {
            var len: usize = 0;

            for (type_info.@"struct".decl_names) |name| {
                const info = @typeInfo(@TypeOf(@field(T, name)));
                if (info != .@"fn") {
                    continue;
                }

                len += 1;
            }
            break :blk len;
        };

        const result: [len]ConfirmButton = comptime blk: {
            var res: [len]ConfirmButton = undefined;

            var idx = 0;

            for (type_info.@"struct".decl_names) |name| {
                const info = @typeInfo(@TypeOf(@field(T, name)));
                if (info != .@"fn")
                    continue;

                const text = std.fmt.comptimePrint("{c}{s}", .{ std.ascii.toUpper(name[0]), name[1..] });

                res[idx] = .{
                    .text = text,
                    .calls = @ptrCast(&@field(T, name)),
                };

                idx += 1;
            }
            break :blk res;
        };

        return &result;
    }

    data: *const anyopaque,
    message: []const u8,
    buttons: []const ConfirmButton,

    single_width: f32 = 1,

    pub fn draw(self: *Self, bnds: Rect) !void {
        const font = FontManager.get(.static(.main)).?;

        const midy = bnds.y + bnds.h / 2;

        try font.draw(.{
            .pos = bnds.location(),
            .text = self.message,
            .color = .black,
        });

        self.single_width = bnds.w / @as(f32, @floatFromInt(self.buttons.len));

        for (self.buttons, 0..) |btn, idx| {
            const width = font.sizeText(.{
                .text = btn.text,
            }).w;

            const startx = ((self.single_width - width) / 2) + bnds.x + (self.single_width) * @as(f32, @floatFromInt(idx));

            outline_sprites[0].data.size = .{
                .w = width + 10,
                .h = font.size + 8,
            };
            outline_sprites[1].data.size = .{
                .w = width + 6,
                .h = font.size + 4,
            };

            const shader = ShaderManager.get(.static(.base)).?;

            try SpriteBatch.global.draw(Sprite, &outline_sprites[0], shader, .{ .x = startx - 4, .y = midy - 4 });
            try SpriteBatch.global.draw(Sprite, &outline_sprites[1], shader, .{ .x = startx - 2, .y = midy - 2 });

            try font.draw(.{
                .pos = .{
                    .x = startx,
                    .y = midy,
                },
                .text = btn.text,
            });
        }
    }

    pub fn click(self: *Self, pos: Vec2) !void {
        const idx: usize = @intFromFloat(pos.x / self.single_width);

        if (idx > self.buttons.len) return;

        try self.buttons[idx].calls(self.data);
        try events.EventManager.event_popup_close.send(.{ .popup_conts = self });
    }

    pub fn deinit(self: *Self) void {
        allocator.free(self.message);
        allocator.destroy(self);
    }
};
