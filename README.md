# custom-bar

A custom, minimal, animated floating bar for **Hyprland + Quickshell**, with an
external **Lua configuration/controller layer**.

It is a completely independent Quickshell configuration:

- It does **not** depend on Caelestia CLI, IPC, services, themes or shell files.
- It is **not** a Waybar project and does not read Waybar, Caelestia or Matugen
  colours.
- Its palette comes only from Pywal (`~/.cache/wal/colors.json`).
- It can run alongside an existing Caelestia/Waybar setup for testing, and has
  an opt-in migration path (nothing existing is stopped or removed).

Location: `~/.config/quickshell/custom-bar/`
Repository: <https://github.com/Ammar20102346/custom-bar>

---

## Quick start: download, install, autostart

> Target setup: **Arch Linux + Hyprland 0.57+ (Lua config `~/.config/hypr/hyprland.lua`)**
> with Quickshell (`qs`).

### 1. Install dependencies

```sh
sudo pacman -S --needed lua awww python-pywal16 imagemagick hyprlock \
    ttf-jetbrains-mono-nerd noto-fonts noto-fonts-emoji \
    brightnessctl ddcutil bluez bluez-utils networkmanager pipewire wireplumber

# Quickshell is in the AUR (use any AUR helper):
yay -S quickshell-git
```

Optional: `matugen` is not needed; colours come only from Pywal
(`~/.cache/wal/colors.json`). Bluetooth and NetworkManager need their services
running (`systemctl enable --now bluetooth NetworkManager`).

### 2. Download and install

```sh
git clone https://github.com/Ammar20102346/custom-bar.git
cd custom-bar
./install.sh
```

`install.sh`:

1. Copies the project to `~/.config/quickshell/custom-bar/` (an existing
   `config.lua` is preserved, so re-running/updating never erases your setup).
2. Checks required commands, validates `config.lua` with `shellctl check`, and
   generates `~/.local/state/custom-bar/runtime.json`.
3. Configures Hyprland autostart (`shellctl autostart`):
   - in `~/.config/hypr/hyprland.lua`, it detects an existing custom-bar
     autostart or adds a guarded managed block calling
     `hl.exec_cmd("qs -c custom-bar -n -d")` on `hyprland.start`;
   - an active Caelestia autostart line is commented out automatically;
   - classic `hyprland.conf` gets `exec-once = qs -c custom-bar -n -d` instead
     (with a timestamped backup of the config before editing).
4. Prints the next steps. Use `./install.sh --no-autostart` if you only want to
   copy the files.

Then start the bar and run the first-run setup wizard (choose your wallpaper
folder, record a shortcut such as `SUPER + W` — it checks for conflicts and
writes the managed Hyprland binding + blur layer rule):

```sh
~/.config/quickshell/custom-bar/shellctl start
~/.config/quickshell/custom-bar/shellctl setup
```

On the next Hyprland login the bar starts automatically instead of Caelestia.
To stop a still-running Caelestia shell now:

```sh
qs kill -c caelestia
```

No Caelestia packages/configuration are removed; you can switch back at any
time (see section 6). Re-running `shellctl setup` later lets you change the
wallpaper folder or shortcut.

### 3. Useful commands

```sh
cd ~/.config/quickshell/custom-bar
./shellctl check      # validate config and see setup status
./shellctl status     # shell process, config, wallpaper, managed binding
./shellctl reload     # apply edited config.lua live
./shellctl autostart  # (re)apply login autostart in hyprland.lua
./shellctl setup      # reopen the setup wizard
```

If the bar does not appear after logging in, check `qs -c custom-bar ipc call
shell ping` (should print `pong`) and run `qs -c custom-bar --no-color` in a
terminal to see QML logs. Configuration is in
`~/.config/quickshell/custom-bar/config.lua`.

---

## 1. Architecture

Quickshell cannot read Lua directly, so a small dependency-free Lua controller
(`shellctl`) sits between `config.lua` and Quickshell.

```
config.lua ──(shellctl check/build)──► ~/.local/state/custom-bar/runtime.json
                                              │  (FileView watch + IPC)
                                              ▼
                                         shell.qml / QML services
~/.cache/wal/colors.json ──(FileView watch)──► semantic colours (animated)
```

- `config.lua` is the **single source of truth** for user options.
- `shellctl` validates `config.lua`, reports clear errors, and atomically writes
  `runtime.json` (temporary file + rename). Invalid configuration never touches
  the running shell.
- Quickshell watches both `runtime.json` and `config.lua`:
  - saving `config.lua` triggers a debounced `shellctl build`; the updated
    `runtime.json` is applied **live** (bar position, thickness, colours, clock
    options, etc.) without restarting the shell.
  - `shellctl reload` rebuilds and notifies the running shell over Quickshell IPC.
- Every bar position (`left`, `right`, `top`, `bottom`) is a live layout state —
  no reload is needed to move the bar. `shellctl reload --hard` asks Quickshell
  to reload its QML in place (single process, no duplicate instances).
- Regular popouts are separate layer-shell overlay windows anchored to the
  originating icon. A transparent click-catcher layer (with the bar strip
  carved out) closes popouts on outside click while keeping the bar clickable.

### Directory layout

```
~/.config/quickshell/custom-bar/
├── shell.qml                  Quickshell entry point (windows, IPC, startup)
├── config.lua                 documented user configuration
├── install.sh                 installer + Hyprland autostart setup
├── shellctl                   executable Lua CLI wrapper
├── controller/
│   ├── shellctl.lua           CLI commands
│   ├── schema.lua             validation + runtime.json builder
│   ├── json.lua               minimal JSON encoder/decoder
│   ├── util.lua               quoting, atomic writes, paths, hashing
│   ├── hypr.lua               shortcut parsing, conflict detection, managed include
│   ├── wallpaper.lua          image listing, thumbnails, awww + Pywal pipeline
│   └── setup.lua              safe config.lua edits + Hyprland integration
├── services/
│   ├── Config.qml             runtime.json loader + config.lua watcher
│   ├── Colors.qml             Pywal palette → semantic animated colours
│   ├── Ui.qml                 popout/drawer/selector/wizard state
│   ├── Hypr.qml               Hyprland IPC wrapper (Lua + legacy dispatchers)
│   ├── Audio.qml              PipeWire output volume via Quickshell
│   ├── Brightness.qml         brightnessctl → ddcutil → unavailable
│   ├── Bluetooth.qml          BlueZ via Quickshell (states + timeouts)
│   ├── Net.qml                NetworkManager via Quickshell (+ IP lookup)
│   ├── Keyboard.qml           Hyprland keyboard layouts/labels
│   ├── Tray.qml               SystemTray/SNI items + tray icon URL resolver
│   ├── SystemStats.qml        live CPU/RAM/GPU/disk/temperature polling
│   ├── Clipvault.qml          clipboard history backend (clipvault CLI)
│   ├── Wallpapers.qml         selector backend
│   └── Session.qml            restart/shutdown/logout commands
├── components/                shared QML primitives, custom vector icons (AppIcon/Vectors.js),
│                              DirectionalShadow, Hijri.js
├── modules/
│   ├── bar/                   BarHost, BarContent, Workspaces, ClockButton, TrayButton
│   ├── popouts/               PopoutWindow + Volume/Brightness/Bluetooth/Network/Language/Clock/System/TrayMenu,
│   │                          TrayTooltipWindow, ClipboardWindow
│   ├── session/               compact SessionDrawer (side handle + interactive pull)
│   ├── wallpaper/             WallpaperSelector + tiles
│   └── setup/                 SetupWizard (folder chooser + shortcut recorder)
├── scripts/validate.sh        syntax/round-trip validation helper
└── README.md
```

Runtime files (not in the config directory):

