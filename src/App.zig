const std = @import("std");
const builtin = @import("builtin");
const dvui = @import("dvui");
const clarg = @import("clarg");
const Arg = clarg.Arg;
const raydbg = @import("raydbg.zig");
const State = @import("State.zig");

pub const dvui_app: dvui.App = .{
    .config = .{
        .options = .{
            .size = .{ .w = 800.0, .h = 600.0 },
            .min_size = .{ .w = 250.0, .h = 350.0 },
            .title = "Ray Debugger",
        },
    },
    .frameFn = frame,
    .initFn = init,
    .deinitFn = deinit,
};

var orig_content_scale: f32 = 1.0;
var debug_allocator: std.heap.DebugAllocator(.{}) = .init;
var allocator: std.mem.Allocator = undefined;
var is_debug: bool = false;
var code_scroll_offset: f32 = 0;

const Args = struct {
    file: Arg(.string) = .{ .desc = "file path", .positional = true, .required = true },
};

// Runs before the first frame, after backend and dvui.Window.init()
// - runs between win.begin()/win.end()
pub fn init(win: *dvui.Window) !void {
    switch (builtin.mode) {
        .Debug, .ReleaseSafe => {
            allocator = debug_allocator.allocator();
            is_debug = true;
        },
        .ReleaseFast, .ReleaseSmall => {
            allocator = std.heap.smp_allocator;
            is_debug = false;
        },
    }

    const args = try std.process.argsAlloc(allocator);
    defer std.process.argsFree(allocator, args);

    var diag: clarg.Diag = .empty;
    const parsed = try clarg.parse(Args, args, &diag, .{});
    const content = try std.fs.cwd().readFileAlloc(allocator, parsed.file orelse @panic("Input file missig"), 9999999);

    raydbg.state = try allocator.create(State);
    raydbg.state.* = .{
        .content = content,
    };

    orig_content_scale = win.content_scale;
}

// Run as app is shutting own before dvui.Window.deinit()
pub fn deinit() void {
    allocator.free(raydbg.state.content);
    allocator.destroy(raydbg.state);

    if (is_debug) {
        std.debug.assert(debug_allocator.deinit() == .ok);
    }
}

