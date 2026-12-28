// Custom vector icon paths (24x24 viewBox) for the AppIcon component.
// Hand-authored for custom-bar; stroke/fill are tinted with Pywal colours.
.pragma library

var SLASH = "M4.4 4.4 L19.6 19.6";
var SPEAKER = "M2.7 9.4 H6.1 L10.5 5.6 C11 5.2 11.7 5.5 11.7 6.2 V17.8 C11.7 18.5 11 18.8 10.5 18.4 L6.1 14.6 H2.7 C2 14.6 1.5 14.1 1.5 13.4 V10.6 C1.5 9.9 2 9.4 2.7 9.4 Z";
var WAVE1 = "M14.6 9.4 C15.8 10.6 15.8 13.4 14.6 14.6";
var WAVE2 = "M17.3 6.9 C19.8 9.6 19.8 14.4 17.3 17.1";
var WAVE3 = "M20 4.5 C23.5 8 23.5 16 20 19.5";

var SUN_CORE = "M12 7.6 A4.4 4.4 0 1 0 12 16.4 A4.4 4.4 0 1 0 12 7.6 Z";
var SUN_CORE_OUTLINE = "M12 7.6 A4.4 4.4 0 1 0 12 16.4 A4.4 4.4 0 1 0 12 7.6 Z";
var SUN_RAYS = [
    "M12 2.5 V5.1", "M12 18.9 V21.5",
    "M2.5 12 H5.1", "M18.9 12 H21.5",
    "M5.25 5.25 L7.1 7.1", "M18.75 5.25 L16.9 7.1",
    "M5.25 18.75 L7.1 16.9", "M18.75 18.75 L16.9 16.9"
];
var SUN_RAYS_SMALL = [
    "M12 3.3 V5.4", "M12 18.6 V20.7",
    "M3.3 12 H5.4", "M18.6 12 H20.7"
];

var BT = "M6.5 6.5 L17.5 17.5 L12 23 V1 L17.5 6.5 L6.5 17.5";

var WIFI_ARC1 = "M9.62 15.1 A3.2 3.2 0 0 1 14.38 15.1";
var WIFI_ARC2 = "M7.1 12.8 A6.6 6.6 0 0 1 16.9 12.8";
var WIFI_ARC3 = "M4.57 10.5 A10 10 0 0 1 19.43 10.5";
var WIFI_DOT = "M10.55 17.2 A1.45 1.45 0 1 0 13.45 17.2 A1.45 1.45 0 1 0 10.55 17.2 Z";

var ETHERNET = "M4.2 5.6 H19.8 A1.7 1.7 0 0 1 21.5 7.3 V13.2 A1.7 1.7 0 0 1 19.8 14.9 H16.6 L15.2 18.3 H8.8 L7.4 14.9 H4.2 A1.7 1.7 0 0 1 2.5 13.2 V7.3 A1.7 1.7 0 0 1 4.2 5.6 Z";
var ETHERNET_PINS = ["M8 8.6 V11.6", "M12 8.6 V11.6", "M16 8.6 V11.6"];

var POWER_ARC = "M18.36 6.64 A9 9 0 1 1 5.64 6.64";
var POWER_LINE = "M12 2.6 V12.4";

var RESTART_ARC = "M20.49 15a9 9 0 1 1-2.12-9.36L23 10";
var RESTART_HEAD = "M23 4v6h-6";

var LOGOUT_1 = "M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4";
var LOGOUT_2 = "M16 17l5-5-5-5";
var LOGOUT_3 = "M21 12H9";

var KEYBOARD_BODY = "M4 6.5 H20 A2 2 0 0 1 22 8.5 V15.5 A2 2 0 0 1 20 17.5 H4 A2 2 0 0 1 2 15.5 V8.5 A2 2 0 0 1 4 6.5 Z";
var KEYBOARD_KEYS = [
    "M6 9.9 H6.01", "M9 9.9 H9.01", "M12 9.9 H12.01", "M15 9.9 H15.01", "M18 9.9 H18.01",
    "M6 13.6 H6.01", "M18 13.6 H18.01", "M8.5 13.6 H15.5"
];