| Path | Purpose |
| --- | --- |
| `~/.local/state/custom-bar/runtime.json` | generated configuration consumed by QML |
| `~/.local/state/custom-bar/wallpaper.json` | last wallpaper selected through the selector |
| `~/.local/state/custom-bar/last-error.txt` | last configuration error (debugging) |
| `~/.local/state/custom-bar/backups/` | backups of managed Hyprland binding files |
| `~/.cache/custom-bar/thumbs/` | cached wallpaper thumbnails |
| `~/.cache/wal/colors.json` | Pywal palette (single source of truth for colours) |

---

## 2. Dependencies

Everything below was already installed on the inspected system; **no packages
were installed and no services were changed**. `custom-bar` degrades gracefully
when an optional tool is missing.

| Area | Needed | Notes |
| --- | --- | --- |
| Shell runtime | `quickshell` / `qs` (tested 0.3.2), `lua` 5.4+ (5.5 used, dependency-free controller) | |
| Compositor | Hyprland (tested 0.57.2 with Lua config `hyprland.lua`) | legacy dispatcher fallback included |
| Wallpaper | `awww`, `awww-daemon` (0.12.1) | |
| Palette | `wal` from `python-pywal16` (supports `-n`) | |
| Thumbnails | ImageMagick `magick` or `convert` | optional; falls back to original images |
| Audio | PipeWire + WirePlumber | native Quickshell PipeWire service |
| Brightness | `brightnessctl` and/or `ddcutil` | auto-detected; unavailable state otherwise |
| Bluetooth | `bluez`, `bluez-utils`, running `bluetooth.service` | native Quickshell Bluetooth (BlueZ D-Bus) |
| Network | running `NetworkManager.service`; `nmcli` for IP display | native Quickshell Networking (NetworkManager D-Bus) |
| Fonts | a Nerd Font (tested `JetBrainsMono Nerd Font`), `Noto Sans`, `Noto Sans Arabic` + other Noto fonts (CJK, emoji, …) | fallback handled by fontconfig/Qt |
| Misc | `hyprctl`, `bash`/`sh`, `find`, `readlink`, `stat` (coreutils/findutils) | |
| Clipboard (optional) | `clipvault` CLI + daemon (`clipvault list/copy`) | powers the SUPER+X clipboard-history popup; shows a clear error if missing |

Hijri conversion needs **no extra package** (see section 11).

---

## 3. First run (setup wizard)

Start the shell (see section 7), or run:

```sh
~/.config/quickshell/custom-bar/shellctl setup
```

On first launch `config.lua` has an empty wallpaper directory/shortcut, so the
setup wizard opens automatically over a dimmed backdrop before normal use.

1. **Step 1 — wallpaper folder**
   - Embedded graphical folder browser (Home / Pictures / Downloads shortcuts,
     “Up”, subfolder list, current path).
   - The folder is validated live with `shellctl check-dir`:
     exists, readable, and contains at least one supported image
     (JPG/JPEG/PNG/WebP; recursively when `wallpaper.recursive = true`).
   - “Use this folder” is enabled only when validation passes.
2. **Step 2 — shortcut recorder**
   - Click the recorder box, then press a key combination (for example
     `SUPER + ALT + W`). At least one of SUPER/CTRL/ALT is required.
   - The combination is checked against **active Hyprland bindings**
     (`hyprctl binds -j`). A conflict shows the conflicting binding and
     clickable **suggested alternatives**; it is never saved silently.
   - When `SUPER + W` is occupied by another binding, the wizard proactively
     shows safe alternatives before you record anything. (A shortcut already
     owned by custom-bar's own managed file counts as available, so re-running
     the wizard with the same shortcut is fine.)
3. **Save and finish** (`shellctl setup-save`)
   - Updates only the `directory` and `shortcut` values inside the
     `wallpaper = { ... }` block of `config.lua` (indentation/comments kept,
     backup `config.lua.bak-<timestamp>` created, verified by re-parsing, rolled
     back on any failure).
   - Writes the managed binding file
     `~/.config/hypr/custom-bar/bindings.lua` (previous version backed up in
     `~/.local/state/custom-bar/backups/`).
   - Idempotently adds a guarded include block to `~/.config/hypr/hyprland.lua`
     (backup `hyprland.lua.bak-custom-bar-<timestamp>` first). The modified
     config is verified with `Hyprland --verify-config --config <temp>` before
     being written.
   - Runs `hyprctl reload` and tells the running shell to reload live.

**Cancel** closes the wizard without changing anything. If setup is still
incomplete, the next launch shows the wizard again (configuration is missing).
Once saved, later launches do **not** show the wizard unless the configuration
becomes invalid (e.g. the folder is deleted) or `shellctl setup` is run.

Rerun at any time: `shellctl setup` (opens the wizard in the running shell, or
starts the shell with `CUSTOM_BAR_FORCE_SETUP=1`).

---

## 4. `shellctl` reference

```sh
cd ~/.config/quickshell/custom-bar
./shellctl help
```

| Command | Description |
| --- | --- |
| `check [--json]` | Validate `config.lua`; prints errors/warnings, setup status, shortcut conflicts. Exit 1 on errors. |
| `build [--quiet] [--json]` | Validate and atomically write `runtime.json`. On error the old runtime is untouched. |
| `reload [--hard] [--json]` | Rebuild runtime and apply it live via IPC (`--hard` calls `Quickshell.reload(true)` in the same process). If config is invalid, the running shell is not touched. |
| `start` / `stop` | Start (`qs -c custom-bar -n -d`, single instance) / stop **only** the `custom-bar` instance (`qs kill -c custom-bar`). |
| `status [--json]` | Config validity, shell instance, setup needs, last wallpaper, palette, managed binding. |
| `setup` | Open the setup wizard (starts the shell if needed). |
| `autostart [--no-reload] [--json]` | Idempotently configure login autostart in `~/.config/hypr/hyprland.lua` (`qs -c custom-bar -n -d`), disabling an active Caelestia autostart line; backups + Hyprland config verification before writing. |
| `setup-save --dir PATH --shortcut "SUPER + ALT + W" [--recursive true\|false] [--no-reload] [--no-ipc] [--json]` | Validate + persist wizard choices and managed Hyprland binding. |
| `shortcut-check "SUPER + W" [--json]` | Validate a shortcut and check Hyprland conflicts; prints suggestions. |
| `check-dir PATH [--recursive true\|false] [--json]` | Validate a wallpaper folder and count supported images. |
| `dirs [PATH] [--json]` | JSON list of subfolders (used by the folder chooser). |
| `images [PATH] [--recursive true\|false] [--json]` | JSON list of supported images with metadata. |
| `thumb PATH [--force] [--json]` | Return (and cache) a 480×300 thumbnail path. |
| `wallpaper PATH [--json]` | Apply wallpaper: awww → `wal -n` → verify palette → save state → refresh shell live. |
| `wallpaper-restore [--json]` | Restore the last selected wallpaper with awww (and regenerate palette only if missing). |
| `toggle-wallpaper` | Toggle the selector via Quickshell IPC (`qs -c custom-bar ipc call wallpaper toggle`); starts the shell if it is not running. |
| `toggle-clipboard` | Toggle the clipboard-history popup via Quickshell IPC (`qs -c custom-bar ipc call clipboard toggle`); starts the shell if it is not running. |
| `prune-thumbs` | Delete the thumbnail cache. |
| `version` | Print version. |

Examples:

```sh
./shellctl check
./shellctl reload
./shellctl wallpaper "~/Pictures/Wallpapers/rice1.jpg"
./shellctl shortcut-check "SUPER + ALT + W"
```

Quickshell IPC targets exposed by the shell:

- `shell`: `ping`, `reload`, `hardReload`, `refreshPalette`, `openSetup`,
  `closeSetup`, `openSession`, `closeSession`, `toggleSession`, `closeAll`
- `wallpaper`: `toggle`, `open`, `close`
- `clipboard`: `toggle`, `open`, `close`

`qs -c custom-bar ipc call wallpaper toggle` is what the Hyprland shortcut runs
(indirectly through `shellctl toggle-wallpaper`, which can start the shell if
needed).

---

## 5. Lua configuration reference (`config.lua`)

`config.lua` is plain Lua returning one table. Only edit values on the right of
`=`. Booleans are `true`/`false`; text is in `"double quotes"`. After saving,
the bar applies valid changes live. Run `shellctl check` to validate without
touching the running shell.

### `bar`

| Option | Type | Default | Allowed | Meaning |
| --- | --- | --- | --- | --- |
| `position` | string | `"left"` | `left`, `right`, `top`, `bottom` | Screen edge. Layout and popout directions adapt automatically. |
| `thickness` | number (px) | `52` | 36–96 | Bar width (left/right) or height (top/bottom). |
| `margin` | number (px) | `8` | 0–48 | Gap between bar card and screen edge. |
| `radius` | number (px) | `18` | 0–48 | Corner radius of the bar card. |
| `opacity` | number | `0.92` | 0.3–1.0 | Background opacity (Pywal background with alpha). |
| `auto_hide` | boolean | `false` | | Hide the bar; a 4 px edge strip reveals it on pointer touch. Stays visible while a popout is open. |
| `icon_size` | number (px) | `20` | 12–40 | Custom vector icon size. |

### `animations`

| Option | Type | Default | Allowed | Meaning |
| --- | --- | --- | --- | --- |
| `enabled` | boolean | `true` | | Master switch for transitions. |
| `duration` | number (ms) | `200` | 80–400 | Popout/drawer/indicator duration (160–240 recommended). |
| `reduced_motion` | boolean | `false` | | Instant changes; analog clock ticks per second; urgent pulses and slides disabled. |

### `clock`

| Option | Type | Default | Allowed | Meaning |
| --- | --- | --- | --- | --- |
| `hour_12` | boolean | `true` | | 12-hour digital time (AM/PM) instead of 24-hour. |
| `show_seconds` | boolean | `false` | | Show seconds in digital time. |
| `hijri_enabled` | boolean | `true` | | Show the Hijri tab (and Hijri date line). |
| `hijri_day_adjustment` | integer | `0` | -2…+2 | Moon-sighting adjustment in days applied after Umm al-Qura conversion. |

### `workspaces`

| Option | Type | Default | Allowed | Meaning |
| --- | --- | --- | --- | --- |
| `scroll` | boolean | `true` | | Mouse wheel over the workspace strip cycles existing workspaces. |
| `show_numbers` | boolean | `false` | | Show workspace numbers instead of dots. |

Empty workspaces 1..max(5, highest existing) are shown as hollow dots/numbers;
occupied ones are filled, active has an animated accent pill, urgent ones pulse
in the error colour (unless reduced motion).

### `wallpaper`

| Option | Type | Default | Meaning |
| --- | --- | --- | --- |
| `directory` | string | `""` | Folder containing JPG/JPEG/PNG/WebP images. Written by the wizard; can also be set manually. Empty/invalid opens the wizard. |
| `shortcut` | string | `""` | Hyprland shortcut (e.g. `"SUPER + ALT + W"`). Written by the wizard; can also be set manually. Must contain SUPER/CTRL/ALT. |
| `recursive` | boolean | `true` | Include images from subfolders. |

### `volume` (optional tuning)

| Option | Type | Default | Allowed | Meaning |
| --- | --- | --- | --- | --- |
| `max` | number (%) | `100` | 10–150 | Maximum output volume. Slider and wheel clamp to this; >100 uses PipeWire amplification. |
| `step` | number (%) | `5` | 1–25 | Mouse-wheel step on the bar icon. |

### `brightness` (optional tuning)

| Option | Type | Default | Allowed | Meaning |
| --- | --- | --- | --- | --- |
| `step` | number (%) | `5` | 1–25 | Mouse-wheel step on the bar icon. |

### `keyboard` (optional tuning)

| Option | Type | Default | Meaning |
| --- | --- | --- | --- |
| `click_to_cycle` | boolean | `false` | `false`: clicking the layout badge opens the selector. `true`: left-click cycles layouts, right-click opens the selector. |

### Validation behaviour

- Unknown keys/sections produce **warnings** (ignored, defaults kept).
- Wrong types, invalid enum values, out-of-range numbers and malformed
  shortcuts produce **errors** with the exact field path (e.g.
  `bar.position: expected one of: left, right, top, bottom (got "center")`).
- On errors `shellctl check`/`build`/`reload` exit non-zero, print every error,
  and leave `runtime.json` and the running shell untouched. The bar logs the
  validation error and shows a small red dot on the power button until the
  config is fixed.

---

## 6. Running, autostart and replacing Caelestia

### Run now

```sh
~/.config/quickshell/custom-bar/shellctl start   # qs -c custom-bar -n -d
# or foreground for logs:
qs -c custom-bar --no-color
```

Other Quickshell configs (e.g. `qs -c caelestia`) are separate processes; the
tooling only ever stops `custom-bar` (`shellctl stop` runs
`qs kill -c custom-bar`), and `-n` prevents duplicate `custom-bar` instances.

### Automatic start on Hyprland login

```sh
~/.config/quickshell/custom-bar/shellctl autostart
```

`shellctl autostart` edits `~/.config/hypr/hyprland.lua` idempotently:

- If an active line already starts custom-bar (`qs -c custom-bar ...`), it is
  left untouched.
- Otherwise it appends a guarded managed block:
  ```lua
  -- >>> custom-bar autostart (managed) >>>
  if hl and hl.on and hl.exec_cmd then
      hl.on("hyprland.start", function()
          hl.exec_cmd("qs -c custom-bar -n -d")
      end)
  end
  -- <<< custom-bar autostart <<<
  ```
- Any active Caelestia autostart line
  (`hl.exec_cmd("qs -c caelestia ...")`) is commented out and prefixed with
  `-- [custom-bar] disabled Caelestia autostart:`.
- The updated file is validated with `Hyprland --verify-config` before writing,
  a timestamped backup `hyprland.lua.bak-custom-bar-*` is created, and
  `hyprctl reload` is run.

To undo just the autostart, remove the managed block (or restore the backup),
comment the Caelestia line back in, and run `hyprctl reload`.

For a classic `~/.config/hypr/hyprland.conf` setup (not Lua), `install.sh`
adds a managed `exec-once = qs -c custom-bar -n -d` block instead.

The setup wizard / `shellctl setup-save` separately adds the managed include
for the wallpaper shortcut and blur layer rule (`SUPER + W` in this repo's
example; choose any free shortcut during setup).

### Useful checks

```sh
qs -c custom-bar ipc call shell ping
~/.config/quickshell/custom-bar/shellctl status
```

### Replacing Caelestia on an existing system

1. Install and configure custom-bar (quick start above); verify it works.
2. Run `shellctl autostart` (or `./install.sh`) so `hyprland.lua` launches
   `qs -c custom-bar -n -d`.
3. Stop the old shell: `qs kill -c caelestia`.
4. Optionally replace Caelestia-specific keybindings in `hyprland.lua`, e.g.
   - Lock: `hl.bind(mainMod .. " + L", hl.dsp.exec_cmd("hyprlock"))`
   - Power/session key: `hl.bind("XF86PowerOff", hl.dsp.exec_cmd("qs -c custom-bar ipc call shell toggleSession"))`
   - Remove any `wallpaper-watch`/Caelestia wallpaper autostart; custom-bar
     manages its own wallpaper and Pywal itself.