pub fn frame() !dvui.App.Result {
    var scaler = dvui.scale(@src(), .{ .scale = &dvui.currentWindow().content_scale, .pinch_zoom = .global }, .{ .rect = .cast(dvui.windowRect()) });
    scaler.deinit();

    {
        var hbox = dvui.box(@src(), .{ .dir = .horizontal }, .{ .style = .window, .background = true, .expand = .horizontal });
        defer hbox.deinit();

        var m = dvui.menu(@src(), .horizontal, .{});
        defer m.deinit();

        if (dvui.menuItemLabel(@src(), "File", .{ .submenu = true }, .{})) |r| {
            var fw = dvui.floatingMenu(@src(), .{ .from = r }, .{});
            defer fw.deinit();

            if (dvui.menuItemLabel(@src(), "Close Menu", .{}, .{ .expand = .horizontal }) != null) {
                m.close();
            }

            if (dvui.backend.kind != .web) {
                if (dvui.menuItemLabel(@src(), "Exit", .{}, .{ .expand = .horizontal }) != null) {
                    return .close;
                }
            }
        }

        if (dvui.menuItemLabel(@src(), "Debug", .{ .submenu = true }, .{})) |r| {
            var fw = dvui.floatingMenu(@src(), .{ .from = r }, .{});
            defer fw.deinit();

            if (dvui.menuItemLabel(@src(), "Demo", .{}, .{ .expand = .horizontal }) != null) {
                dvui.Examples.show_demo_window = true;
            }

            if (dvui.menuItemLabel(@src(), "Debug window", .{}, .{ .expand = .horizontal }) != null) {
                dvui.toggleDebugWindow();
            }
        }
    }

    {
        var hbox = dvui.box(@src(), .{ .dir = .horizontal }, .{ .background = true, .expand = .horizontal });
        defer hbox.deinit();

        if (tooltipButton(@src(), "continue", dvui.entypo.controller_play)) {
            //
        }

        if (tooltipButton(@src(), "break", dvui.entypo.controller_pause)) {
            //
        }

        if (tooltipButton(@src(), "next", dvui.entypo.controller_next)) {
            //
        }

        if (tooltipButton(@src(), "restart", dvui.entypo.cw)) {
            //
        }
    }

    {
        var main_frame = dvui.paned(
            @src(),
            .{ .collapsed_size = 0, .direction = .vertical },
            .{ .expand = .both },
        );
        defer main_frame.deinit();

        if (main_frame.showFirst()) {
            var paned = dvui.paned(
                @src(),
                .{ .collapsed_size = 0, .direction = .horizontal, .handle_margin = 1 },
                .{ .background = true, .expand = .both },
            );
            defer paned.deinit();

            if (paned.showFirst()) {
                const si_main = dvui.dataGetPtrDefault(null, paned.data().id, "siMain", dvui.ScrollInfo, .{ .horizontal = .auto });
                const si_lines = dvui.dataGetPtrDefault(null, paned.data().id, "si_lines", dvui.ScrollInfo, .{ .horizontal = .auto });

                const fv = si_main.viewport.topLeft();
                var main_area = dvui.ScrollAreaWidget.init(@src(), .{ .scroll_info = si_main, .frame_viewport = fv }, .{ .expand = .both, .max_size_content = .height(300), .background = false });
                defer main_area.deinit();
                main_area.installScrollBars();

                var hbox = dvui.box(@src(), .{ .dir = .horizontal }, .{ .expand = .both });
                defer hbox.deinit();

                {
                    var scroll = dvui.scrollArea(
                        @src(),
                        .{ .scroll_info = si_lines, .vertical_bar = .hide },
                        .{ .expand = .vertical },
                    );
                    defer scroll.deinit();

                    var lines = dvui.textLayout(@src(), .{}, .{ .expand = .vertical, .border = .all(1) });
                    defer lines.deinit();

                    const line_count = std.mem.count(u8, raydbg.state.content, "\n");

                    for (0..line_count) |i| {
                        var buf: [5]u8 = undefined;
                        lines.addText(try std.fmt.bufPrint(&buf, "{:>4}\n", .{i}), .{});
                    }
                }

                {
                    var scontainer = dvui.ScrollContainerWidget.init(
                        @src(),
                        si_main,
                        .{ .scroll_area = &main_area },
                        .{ .style = .content, .expand = .both },
                    );
                    scontainer.install();
                    defer scontainer.deinit();
                    scontainer.processEvents();
                    scontainer.processVelocity();

                    var code = dvui.textLayout(@src(), .{ .break_lines = false }, .{ .expand = .both, .border = .all(1) });
                    defer code.deinit();

                    code.addText(raydbg.state.content, .{});
                }

                if (si_lines.viewport.y != fv.y) si_main.viewport.y = si_lines.viewport.y;
                if (si_main.viewport.y != fv.y) si_lines.viewport.y = si_main.viewport.y;
            }

            if (paned.showSecond()) {
                var vbox = dvui.box(@src(), .{ .dir = .vertical }, .{ .expand = .both, .border = .all(1) });
                defer vbox.deinit();

                if (dvui.expander(@src(), "Locals", .{ .default_expanded = true }, .{})) {
                    //
                }
                if (dvui.expander(@src(), "Globals", .{}, .{})) {
                    //
                }
                if (dvui.expander(@src(), "Stack", .{}, .{})) {
                    //
                }
            }
        }

        if (main_frame.showSecond()) {
            var vbox = dvui.box(
                @src(),
                .{ .dir = .vertical },
                .{ .min_size_content = .{ .h = 100 }, .expand = .both, .background = true, .border = .all(1) },
            );
            defer vbox.deinit();

            {
                var console = dvui.textLayout(@src(), .{}, .{ .expand = .both });
                defer console.deinit();
                console.addText("Je suis ton pere", .{});
            }

            _ = dvui.separator(@src(), .{ .expand = .horizontal, .min_size_content = .all(1) });

            {
                var cli = dvui.textEntry(
                    @src(),
                    .{ .placeholder = "Command line" },
                    .{ .expand = .horizontal, .border = .all(0) },
                );
                defer cli.deinit();
            }
        }
    }

    // look at demo() for examples of dvui widgets, shows in a floating window
    dvui.Examples.demo();

    return .ok;
}

fn tooltipButton(src: std.builtin.SourceLocation, comptime tooltip: []const u8, icon: []const u8) bool {
    var ttout: dvui.WidgetData = undefined;
    const clicked = dvui.buttonIcon(src, tooltip, icon, .{ .draw_focus = false }, .{}, .{ .background = false, .gravity_y = 0.5, .data_out = &ttout, .id_extra = 1 });
    dvui.tooltip(src, .{ .active_rect = ttout.borderRectScale().r, .position = .vertical }, tooltip, .{}, .{});

    return clicked;
}
