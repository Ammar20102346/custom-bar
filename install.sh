#!/usr/bin/env bash
# custom-bar installer for Arch Linux + Hyprland (Quickshell + Lua).
# Copies the project into ~/.config/quickshell/custom-bar (preserving an
# existing config.lua), validates it, builds runtime.json, and configures
# Hyprland login autostart (replacing an active Caelestia autostart line).
set -euo pipefail

usage() {
    cat <<'EOF'
Usage: ./install.sh [--no-autostart]

Installs custom-bar into ${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/custom-bar,
validates config.lua, builds runtime.json, and configures Hyprland autostart so
`qs -c custom-bar -n -d` starts on login instead of Caelestia.

Options:
  --no-autostart   Do not touch ~/.config/hypr/hyprland.lua (or .conf)
  -h, --help       Show this help

Environment:
  CUSTOM_BAR_TARGET   Override install directory
                      (default: ${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/custom-bar)
EOF
}

NO_AUTOSTART=0
for arg in "$@"; do
    case "$arg" in
        --no-autostart) NO_AUTOSTART=1 ;;
        -h|--help) usage; exit 0 ;;
        *) echo "install.sh: unknown option: $arg" >&2; usage >&2; exit 2 ;;
    esac
done

say()  { printf '==> %s\n' "$*"; }
warn() { printf 'warning: %s\n' "$*" >&2; }

SRC="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
TARGET="${CUSTOM_BAR_TARGET:-$CONFIG_HOME/quickshell/custom-bar}"
HYPR_DIR="$CONFIG_HOME/hypr"

# ---- dependencies ---------------------------------------------------------
missing=()
for cmd in qs lua hyprctl; do
    command -v "$cmd" >/dev/null 2>&1 || missing+=("$cmd")
done
if [ "${#missing[@]}" -gt 0 ]; then
    cat >&2 <<EOF
install.sh: missing required command(s): ${missing[*]}

On Arch Linux install the dependencies, for example:
  sudo pacman -S --needed lua hyprland awww python-pywal16 imagemagick \\
      hyprlock ttf-jetbrains-mono-nerd noto-fonts noto-fonts-emoji \\
      brightnessctl ddcutil bluez bluez-utils networkmanager pipewire wireplumber
  # quickshell (AUR):
  yay -S quickshell-git     # or: paru -S quickshell-git

EOF
    exit 1
fi

optional_missing=()
for cmd in awww wal magick convert; do
    command -v "$cmd" >/dev/null 2>&1 || optional_missing+=("$cmd")
done
if [ "${#optional_missing[@]}" -gt 0 ]; then
    warn "optional tool(s) not found: ${optional_missing[*]} (wallpaper/palette/thumbnail features may degrade)"
fi

# ---- install files --------------------------------------------------------
if [ "$SRC" != "$TARGET" ]; then
    say "Installing custom-bar to $TARGET"
    mkdir -p "$TARGET"
    tar -C "$SRC" \
        --exclude='./.git' \
        --exclude='./.git/*' \
        --exclude='./.gitignore' \
        --exclude='./config.lua' \
        --exclude='./config.lua.bak-*' \
        --exclude='./*.bak-*' \
        --exclude='./*.log' \
        -cf - . | tar -C "$TARGET" -xf -
    if [ ! -f "$TARGET/config.lua" ]; then
        cp "$SRC/config.lua" "$TARGET/config.lua"
        say "Installed default config.lua (the first-run wizard will configure wallpaper folder + shortcut)"
    else
        say "Keeping existing $TARGET/config.lua"
    fi
else
    say "Source is already the install directory: $TARGET"
fi

chmod +x "$TARGET/shellctl" "$TARGET/services/sysinfo.sh" "$TARGET/scripts/validate.sh"
[ -f "$TARGET/install.sh" ] && chmod +x "$TARGET/install.sh"

# ---- validate + build runtime --------------------------------------------
say "Validating config.lua and generating runtime.json"
if ! "$TARGET/shellctl" build --quiet; then
    echo "install.sh: config.lua is invalid; fix it and run ./install.sh again." >&2
    exit 1
fi
"$TARGET/shellctl" check >/dev/null || {
    echo "install.sh: config.lua failed validation; run '$TARGET/shellctl check' for details." >&2
    exit 1
}

# ---- autostart ------------------------------------------------------------
ensure_classic_autostart() {
    local conf="$HYPR_DIR/hyprland.conf"
    if grep -Eq '^[[:space:]]*exec(-once)?[[:space:]]*=.*qs[[:space:]]+-c[[:space:]]+custom-bar' "$conf"; then
        say "Autostart already configured in $conf"
        return 0
    fi
    local backup
    backup="$conf.bak-custom-bar-$(date +%Y%m%d-%H%M%S)"
    cp -a "$conf" "$backup"
    # Disable an active Caelestia autostart line, if present.
    sed -i -E 's/^([[:space:]]*)(exec(-once)?[[:space:]]*=.*qs[[:space:]]+-c[[:space:]]+caelestia.*)$/\1# [custom-bar] disabled Caelestia autostart: \2/' "$conf"
    if ! grep -q '^# >>> custom-bar autostart (managed) >>>' "$conf"; then
        printf '\n# >>> custom-bar autostart (managed) >>>\nexec-once = qs -c custom-bar -n -d\n# <<< custom-bar autostart <<<\n' >> "$conf"
    fi
    say "Autostart configured in $conf (backup: $backup)"
    if command -v hyprctl >/dev/null 2>&1; then
        hyprctl reload >/dev/null 2>&1 || warn "hyprctl reload failed; reload Hyprland manually."
    fi
}

if [ "$NO_AUTOSTART" -eq 0 ]; then
    if [ -f "$HYPR_DIR/hyprland.lua" ]; then
        say "Configuring Hyprland autostart (hyprland.lua) to start custom-bar instead of Caelestia"
        if ! "$TARGET/shellctl" autostart; then
            warn "could not update $HYPR_DIR/hyprland.lua automatically; add 'qs -c custom-bar -n -d' to hl.on(\"hyprland.start\", ...) manually."
        fi
    elif [ -f "$HYPR_DIR/hyprland.conf" ]; then
        say "Configuring Hyprland autostart (hyprland.conf) to start custom-bar instead of Caelestia"
        ensure_classic_autostart
    else
        warn "No Hyprland config found in $HYPR_DIR; add 'qs -c custom-bar -n -d' to your compositor autostart manually."
    fi
else
    say "Skipping Hyprland autostart (--no-autostart)"
fi

if command -v qs >/dev/null 2>&1 && qs list --all 2>/dev/null | grep -qi 'caelestia'; then
    warn "Caelestia is still running; stop it with: qs kill -c caelestia"
fi

cat <<EOF

Done. Next steps:

  1. Start the bar now:
       $TARGET/shellctl start
     (After Hyprland autostart is configured, it also starts automatically on login.)

  2. Run the setup wizard (wallpaper folder + shortcut, safe Hyprland binding):
       $TARGET/shellctl setup

  3. Verify:
       $TARGET/shellctl check
       $TARGET/shellctl status
       qs -c custom-bar ipc call shell ping

Configuration file:  $TARGET/config.lua
Documentation:       https://github.com/Ammar20102346/custom-bar
EOF