Caelestia packages and configuration (`~/.config/caelestia`,
`~/.config/quickshell/caelestia`) are left untouched.

### Reload / restart

| Task | Command |
| --- | --- |
| Apply edited `config.lua` | automatic, or `shellctl reload` |
| Reload QML in place | `shellctl reload --hard` (or edit QML files; Quickshell hot-reloads) |
| Restart fresh | `shellctl stop && shellctl start` |
| View logs | run `qs -c custom-bar --no-color` in a terminal, or `qs log` |

### Return to Caelestia / previous setup

1. Stop only this shell: `shellctl stop`.
2. Remove the custom-bar autostart block from `~/.config/hypr/hyprland.lua`
   (or restore `hyprland.lua.bak-custom-bar-*` / uncomment the disabled
   Caelestia line), and restore any keybindings you changed.
3. Optional cleanup of managed integration:
   - remove the block between
     `-- >>> custom-bar managed include (do not edit) >>>` and
     `-- <<< custom-bar managed include <<<` from `hyprland.lua`;
   - delete `~/.config/hypr/custom-bar/`;
   - optionally delete `~/.config/quickshell/custom-bar/`,
     `~/.local/state/custom-bar/`, `~/.cache/custom-bar/`.
4. Run `hyprctl reload`, then start Caelestia again (`qs -c caelestia -n -d` or
   re-login).
5. If you used the selector, your wallpaper/palette remain whatever was last
   applied; set your preferred wallpaper with your previous tool and Pywal.

Waybar and Caelestia packages/configs are never modified or removed by
custom-bar.

---

## 7. Visual design and bar behaviour

- Default: floating **vertical bar on the left** (thickness 52, margin 8,
  radius 18, opacity 0.92), translucent Pywal background with Hyprland layer
  blur behind the card, subtle accent border, and a **soft directional gradient
  shadow** (`DirectionalShadow`): the shadow only extends toward the screen
  interior (right for a left bar, left for a right bar, down/up for top/bottom
  bars), fading smoothly from the card edge instead of forming a halo on all
  four sides. The invisible padding around the bar is click-through
  (`PanelWindow.mask` limited to the card) and the Hyprland blur rule skips it
  (`ignore_alpha = 0.25`).
- **Reserves screen space without counting the shadow**: while
  `bar.auto_hide = false`, the bar window uses `ExclusionMode.Normal` with
  `exclusiveZone = thickness + margin` (60 px with defaults), so tiled/maximized
  windows start at the inner face of the bar card instead of sliding underneath
  it, while the gradient shadow simply overlays the desktop edge and never
  reserves layout space (Hyprland's monitor `reserved` area reflects this).
  With `bar.auto_hide = true` the bar floats without reserving space.
- Upper section: workspaces + compact clock. **Center:** a system-monitor
  button (pulse icon, `hue4`) that opens the large live hardware dashboard,
  with **system tray icons** (StatusNotifierItem apps, shown automatically when
  any exist) directly below it in vertical bars (to its right in horizontal
  bars). Lower section: volume, brightness, Bluetooth, network, keyboard layout
  badge, power.
- **Custom vector icons**: bar and popout icons are hand-authored vector
  shapes (`components/AppIcon.qml` + `components/Vectors.js`: speaker with
  waves, sun, Bluetooth rune, Wi-Fi arcs + dot, Ethernet port, power, restart,
  logout, keyboard) drawn via `QtQuick.Shapes`, so they render crisply, are
  exactly centred, and have consistent visual weight in every orientation.
- **Palette-coloured icons and shapes**: every icon and workspace marker draws
  from a Pywal hue (see palette mapping below) instead of flat grey:
  volume → `accent`, brightness → `hue3` (color3), Bluetooth → `hue5`
  (color5), network → `hue2` (color2), language badge → `hue6` (color6),
  power → `hue1` (color1); popout headers use the same mapping. Hover/active
  backgrounds are tinted with the icon's own colour. All hues animate with a
  `ColorAnimation` when Pywal changes.
- **Clock**: one clean monospace line (`10:29`) in vertical bars and
  `10:29 AM` in horizontal bars, centred in the same rounded-square hit area
  as the other buttons; no two-line cramped clock, no AM/PM blob in vertical
  bars. Exact time details stay in the clock popout.
- Body text uses `Noto Sans` with fontconfig fallback to `Noto Sans Arabic`,
  Noto CJK, Noto emoji, etc.; remaining panel glyphs use Nerd Font
  (`JetBrainsMono Nerd Font`).
- Hover feedback: soft tinted background, slight scale, animated colours.
- All four edges: changing `bar.position` re-orients the bar, upper/bottom
  clusters, workspace flow, and popout direction automatically.

### Popout rules

- **Hover opens every regular popout**: clock, volume, brightness, Bluetooth,
  network and language behave the same way as the clock — resting the pointer
  on the icon for ~320 ms opens the tab unpinned. Moving from the icon into the
  open panel keeps it open; moving the pointer away from both the icon and the
  panel closes it after ~260 ms. Hovering another icon always switches to that
  tab after the same delay, even when the current tab (for example the system
  monitor) is pinned/open — the bar never becomes unresponsive while a popup is
  showing.
- **Click pins/opens**: clicking a bar icon pins the current tab (click its icon
  again to close; clicking another icon opens that one pinned). Clicking inside
  the panel (sliders, toggles, calendar navigation, lists) does **not** pin a
  hover-opened tab, so it still disappears after moving away. Only one regular
  popout is open at a time.
- **System monitor**: the center pulse button opens the large hardware
  dashboard on **click** (pinned); close it with outside click, the button
  again, or Escape.
- **System tray menu**: right-click a tray icon (or left-click when the item is
  menu-only) to open its DBusMenu in the same anchored popout window; submenu
  entries push a Back row, clicking an entry triggers it and closes the menu,
  and clicking outside / pressing Escape / right-clicking the same icon closes
  it. Tray icons themselves do not open on hover.
- Popouts open from the bar side into available space, aligned with the icon
  (arrow at the icon's centre line) and clamped to the screen (top/bottom or
  left/right). If the bar moves while a popout is open, it closes cleanly.
- Close on Escape (pinned popouts), outside click (full-screen click-catcher
  below the popout; first click is consumed), or opening another panel/modal.
- Animations: fade + slide (12 px toward the bar) + scale 0.955→1 with
  `OutCubic`, exit `InCubic`; duration from `animations.duration`; zero when
  disabled or `reduced_motion = true`.

---

## 8. Modules

### Workspaces
- Data from `Quickshell.Hyprland` IPC/events (`workspaces`, `toplevels`,
  `monitorFor(screen)`), no polling.
- States and palette colours: each workspace gets its own Pywal hue cycling
  through `hue2..hue6, hue1`; active = tinted pill with animated slide + dot
  ring, occupied = filled dot in the workspace hue, empty = hollow ring,
  urgent = pulsing error colour (unless motion reduced). Numbers mode uses the
  same hues. Palette changes animate the markers.
- Click switches (`hl.dsp.focus({ workspace = N })` on Hyprland 0.57 Lua
  configs, legacy `workspace N` otherwise); wheel cycles existing workspaces
  (`e+1`/`e-1`) when `workspaces.scroll = true`.
- Workspace strip is windowed to 9 cells (12 in horizontal bars), centred on
  the active workspace, so the bar stays compact with many workspaces.
- Updates on workspace create/destroy/move and monitor changes via Hyprland
  events.

### Volume
- Native `Quickshell.Services.Pipewire`; `PwObjectTracker` binds the default
  sink; reactive `volume`/`muted`; no wpctl polling.
- Bar icon changes with level/mute. Click → panel with current volume, slider
  (0..`volume.max`), mute/unmute, current output device, and output device
  selection (`Pipewire.preferredDefaultAudioSink`).
- Mouse wheel on the bar icon steps by `volume.step`, clamped to
  `[0, volume.max]`; increasing volume unmutes.

### Brightness
- Detection at startup: `brightnessctl -l -m` looking for class `backlight`
  (LEDs are ignored) → else `ddcutil detect --brief` + VCP 10 probe → else
  `unavailable` (clear message, no fake slider).
- Supports laptop backlights (`brightnessctl`) and external monitors through
  DDC/CI (`ddcutil`, VCP 10) when the display exposes brightness and the user
  can access the relevant `/dev/i2c-*` device.
- Icon reflects backend/level (dim sun when unavailable). Click → panel with
  slider, percentage, backend label; unavailable panel shows the reason and a
  Retry button. Wheel on the icon steps by `brightness.step` when available.
- Debounced writes (180 ms), optimistic UI, single in-flight set command, 700 ms
  post-set verification, 15 s background poll, DDC polling suppressed while
  interacting; minimum 1% to avoid blacking out DDC panels. See section 12 for
  troubleshooting.

### Bluetooth
- Native `Quickshell.Bluetooth` (BlueZ D-Bus). Adapter power toggle, scan
  button (15 s auto-stop, stopped when the popup closes), connected/paired/
  nearby lists, connect/disconnect/pair/cancel-pair/retry/forget actions,
  battery percentage when BlueZ provides it.
- Explicit states: loading, unavailable (no adapter), blocked (rfkill),
  disabled, connected, connecting, disconnecting, pairing, failed with reason
  (`Could not connect`, `Pairing failed`, timeouts). Actions are tracked with
  timeouts; failures are retryable.

### Network
- Native `Quickshell.Networking` (NetworkManager D-Bus). Bar icon distinguishes
  Wi-Fi (accent + dot), Ethernet (+ dot), connecting (cog), disabled (wifi-off),
  disconnected (outline); tooltip-free by design.
- Panel: current connection card (name, IPv4 + interface + signal/link speed,
  Disconnect), Wi-Fi toggle, live scan (4 s on open + Scan/Stop button),
  sorted network list (connected → connecting → saved → signal), signal glyphs
  (0–100%), security lock, saved indicator, Connect/Disconnect.
- Protected networks open an inline **hidden password input** (`echoMode:
  Password`, optional show/hide eye, Enter submits, Cancel/Esc). The password
  is kept only in QML memory, passed once to `WifiNetwork.connectWithPsk()`,
  and immediately cleared; it is never passed to a shell command, written to a
  file, stored in runtime/state, or logged. Failure reasons
  (`NoSecrets`, `WifiAuthTimeout`, …) reopen the password prompt with a clear
  message. Saved networks connect directly; if authentication fails a password
  prompt is offered.
- IP addresses are fetched with `nmcli -g IP4.ADDRESS device show <iface>`
  because Quickshell's `NetworkDevice.address` currently reports the MAC
  address.
- Ethernet row shows link speed, IP, cable state, and Disconnect when wired.

### Keyboard language
- Layouts come from Hyprland (`hyprctl -j devices`, main keyboard; fallback
  `getoption input:kb_layout`), refreshed on `activelayout` and
  `configreloaded` events — only the main keyboard's events trigger a refresh.
- Labels: built-in table for common XKB codes (`us`→EN, `ara`→AR, `ru`→RU,
  `de`→DE, `fr`→FR, `fa`→FA, `ja`→JA, …); any other code falls back to its
  first two letters uppercased. Display names cover common layouts and use the
  active keymap name reported by Hyprland. Nothing is hardcoded to only two
  layouts; all comma-separated `input.kb_layout` entries are shown.
- Switching uses `hyprctl switchxkblayout all <index>` so every keyboard device
  follows, and the badge updates from Hyprland's `activelayout` events (works
  with `grp:alt_shift_toggle` or any other keybinding). Click opens the selector
  (or cycles when `keyboard.click_to_cycle = true`); right-click always opens
  the selector. Text uses Noto Sans fallback for international names.

