// Verified Nerd Font (Material Design / Font Awesome) glyph codepoints.
// All glyphs below were checked against the installed JetBrainsMono Nerd Font.
.pragma library

function cp(n) {
    if (n <= 0xFFFF) return String.fromCharCode(n);
    var v = n - 0x10000;
    return String.fromCharCode(0xD800 + (v >> 10), 0xDC00 + (v & 0x3FF));
}

var volumeHigh = cp(0xF057E);
var volumeMedium = cp(0xF0580);
var volumeLow = cp(0xF057F);
var volumeOff = cp(0xF0581);
var volumeMute = cp(0xF075F);

var brightnessHigh = cp(0xF00E0);
var brightnessMedium = cp(0xF00DE);
var brightnessLow = cp(0xF00DE);
var brightnessMin = cp(0xF00DA);

var bluetooth = cp(0xF00AF);
var bluetoothOff = cp(0xF00B2);
var bluetoothConnect = cp(0xF00B1);

var wifi1 = cp(0xF091F);
var wifi2 = cp(0xF0922);
var wifi3 = cp(0xF0925);
var wifi4 = cp(0xF0928);
var wifiOutline = cp(0xF092F);
var wifiOff = cp(0xF05AA);
var wifiStrengthOff = cp(0xF092D);
var wifiStrengthOffOutline = cp(0xF092E);
var wifiCog = cp(0xF16BE);
var wifi = cp(0xF05A9);
var ethernet = cp(0xF0200);

var power = cp(0xF0425);
var restart = cp(0xF0709);
var logout = cp(0xF0343);
var shutdown = cp(0xF0906);

var keyboard = cp(0xF030C);
var keyboardOutline = cp(0xF097B);
var lock = cp(0xF033E);
var lockOpen = cp(0xF033F);

var folder = cp(0xF024B);
var folderOpen = cp(0xF0770);
var folderOutline = cp(0xF0256);
var image = cp(0xF02E9);
var imageOutline = cp(0xF0976);
var imageBroken = cp(0xF02ED);

var chevronLeft = cp(0xF0141);
var chevronRight = cp(0xF0142);
var chevronUp = cp(0xF0143);
var chevronDown = cp(0xF0140);
var search = cp(0xF0349);
var close = cp(0xF0156);
var check = cp(0xF012C);
var checkCircle = cp(0xF05E0);
var checkCircleOutline = cp(0xF05E1);
var alert = cp(0xF0026);
var alertCircleOutline = cp(0xF05D6);
var info = cp(0xF02FC);
var infoOutline = cp(0xF02FD);
var pin = cp(0xF0403);
var refresh = cp(0xF0450);
var tune = cp(0xF062E);
var radar = cp(0xF0437);
var home = cp(0xF02DC);
var wallpaper = cp(0xF0E09);
var palette = cp(0xF03D8);

var eye = cp(0xF0208);
var eyeOff = cp(0xF0209);

var headphones = cp(0xF02CB);
var speaker = cp(0xF04C3);
var speakerBluetooth = cp(0xF09A2);
var devices = cp(0xF0FB0);
var cellphone = cp(0xF011C);
var mouse = cp(0xF037D);
var gamepad = cp(0xF0296);
var laptop = cp(0xF0322);

var circleSmall = cp(0xF09DF);
var recordCircle = cp(0xF0EC2);
var arrowLeft = cp(0xF004D);
var arrowRight = cp(0xF0054);

function forNetwork(kind, signal) {
    if (kind === "ethernet") return ethernet;
    if (kind === "off" || kind === "disabled") return wifiOff;
    if (kind === "disconnected") return wifiOutline;
    if (kind === "connecting") return wifiCog;
    return wifi;
}

function signalIcon(signal) {
    if (signal >= 75) return wifi4;
    if (signal >= 50) return wifi3;
    if (signal >= 25) return wifi2;
    if (signal > 0) return wifi1;
    return wifiOutline;
}

function forBluetoothIcon(icon) {
    const s = (icon || "").toLowerCase();
    if (s.indexOf("headset") >= 0 || s.indexOf("headphone") >= 0) return headphones;
    if (s.indexOf("mouse") >= 0) return mouse;
    if (s.indexOf("keyboard") >= 0) return keyboard;
    if (s.indexOf("phone") >= 0) return cellphone;
    if (s.indexOf("computer") >= 0 || s.indexOf("laptop") >= 0) return laptop;
    if (s.indexOf("gaming") >= 0 || s.indexOf("joystick") >= 0) return gamepad;
    if (s.indexOf("audio") >= 0 || s.indexOf("speaker") >= 0) return speaker;
    return devices;
}
