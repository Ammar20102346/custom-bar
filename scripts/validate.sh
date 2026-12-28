#!/usr/bin/env bash
# Syntax and sanity checks for custom-bar. Uses temporary state/cache dirs so
# the running shell's runtime.json is never touched.
set -euo pipefail
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)"
cd "$ROOT"

echo "== Lua syntax =="
for f in config.lua controller/*.lua; do
    luac -p "$f"
    echo "  ok  $f"
done

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
export XDG_STATE_HOME="$TMP/state"
export XDG_CACHE_HOME="$TMP/cache"
mkdir -p "$XDG_CACHE_HOME/wal" "$TMP/home"

echo "== shellctl check =="
./shellctl check >/dev/null
echo "  ok"

echo "== shellctl build (sandbox state) =="
./shellctl build --json > "$TMP/build.json"
jq -e '.ok == true and (.runtime.bar.position == "left")' "$TMP/build.json" >/dev/null
jq -e '.runtime.bar.position | IN("left","right","top","bottom")' "$TMP/build.json" >/dev/null
test -s "$XDG_STATE_HOME/custom-bar/runtime.json"
echo "  ok"

echo "== JSON round-trip =="
lua - "$ROOT/controller" <<'LUA'
local dir = arg[1]
package.path = dir .. "/?.lua;" .. package.path
local json = require("json")
local sample = {
  a = 1, b = -2.5, c = true, d = "line\nquote\"tab\t",
  e = json.array({1, 2, 3}), f = { x = "arabic: مرحبا", nested = { y = false } },
  empty = json.array({}),
}
local enc = json.encode(sample, true)
local dec, err = json.decode(enc)
assert(dec, err)
assert(dec.a == 1 and dec.b == -2.5 and dec.c == true)
assert(dec.d == sample.d and dec.e[3] == 3 and dec.f.x == sample.f.x)
assert(#dec.empty == 0)
assert(select(2, json.decode("{bad")) ~= nil)
print("  ok")
LUA

echo "== shortcut parser =="
lua - "$ROOT/controller" <<'LUA'
local dir = arg[1]
package.path = dir .. "/?.lua;" .. package.path
local hypr = require("hypr")
local cases = {
  { "super+alt+w", true, "SUPER + ALT + W" },
  { "SUPER + SHIFT + left", true, "SUPER + SHIFT + left" },
  { "SUPER + F12", true, "SUPER + F12" },
  { "Ctrl + Alt + 7", true, "CTRL + ALT + 7" },
  { "W", false },
  { "SUPER + ALT", false },
  { "SUPER + W + Q", false },
  { "HYPER + W", false },
  { "SHIFT + W", false },
  { "", false },
}
for _, c in ipairs(cases) do
  local r = hypr.parse_shortcut(c[1])
  if r.valid ~= c[2] then error("unexpected validity for " .. c[1]) end
  if c[3] and r.normalized ~= c[3] then error("normalization mismatch for " .. c[1] .. ": " .. tostring(r.normalized)) end
end
print("  ok")
LUA

echo "== Hyprland autostart helper =="
lua - "$ROOT/controller" <<'LUA'
local dir = arg[1]
package.path = dir .. "/?.lua;" .. package.path
local hypr = require("hypr")
local tmp = os.tmpname()
local function write(s)
  local f = assert(io.open(tmp, "w")); f:write(s); f:close()
end
local function read()
  local f = assert(io.open(tmp, "r")); local s = f:read("*a"); f:close(); return s
end
write('hl.exec_cmd("qs -c caelestia -n -d")\n')
local r = hypr.ensure_autostart(tmp, {})
assert(r.ok and r.changed and r.disabled_caelestia == 1, tostring(r.error))
local body = read()
assert(body:find("disabled Caelestia autostart", 1, true), "caelestia line should be disabled")
assert(body:find("qs -c custom-bar -n -d", 1, true), "custom-bar autostart missing")
local r2 = hypr.ensure_autostart(tmp, {})
assert(r2.ok and not r2.changed, "autostart is not idempotent")
write('hl.exec_cmd("qs -c custom-bar -n -d")\n')
local r3 = hypr.ensure_autostart(tmp, {})
assert(r3.ok and not r3.changed and r3.already, "existing custom-bar autostart should be preserved")
os.remove(tmp)
print("  ok")
LUA

echo "== Hijri table (Umm al-Qura) =="
if command -v node >/dev/null 2>&1; then
    node - "$ROOT/components/Hijri.js" <<'JS'
const fs = require("fs");
const src = fs.readFileSync(process.argv[2], "utf8").replace(".pragma library", "").replace(/^import .*$/gm, "");
const H = new Function(src + "\nreturn {fromDate,fromJdn,monthInfo,format,START_YEAR,END_YEAR};")();
const d = new Date(2026, 11, 28);
const h = H.fromDate(d, 0);
if (!h || h.year !== 1448 || h.month !== 7 || h.day !== 19) throw new Error("2026-12-28 mismatch: " + JSON.stringify(h));
const r = H.fromDate(new Date(2024, 2, 11), 0);
if (!r || r.year !== 1445 || r.month !== 9 || r.day !== 1) throw new Error("2024-03-11 mismatch");
let bad = 0;
for (let y = H.START_YEAR; y <= H.END_YEAR; y++) for (let m = 1; m <= 12; m++) {
  const info = H.monthInfo(y, m);
  if (!info || info.length < 29 || info.length > 30) bad++;
  const back = H.fromJdn(info.startJdn);
  if (!back || back.year !== y || back.month !== m || back.day !== 1) bad++;
}
if (bad !== 0) throw new Error("bad Hijri months: " + bad);
console.log("  ok");
JS
else
    echo "  skipped (node not installed)"
fi

echo "== system monitor snapshot =="
bash -n services/sysinfo.sh
SNAP="$(bash services/sysinfo.sh)"
for key in cpu_model cpu_stat mem_total_kb mem_avail_kb; do
    printf '%s\n' "$SNAP" | grep -q "^$key=" || { echo "  missing $key in sysinfo.sh output" >&2; exit 1; }
done
printf '%s\n' "$SNAP" | grep -q '^cpu_stat=[0-9]' || { echo "  bad cpu_stat" >&2; exit 1; }
echo "  ok"

echo "== palette / config sanity (if available) =="
if [ -f "$HOME/.cache/wal/colors.json" ] && command -v jq >/dev/null 2>&1; then
    jq -e '.special.background and .special.foreground and .colors.color0' "$HOME/.cache/wal/colors.json" >/dev/null
    echo "  ok  ~/.cache/wal/colors.json"
fi

echo "All checks passed."