### Clock and calendar (hover popout)
- Single-line time in the bar in all positions (AM/PM shown in horizontal
  bars and in the popout); hover opens after 320 ms and moving away closes it;
  clicking the clock icon pins it (clicking inside the calendar does not pin).
- Popout: Canvas analog clock with smooth 50 ms second hand (ticks every second
  with reduced motion), digital time (12 h default, optional seconds), localized
  Gregorian long date, current Hijri date line, Gregorian/Hijri tabs (Gregorian
  first), month navigation, Today button, and locale-aware week start/weekday
  names (via `Qt.locale()`).
- Hijri tab: Umm al-Qura month grid using the bundled table (section 9), today
  highlighted with the configured ±2 day adjustment, Hijri month names in
  Arabic for Arabic locales and English otherwise, calculation method and
  adjustment shown in the footer.

### System tray (StatusNotifierItem)
- Uses Quickshell's native `SystemTray` service (`Quickshell.Services.SystemTray`)
  to receive StatusNotifierItem apps — no external tray daemon or wrapper.
- Tray buttons are placed **directly below the center system-monitor button**
  in vertical bars (to the right of it in horizontal bars) and disappear
  automatically when no tray items are registered. Icons render at bar icon
  size with `IconImage` (original app colours, no tinting), with a vector
  fallback icon and an attention dot when an item requests attention
  (`NeedsAttention`).
