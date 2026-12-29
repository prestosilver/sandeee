const std = @import("std");

pub fn main(init: std.process.Init) !void {
    var args = try init.minimal.args.iterateAllocator(init.gpa);
    defer args.deinit();

    _ = args.next();

    const output_file = args.next() orelse return error.MissingOutputFile;
    const version_id = args.next() orelse return error.MissingVersionId;
    const version_name = args.next() orelse return error.MissingVersionName;
    const debuggable = args.next() orelse return error.MissingDebuggable;

    var out_file = std.Io.Dir.cwd().createFile(init.io, output_file, .{ .exclusive = true }) catch |err| switch (err) {
        error.PathAlreadyExists => try std.Io.Dir.cwd().openFile(init.io, output_file, .{}),
        else => |e| return e,
    };
    defer out_file.close(init.io);

    var writer_buf: [1024]u8 = undefined;
    var writer = out_file.writer(init.io, &writer_buf);
    defer writer.flush() catch {};

    try writer.interface.print(
        \\<?xml version="1.0" encoding="utf-8"?>
        \\<manifest
        \\    xmlns:android="http://schemas.android.com/apk/res/android"
        \\    package="com.prestosilver.sandeee"
        \\    android:versionCode="{s}"
        \\    android:versionName="{s}">
        \\    <uses-sdk android:minSdkVersion="26" android:targetSdkVersion="33" />
        \\    <uses-feature android:glEsVersion="0x00020000" android:required="true" />
        \\    <uses-permission android:name="android.permission.INTERNET" />
        \\    <uses-permission android:name="android.permission.ACCESS_NETWORK_STATE" />
        \\    <application
        \\        android:appCategory="game"
        \\        android:hasFragileUserData="true"
        \\        android:label="@string/app_name"
        \\        android:icon="@mipmap/ic_launcher"
        \\        android:debuggable="{s}">
        \\        <activity
        \\            android:name="com.prestosilver.sandeee.SandEEEActivity"
        \\            android:configChanges="orientation|screenLayout|screenSize"
        \\            android:exported="true">
        \\            <intent-filter>
        \\                <action android:name="android.intent.action.MAIN" />
        \\                <category android:name="android.intent.category.LAUNCHER" />
        \\            </intent-filter>
        \\        </activity>
        \\    </application>
        \\</manifest>
    , .{ version_id, version_name, debuggable });
}
