const std = @import("std");
const dvui = @import("dvui");
const Backend = @import("backend");
const App = @import("App.zig");
const State = @import("State.zig");

pub const dvui_app = App.dvui_app;
pub const main = dvui.App.main;

// Global pointers
pub var state: *State = undefined;