- `services/Tray.qml` resolves all SNI icon forms: theme icon names, file
  paths/URLs, blurred `image://qspixmap/...` URLs, and `name?path=...` entries
  (including Steam's `steam_tray_mono?path=...`).
- **Hover tooltip:** hovering a tray icon shows a small click-through label
  (`TrayTooltipWindow`, regular popout styling) next to the bar with the app
  title and its tooltip description if present, clamped to the screen on every
  bar edge; it hides when the pointer leaves or a popup opens.
- Interaction per icon:
  - **Left click:** opens the item's DBusMenu context menu when available
    (primary action — no need to right-click); for `clipvault` it opens the
    custom-bar clipboard-history popup directly; items without a menu call
    `activate()`.
  - **Right click:** opens the DBusMenu when present, otherwise
    `secondaryActivate()`.
  - **Middle click:** `secondaryActivate()`.
  - **Mouse wheel:** forwarded to the item (`scroll(delta)`), e.g. volume
    control in tray applets.
- Context menu (`TrayMenuPopout`): rendered in the regular anchored popout
  window above the bar (arrow pointing at the tray icon, correct direction for
  all four bar edges), with palette-styled hover rows, separators, disabled
  entries, check/radio state marks, submenu chevrons and nested submenu
  navigation with a Back row. Clicking an entry calls `triggered()` and closes
  the menu; outside click, Escape, or clicking the same icon again closes it;
  clicking another tray icon while a menu is open switches directly to that
  item's menu. clipvault's "Open clipboard" entry opens the custom-bar
  clipboard popup instead of the unavailable Caelestia UI. Verified with real
  SNI apps (Steam menu with separators/items and clipvault menu including a
  submenu) and the tooltip was verified on hover.

### Clipboard history (SUPER+X / clipvault)
- `services/Clipvault.qml` talks to the user's `clipvault` CLI
  (`clipvault list --json --limit 200`, `clipvault copy <id>`), so the
  clipboard-history popup no longer depends on the Caelestia shell integration
  (`clipvault open` targets Caelestia and fails when Caelestia is stopped).
- `ClipboardWindow` is a centered modal overlay (same visual language as the
  wallpaper selector): header with clipboard icon, item count, live search
  field (filters text/image items locally by preview, kind, MIME, image
  dimensions and `#id`), refresh button, close button, scrollable list with
  image thumbnails or clipboard icon, title/preview, size + relative time + use
  count, and selected/hover states.
- Keyboard/mouse: search has focus on open (typing filters); `↓` moves into the
  list; `↑`/`↓` navigate; `Enter` copies the highlighted item; clicking a row
  copies it; `Esc` clears a non-empty search then closes; outside click closes.
  On successful `clipvault copy` the popup closes; errors (daemon unavailable,
  copy failure) are shown inline.
- Open with `shellctl toggle-clipboard`, `qs -c custom-bar ipc call clipboard
  toggle`, the clipvault tray icon's left click, or a Hyprland binding such as:
  ```lua
  hl.bind("SUPER + X", hl.dsp.exec_cmd("'/path/to/custom-bar/shellctl' toggle-clipboard"))
  ```
  Replace any old `SUPER + X` bind (`clipvault open`, which targeted the
  Caelestia UI) with this command to use the standalone popup.

### System monitor (center popout)
- Center button in the bar (pulse/activity vector icon, `hue4`); clicking it
  opens a large **620 px** live dashboard popout styled like the bar/other
  tabs, positioned/clamped on the correct side for all four bar edges.
- `services/SystemStats.qml` polls `services/sysinfo.sh` once per second **only
  while the popout is open** (first follow-up sample after 300 ms so CPU usage
  appears quickly) and formats/updates the dashboard smoothly.
- Cards (2×2 grid):
  - **Processor** — usage % (computed from `/proc/stat` deltas), package
    temperature (hwmon `coretemp`/`k10temp`), thread count and 1-min load.
  - **Graphics** — utilization %, VRAM used/total, temperature and power draw
    via `nvidia-smi` (fallback to `/sys/class/drm/.../gpu_busy_percent` +
    hwmon for other GPUs; degrades to “GPU unavailable”).
  - **Memory** — RAM used/total with percentage bar; swap used/total.
  - **Storage** — real mounted `/dev/*` filesystems ≥ 1 GiB from `df -PT -B1`
    (root and extra drives such as `/mnt/games`) with used/total/percentage
    bars; shows the NVMe temperature from hwmon in the subtitle when present.
- Each card has its own palette hue (CPU `hue4`, GPU `hue5`, memory `hue2`,
  storage `hue3`), custom vector icons (chip, GPU card, RAM stick, drive), and
  smooth animated bars; temperatures turn warning/error colours when hot.
- `sysinfo.sh` is a single fast (~60 ms) shell snapshot using `/proc`, `/sys`
  and one `nvidia-smi` query; unavailable fields display `—` gracefully.

### Session / power drawer
- Power button opens a **compact rectangular card** at the right side (384 px
  wide, vertically centred, hugging its content — not a full-height panel),
  regardless of where the bar sits. It uses the same popout animation as
  volume/brightness (fade + slide + scale from the right, `animations.duration`).
  Header/rows/icons/confirmation text were scaled up so it does not feel tiny
  (64 px action rows, 19 px title, 20 px vector icons, large confirm buttons).
- Exactly three primary actions: **Restart**, **Shutdown**, **Log out**, with
  palette-tinted vector icons (accent / error / hue4) and compact rows.
- Each action opens an animated confirmation view inside the same compact card
  with title, consequence text, Cancel and Confirm buttons (button shows a
  spinner while running; errors are displayed inline).
- Commands (`runtime.json` → `session`):
  - Restart: `systemctl reboot`
  - Shutdown: `systemctl poweroff`
  - Log out: detected at build time by `shellctl`:
    - Hyprland 0.57 Lua mode (`hyprctl repl` reports `hl.dsp.exit` as a
      function) → `hyprctl dispatch 'hl.dsp.exit()'` (current setup).
    - otherwise `hyprshutdown` if installed; else legacy
      `hyprctl dispatch exit`.
- No `sudo` is required: systemctl goes through logind/polkit
  (`hyprpolkitagent` authentication may appear). Escape or outside click closes
  the panel (disabled while a command is running).
- **Interactive pull from the side**:
  - One always-mapped overlay surface draws a slim palette-coloured handle at
    the right screen edge (vertically centred; hidden while a modal/popout is
    open or a fullscreen window is active on that screen). Its input mask is
    limited to the handle while idle so everything else stays click-through.
  - Pressing and dragging the handle left **pulls the card out with the
    pointer**: drag progress (0..1 over 240 px) directly drives the card's
    x-position, opacity and scale, sliding it in from the screen edge 1:1 —
    no canned animation while your finger/mouse is down. The handle tab also
    slides/stretches and brightens with the pull.
  - Releasing past 28% of the pull completes the open (short ease to 100%);
    releasing earlier slides the card back out and closes it. A simple click
    (no movement) opens the panel normally.
  - While the panel is open it can be dragged sideways by its background/left
    grip (OpenHand cursor); releasing past ~84 px toward the right dismisses it
    with a slide-out, otherwise it springs back. Dragging is disabled while an
    action is running.
- Keyboard: `Up`/`Down` move the focus ring between the three actions, `Enter`
  opens the confirmation, `Enter` again confirms, `Esc` goes back / closes.
- The command stored for this machine is recorded in `runtime.json`
  (`session.logout_kind = "hyprland-lua"`).

---

## 9. Wallpaper selector & Pywal workflow

### Opening
- Hyprland shortcut (from the wizard) → `shellctl toggle-wallpaper` →
  `qs -c custom-bar ipc call wallpaper toggle`.
- If the shell is not running, `toggle-wallpaper` starts it first.
- Quickshell IPC can also be called directly:
  `qs -c custom-bar ipc call wallpaper toggle|open|close`.

### Using the selector
- Full-screen modal with a responsive thumbnail grid, filename search
  (`/` or type to search when the grid is focused), count, larger preview,
  resolution-independent layout, empty-directory state, error state, loading
  state and truncation notice (>5000 images).
- Keyboard: arrows navigate, `Enter` applies, `/` or typing jumps to search,
  `Tab`/`Down` from search moves to the grid, `Esc` closes, double-click applies.
- Thumbnails are 480×300 JPEGs cached in `~/.cache/custom-bar/thumbs/`, keyed by
  real path + mtime + size, generated lazily and cached across launches.
  **Images appear immediately:** every tile renders the image itself right
  away (decoded asynchronously at thumbnail size by Qt) and silently swaps to
  the cached thumbnail once the background generator finishes; there is no
  blocking spinner state. The background queue defers starting the next
  thumbnail after the previous process exits (`Qt.callLater`) and drains all
  images reliably (verified 27/27 generated, then cached).
- **Selecting a wallpaper closes the selector first:** applying (double-click,
  Enter, or “Set wallpaper”) dismisses the selector immediately; the wallpaper
  pipeline starts ~220 ms later so the UI exit animation finishes before awww
  begins its transition and Pywal recolours the shell. The selector does not
  sit there showing an “applying” spinner. If applying fails, the error is
  saved and shown next time the selector is opened.

### Apply pipeline (`shellctl wallpaper PATH`)
1. Validate path (regular readable file, JPG/JPEG/PNG/WebP), resolve real path.
   A lock directory prevents concurrent applies.
2. Ensure `awww-daemon` is running; set wallpaper with
   `awww img <path> --resize crop --transition-type grow --transition-pos 0.5,0.5 --transition-duration 1.1 --transition-fps 60 --transition-bezier 0.22,1,0.36,1`.
3. Run Pywal **once** with `wal -n -q -i <path>` (`-n` = skip wallpaper handling,
   so Pywal and awww never fight).
4. Wait for Pywal to complete and verify `~/.cache/wal/colors.json` exists,
   parses, and belongs to the selected wallpaper (retry up to 4 s).
5. Save `~/.local/state/custom-bar/wallpaper.json`.
6. Call `qs -c custom-bar ipc call shell refreshPalette`; in addition the QML
   `Colors` service watches `colors.json`, so the palette updates live even
   without IPC. **No shell restart.**
7. Run `hyprctl reload` (when a Hyprland session is available) so
   `general:col.active_border` / `inactive_border` from `~/.cache/wal/colors.lua`
   recolour the window borders immediately with the new palette.

Pywal also regenerates its normal template outputs on every run (e.g.
`~/.cache/wal/colors-kitty.conf` included by kitty and the user's custom
`colors.lua` read by `hyprland.lua` via `wal` templates), so terminal/application
colours follow the same palette. The pipeline reloads Hyprland right after Pywal,
so window borders follow the wallpaper live instead of keeping the palette from
the last Hyprland startup/manual reload. `custom-bar` never invokes Caelestia or
Matugen.

### Palette mapping (`services/Colors.qml`)
Source: `~/.cache/wal/colors.json` only (missing/partial files keep the last
good palette, or a readable built-in fallback if Pywal never ran).

- `background` = `special.background`
- `foreground` = `special.foreground`, adjusted for ≥7:1 contrast on background
- `surface` / `surfaceHigh` = background mixed toward foreground (7.5% / 14%)
- `accent` = most expressive of `color1..color6` (saturation + contrast score),
  adjusted for ≥4.2:1 contrast on surface and background
- `accentForeground` = black or white, whichever contrasts more with accent
- `muted` = foreground/background mix adjusted for ≥4.5:1 on surface
- `border` = background/accent mix
- `warning`, `error`, `success` = `color3`, `color1`, `color2` adjusted for
  ≥4.5:1 on surface
- `hue1..hue6` = Pywal `color1..color6`, contrast-adjusted for icon/shape use
  (≥4.2:1 on surface, ≥3.6:1 on background); these drive the coloured icons,
  workspace markers and popout header icons, and animate on palette changes

All semantic colours animate with `ColorAnimation` using
`animations.duration` (instant with reduced motion / animations disabled).

### Restoring on later logins
- The palette lives in `~/.cache/wal/colors.json` (persistent).
- On shell start, `shellctl wallpaper-restore` restores the last wallpaper
  selected through this project with awww (no-op if awww already shows it or if
  nothing was saved yet), regenerates Pywal only if the palette file is missing,
  and refreshes the shell.

---

## 10. Shortcut integration (managed, idempotent)

- Managed binding file: `~/.config/hypr/custom-bar/bindings.lua`
  ```lua
  -- custom-bar-shortcut: SUPER + W
  if hl and hl.bind and hl.dsp and hl.dsp.exec_cmd then
      hl.bind("SUPER + W", hl.dsp.exec_cmd("'~/.config/quickshell/custom-bar/shellctl' toggle-wallpaper"), {
          description = "custom-bar: open wallpaper selector",
      })
  end

  -- Soft blur behind the translucent custom-bar card only (namespace: custom-bar).
  -- ignore_alpha skips the transparent padding and the soft gradient shadow;
  -- only pixels with alpha >= 0.25 (the card, opacity >= 0.3) are blurred.
  if hl and hl.layer_rule then
      hl.layer_rule({
          name = "custom-bar-blur",
          match = { namespace = "^custom-bar$" },
          blur = true,
          ignore_alpha = 0.25,
      })
  end
  ```
- Include block appended once to `~/.config/hypr/hyprland.lua`:
  ```lua
  -- >>> custom-bar managed include (do not edit) >>>
  pcall(dofile, "~/.config/hypr/custom-bar/bindings.lua")
  -- <<< custom-bar managed include <<<
  ```
  The block is replaced in place if it already exists (never duplicated), a
  timestamped backup is made before any change, and the edited config is
  validated with `Hyprland --verify-config --config <temp>` before replacing the
  real file. `hyprctl reload` applies it; nothing else in `hyprland.lua` is
  rewritten by the controller.
- Conflict detection: `hyprctl binds -j`; compares normalized modifier bitmask
  (SUPER/CTRL/ALT/SHIFT; Caps Lock binds ignored) and key name, ignoring
  non-active submaps and mouse binds. The shell's own managed binding is ignored
  when re-checking the same shortcut, so saving unchanged settings is a no-op.
  A conflicting shortcut is refused with clickable alternatives; the wizard
  never silently replaces an existing binding.
- If a shortcut was already bound to another tool, remove/comment the old
  binding in `hyprland.lua` before saving it through the wizard (or let the
  wizard suggest a free combination). After saving, `hyprctl binds -j` shows a
  single binding with the description `custom-bar: open wallpaper selector`.
- Shortcut normalization: modifiers in canonical order (`SUPER`, `CTRL`,
  `ALT`, `SHIFT`), keys in Hyprland keysym style (`W`, `1`, `F12`, `left`,
  `Return`, `space`, …). At least one of SUPER/CTRL/ALT is required. Values are
  validated before being embedded in the managed Lua file.

---

## 11. Hijri calendar details

- **Method:** Umm al-Qura (`islamic-umalqura`), the calendar used by ICU and
  Saudi Arabia. No arithmetic/tabular approximation is invented.
- **Data:** `components/Hijri.js` contains a generated table of Julian Day
  Numbers for the first day of each Hijri month from **1400 AH to 1506 AH**
  (and a sentinel for 1507-01), generated from ICU data via Node's
  `Intl.DateTimeFormat('en-u-ca-islamic-umalqura')` on 2026-12-28.
- **Verification performed:**
  - every month length in the table is 29 or 30 days;
  - round-trip for all 1284 months (month start JDN → Hijri = day 1 of that
    month);
  - known dates: 2024-03-11 → 1 Ramadan 1445; 2025-03-01 → 1 Ramadan 1446;
    2025-06-26 → 1 Muharram 1447; 2026-06-16 → 1 Muharram 1448;
    2026-12-28 → 19 Rajab 1448 AH.
- **Adjustment:** `clock.hijri_day_adjustment` (-2…+2) shifts the JDN before
  conversion, affecting the today highlight and displayed dates; the footer
  shows when an adjustment is active.
- **Dependencies:** none at runtime (pure JS; no Intl needed in QML).
- **Localization:** Gregorian month/weekday names and week start come from
  `Qt.locale()`. Hijri month names are built in for Arabic (e.g. رجب) and
  English (Rajab); other locales use English Hijri names. The current date line
  in the popout also shows the Hijri date in the active language.
- Outside 1400–1506 AH the grid navigation stops at the table bounds.

---

## 12. Brightness backend troubleshooting

Detection order (the panel subtitle shows the active backend):

1. `brightnessctl -l -m` → first device whose class is `backlight`.
   LEDs (`leds`) are not accepted. If none:
2. `ddcutil detect --brief` → displays; prefers the one whose DRM connector
   matches an active Hyprland monitor; then `getvcp 10 --brief` checks VCP 10
   (brightness). If that fails or no display responds:
3. `unavailable`: panel shows the reason and Retry; the bar icon is dimmed and
   scrolling does nothing.

On systems without `/sys/class/backlight`, install `ddcutil` and make sure
your user can access the monitor's `/dev/i2c-*` device (for example via a udev
rule or the `i2c` group).