// System monitor icon set.
var TRAY = "M3.5 4.5 H20.5 M4.8 5 V18 A2 2 0 0 0 6.8 20 H17.2 A2 2 0 0 0 19.2 18 V5 M3.8 13 H8.2 L9.6 15.4 H14.4 L15.8 13 H20.2";
var CLIPBOARD_BODY = "M8.8 4.8 H6.8 A1.8 1.8 0 0 0 5 6.6 V18.2 A1.8 1.8 0 0 0 6.8 20 H17.2 A1.8 1.8 0 0 0 19 18.2 V6.6 A1.8 1.8 0 0 0 17.2 4.8 H15.2";
var CLIPBOARD_CLIP = "M9 4.2 H15 A1 1 0 0 1 16 5.2 V6.8 A1 1 0 0 1 15 7.8 H9 A1 1 0 0 1 8 6.8 V5.2 A1 1 0 0 1 9 4.2 Z";
var CLIPBOARD_LINES = ["M8.5 11.4 H15.5", "M8.5 15.2 H13.5"];
var ACTIVITY = "M2.6 12 H6.2 L8.9 6.4 L12.7 17.6 L15.4 12 H21.4";
var CHIP_BODY = "M6.8 6.8 H17.2 A1.6 1.6 0 0 1 18.8 8.4 V15.6 A1.6 1.6 0 0 1 17.2 17.2 H6.8 A1.6 1.6 0 0 1 5.2 15.6 V8.4 A1.6 1.6 0 0 1 6.8 6.8 Z";
var CHIP_CORE = "M9.4 9.4 H14.6 V14.6 H9.4 Z";
var CHIP_PINS = [
    "M9.2 3.4 V5.2", "M14.8 3.4 V5.2",
    "M9.2 18.8 V20.6", "M14.8 18.8 V20.6",
    "M3.4 9.2 H5.2", "M3.4 14.8 H5.2",
    "M18.8 9.2 H20.6", "M18.8 14.8 H20.6"
];
var RAM_BODY = "M4.2 7.6 H19.8 A1.8 1.8 0 0 1 21.6 9.4 V13.6 A1.8 1.8 0 0 1 19.8 15.4 H4.2 A1.8 1.8 0 0 1 2.4 13.6 V9.4 A1.8 1.8 0 0 1 4.2 7.6 Z";
var RAM_CHIPS = ["M6.6 10.2 V12.8", "M10.2 10.2 V12.8", "M13.8 10.2 V12.8", "M17.4 10.2 V12.8"];
var GPU_BODY = "M3.2 7.2 H19 A1.9 1.9 0 0 1 20.9 9.1 V14.4 A1.9 1.9 0 0 1 19 16.3 H12.8 L11 18.8 H8.2 L9.2 16.3 H3.2 A1.7 1.7 0 0 1 1.5 14.6 V8.9 A1.7 1.7 0 0 1 3.2 7.2 Z";
var GPU_FAN = "M13.4 9.2 A2.6 2.6 0 1 0 13.4 14.4 A2.6 2.6 0 1 0 13.4 9.2 Z";
var GPU_DOT = "M12.5 11.1 A0.9 0.9 0 1 0 12.5 12.9 A0.9 0.9 0 1 0 12.5 11.1 Z";
var DISK_BODY = "M3 6.5 H21 A1.6 1.6 0 0 1 22.6 8.1 V15.9 A1.6 1.6 0 0 1 21 17.5 H3 A1.6 1.6 0 0 1 1.4 15.9 V8.1 A1.6 1.6 0 0 1 3 6.5 Z";
var DISK_LINE = "M5.2 12 H15";
var DISK_DOT = "M17.6 10.7 A1.3 1.3 0 1 0 17.6 13.3 A1.3 1.3 0 1 0 17.6 10.7 Z";

function stroke(d, w, o) {
    return { d: d, width: w === undefined ? 1.9 : w, opacity: o === undefined ? 1 : o };
}

function fill(d, o) {
    return { d: d, fill: true, opacity: o === undefined ? 1 : o };
}