If brightness does not work:

```sh
brightnessctl -l -m                 # look for a line containing ",backlight,"
ddcutil detect --brief              # lists displays and /dev/i2c-N
ddcutil -d 1 getvcp 10 --brief      # should print: VCP 10 C <cur> <max>
ddcutil -d 1 setvcp 10 50           # manual test
```

- **DDC/CI permissions:** your user needs read/write access to the i2c device.
  This setup already grants access (udev rule or ACL). Otherwise add a udev
  rule for `i2c-dev` (e.g. group `i2c` and add your user to it), reload udev,
  and replug/re-login. `ddcutil` needs `i2c-dev` loaded.
- **Monitor setting:** enable “DDC/CI” in the monitor's OSD menu; some monitors
  need it enabled for VCP 10 (and sometimes VCP 0x10 sleep settings can
  interfere).
- **Kernel driver conflicts:** if another driver claims the i2c bus, test with
  the monitor's other input or blacklist conflicting drivers.
- **DDC lag/flicker:** the bar debounces writes (180 ms), serializes commands,
  skips polling while interacting, polls only every 15 s, and clamps minimum
  brightness to 1% to avoid blanking the panel. If DDC commands still lag,
  avoid dragging the slider very quickly; the final value is always sent.
- Click **Retry detection** in the panel after fixing permissions/cables.