function spec(name) {
    switch (name) {
    case "volume-low":
        return [fill(SPEAKER), stroke(WAVE1)];
    case "volume-medium":
        return [fill(SPEAKER), stroke(WAVE1), stroke(WAVE2)];
    case "volume-high":
        return [fill(SPEAKER), stroke(WAVE1), stroke(WAVE2), stroke(WAVE3)];
    case "volume-mute":
        return [fill(SPEAKER, 0.6), stroke(WAVE1, 1.9, 0.3), stroke(SLASH, 2.0)];
    case "speaker":
        return [fill(SPEAKER), stroke(WAVE1), stroke(WAVE2)];
    case "brightness":
        return [fill(SUN_CORE)].concat(SUN_RAYS.map(function (d) { return stroke(d, 2.0); }));
    case "brightness-low":
        return [fill(SUN_CORE, 0.85)].concat(SUN_RAYS.map(function (d) { return stroke(d, 1.9, 0.78); }));
    case "brightness-off":
        return [stroke(SUN_CORE_OUTLINE, 2.0, 0.75)]
            .concat(SUN_RAYS.map(function (d) { return stroke(d, 2.0, 0.4); }))
            .concat([stroke(SLASH, 2.1, 0.9)]);
    case "bluetooth":
        return [stroke(BT, 1.9)];
    case "bluetooth-off":
        return [stroke(BT, 1.9, 0.5), stroke(SLASH, 2.0, 0.9)];
    case "wifi":
        return [stroke(WIFI_ARC1), stroke(WIFI_ARC2), stroke(WIFI_ARC3), fill(WIFI_DOT)];
    case "wifi-connecting":
        return [stroke(WIFI_ARC1), fill(WIFI_DOT),
            stroke("M4.6 10.5 A10 10 0 0 1 8.8 6.0", 1.9, 0.85),
            stroke("M15.2 6.0 A10 10 0 0 1 19.4 10.5", 1.9, 0.85)];
    case "wifi-disconnected":
        return [stroke(WIFI_ARC1, 1.9, 0.55), stroke(WIFI_ARC2, 1.9, 0.55), fill(WIFI_DOT, 0.65), stroke(SLASH, 2.0, 0.9)];
    case "wifi-disabled":
        return [stroke(WIFI_ARC2, 1.9, 0.3), stroke(WIFI_ARC3, 1.9, 0.3), stroke(WIFI_ARC1, 1.9, 0.35), stroke(SLASH, 2.0, 0.85)];
    case "ethernet":
        return [stroke(ETHERNET)].concat(ETHERNET_PINS.map(function (d) { return stroke(d, 1.8); }));
    case "power":
        return [stroke(POWER_ARC, 2.0), stroke(POWER_LINE, 2.0)];
    case "shutdown":
        return [stroke(POWER_ARC, 2.0), stroke(POWER_LINE, 2.0)];
    case "restart":
        return [stroke(RESTART_ARC, 1.9), stroke(RESTART_HEAD, 1.9)];
    case "logout":
        return [stroke(LOGOUT_1, 1.9), stroke(LOGOUT_2, 1.9), stroke(LOGOUT_3, 1.9)];
    case "keyboard":
        return [stroke(KEYBOARD_BODY, 1.8)].concat(KEYBOARD_KEYS.map(function (d) { return stroke(d, 2.0); }));
    case "system":
        return [stroke(ACTIVITY, 2.0)];
    case "tray":
        return [stroke(TRAY, 1.8)];
    case "clipboard":
        return [stroke(CLIPBOARD_BODY, 1.8), stroke(CLIPBOARD_CLIP, 1.8)]
            .concat(CLIPBOARD_LINES.map(function (d) { return stroke(d, 1.8); }));
    case "cpu":
        return [stroke(CHIP_BODY, 1.8), stroke(CHIP_CORE, 1.8)]
            .concat(CHIP_PINS.map(function (d) { return stroke(d, 1.8); }));
    case "memory":
        return [stroke(RAM_BODY, 1.8)].concat(RAM_CHIPS.map(function (d) { return stroke(d, 1.8); }));
    case "gpu":
        return [stroke(GPU_BODY, 1.8), stroke(GPU_FAN, 1.7), fill(GPU_DOT)];
    case "disk":
        return [stroke(DISK_BODY, 1.8), stroke(DISK_LINE, 1.8), fill(DISK_DOT)];
    default:
        return [stroke(POWER_ARC, 2.0), stroke(POWER_LINE, 2.0)];
    }
}