---

## 13. Bluetooth & NetworkManager requirements

### Bluetooth
- `bluetooth.service` running (it is), adapter not rfkill-blocked
  (`rfkill list bluetooth`), BlueZ ≥ 5.4x (tested 5.88).
- Quickshell's native Bluetooth plugin talks to BlueZ over the system D-Bus
  (`org.bluez`); no `bluetoothctl` parsing is used by the shell.
- Pairing needs a BlueZ agent; Quickshell registers pairing support used by
  `pair()`/`cancelPair()`. Put the target device in pairing mode and press
  **Scan**, then **Pair** in the Nearby Devices list. Some devices require
  confirming a passkey/agent prompt.
- Connecting to a paired device that is off/out of range shows
  `Connecting…` then `Could not connect to the device` with **Retry**
  (verified with `br-connection-page-timeout`). Battery percentage is shown
  when BlueZ exposes it (verified connected state showed `50%`).
- Power toggle writes the adapter's `Powered` property; blocked/disabled states
  disable the switch and explain why.

### NetworkManager
- `NetworkManager.service` running, Wi-Fi device managed by NetworkManager
  (checked with `nmcli dev status`). The shell uses Quickshell's native
  Networking backend (`org.freedesktop.NetworkManager` D-Bus), not `nmcli`
  parsing for state; `nmcli -g IP4.ADDRESS` is used only to read the IP address.
- Toggling Wi-Fi uses NetworkManager's `WirelessEnabled` property (polkit may
  prompt if your user lacks permission).
- Password handling: hidden input → `WifiNetwork.connectWithPsk()` only. Never
  written to disk or logs. Saved networks connect with `Network.connect()`;
  authentication failures prompt again with a reason.
- Hidden SSIDs are not listed until NetworkManager exposes them; use
  `nmcli dev wifi connect` manually if needed.
- If the panel shows no networks, verify `nmcli dev wifi list` and that the
  Wi-Fi radio is enabled (`nmcli radio wifi on`).

---

## 14. Keyboard layouts

- Configure any layouts in Hyprland as usual, e.g.
  `input = { kb_layout = "us,ara,de", kb_variant = "", kb_options = "grp:alt_shift_toggle" }`.
- The bar reads the main keyboard's layout list (`hyprctl -j devices`), shows a
  compact badge (EN, AR, DE, …), and updates on Hyprland `activelayout` events
  (so `grp:alt_shift_toggle`, per-device scripts, etc. all stay in sync).
- Selecting a layout in the popout runs `hyprctl switchxkblayout all <index>`
  so all keyboard devices switch together.
- The popout lists every configured layout with its full name; labels fall back
  to the first two letters for unknown XKB codes. With only one layout
  configured a note explains that.
- `keyboard.click_to_cycle` (default `false`) switches the left-click action
  between “open selector” and “cycle layouts”; right-click always opens the
  selector.

---

## 15. Validation and limitations

- `scripts/validate.sh` runs repeatable static checks: Lua syntax for
  `config.lua` and every controller module (`luac -p`), `shellctl check`,
  sandboxed `shellctl build`, JSON round-trip, shortcut parser cases, Hyprland
  autostart helper idempotency, Umm al-Qura Hijri table checks, the
  `services/sysinfo.sh` snapshot, and palette sanity when
  `~/.cache/wal/colors.json` exists.
- `shellctl check/build/reload` validate `config.lua` before writing:
  type/range/enum errors, unknown keys and syntax errors are reported with
  paths; `runtime.json` and the running shell are left untouched on errors.
- The bar and its panels were exercised on Hyprland 0.57.2 with Quickshell
  0.3.2 in all four bar orientations, on left/right/top/bottom edges, across
  multiple Pywal palettes, and in an isolated nested-Hyprland session for
  destructive/pointer/keyboard tests.
- Verified interaction flows: hover popouts (open/switch/auto-close, mouse
  entering the panel), click-to-pin, Escape/outside-click closing, session
  drawer pull-to-open and confirmation UI (without executing restart/shutdown/
  logout), wallpaper selector grid/search/keyboard/Esc and apply pipeline
  (`awww` + `wal -n` + live palette refresh), setup wizard folder chooser and
  shortcut conflict detection with safe `config.lua`/`hyprland.lua` updates,
  system monitor live CPU/GPU/RAM/storage/temperature readings, and Hyprland
  autostart replacement of an active Caelestia line.
- Hardware-dependent services degrade gracefully: unavailable brightness,
  absent Bluetooth adapter, disconnected Wi-Fi, or a missing `nvidia-smi` show
  clear states/messages instead of fake controls.
- The system tray was verified with live StatusNotifierItem apps registered on
  the session bus (Steam and clipvault): icons rendered below the center
  system-monitor button, hovering highlighted them and showed the hover
  tooltip, DBusMenu context menus opened on the anchored popout (including item
  lists, separators and submenu entries), and Escape/outside click closed them.
- The clipboard-history popup was verified in a nested Hyprland session with
  the real clipvault daemon: list loaded with image thumbnails and text
  previews, local search filtered Arabic/English text and `#id`, Escape cleared
  search then closed the modal, Enter copied the selected item via `clipvault
  copy` and closed the popup, and `shellctl toggle-clipboard` / the `clipboard`
  IPC target toggled it.
- Sandbox tests use isolated `XDG_CONFIG_HOME`/`XDG_STATE_HOME`/`XDG_CACHE_HOME`
  and a nested compositor where needed; they never touch the user's real
  wallpaper/Pywal palette.
- Destructive session buttons (restart/shutdown/log out) were not executed
  during validation (only their confirmation UI and detected commands were
  checked).

## 16. Troubleshooting

- **Check everything quickly**
  ```sh
  ./shellctl check
  ./shellctl status
  qs -c custom-bar ipc call shell ping
  ```
- **See QML errors:** run `qs -c custom-bar --no-color` in a terminal (or
  `qs log`).
- **Config error:** `last-error.txt` in `~/.local/state/custom-bar/`; fix
  `config.lua`; the bar applies it automatically.
- **Wizard does not appear:** it only appears when `wallpaper.directory` is
  empty/unreadable, contains no supported images, or `wallpaper.shortcut` is
  empty/invalid, or when run with `shellctl setup`. Cancel does not mark setup
  complete.
- **Palette looks wrong / default:** confirm `~/.cache/wal/colors.json` exists
  and is valid JSON; run `wal -n -i <image>` or pick a wallpaper in the
  selector. `scripts/validate.sh` includes palette sanity checks.
- **Wallpaper not restored:** `~/.local/state/custom-bar/wallpaper.json` must
  exist and point to an existing image; `awww-daemon` must be running.
- **DDC brightness:** see section 12.
- **Bluetooth off/unavailable:** check `systemctl status bluetooth`,
  `rfkill list`, `bluetoothctl show`.
- **Wi-Fi list empty:** check `nmcli dev status`, `nmcli radio wifi`,
  NetworkManager permissions.
