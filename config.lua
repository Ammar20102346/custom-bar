-- ============================================================================
--  custom-bar configuration
-- ============================================================================
--  This is a plain Lua file. Only change the values on the right-hand side of
--  the equals signs; keep the names, commas and braces as they are.
--
--  After editing and saving, the running bar usually applies the change by
--  itself within a moment. You can also run:   ~/.config/quickshell/custom-bar/shellctl reload
--  To check for mistakes without touching the running bar, run:
--                                               ~/.config/quickshell/custom-bar/shellctl check
--
--  Booleans are written without quotes: true / false
--  Positions and names are written in "double quotes".
--  Colours are NOT configured here: they come from Pywal (~/.cache/wal/colors.json).
-- ============================================================================

return {
    -- ------------------------------------------------------------------------
    -- Bar appearance and placement
    -- ------------------------------------------------------------------------
    bar = {
        -- Screen edge where the bar floats: "left", "right", "top" or "bottom".
        -- The default is left (a vertical bar). Modules and popouts rearrange
        -- themselves automatically for every edge.
        position = "left",

        -- Thickness of the bar in pixels (36 - 96).
        -- This is the width for left/right bars and the height for top/bottom bars.
        thickness = 52,

        -- Gap in pixels between the bar and the screen edge (0 - 48).
        margin = 8,

        -- Corner rounding in pixels (0 - 48).
        radius = 18,

        -- Background opacity, from 0.3 (very transparent) to 1.0 (solid).
        opacity = 0.92,

        -- true: keep the bar hidden and reveal it when the pointer touches
        -- the screen edge. false: always visible.
        auto_hide = false,

        -- Size of the icons in pixels (12 - 40).
        icon_size = 20,
    },

    -- ------------------------------------------------------------------------
    -- Animations
    -- ------------------------------------------------------------------------
    animations = {
        -- false turns off popout, drawer and hover transitions.
        enabled = true,

        -- Transition length in milliseconds (80 - 400). 160 - 240 feels best.
        duration = 200,

        -- true: respect reduced-motion preferences; slides and scaling are
        -- skipped and changes happen instantly.
        reduced_motion = false,
    },

    -- ------------------------------------------------------------------------
    -- Clock and calendar popout (opens when hovering the clock, click to pin)
    -- ------------------------------------------------------------------------
    clock = {
        -- true: 12-hour time (e.g. 9:06 PM). false: 24-hour time (21:06).
        hour_12 = true,

        -- true: include seconds in the digital time line.
        show_seconds = false,

        -- true: show the Hijri calendar tab next to the Gregorian calendar.
        hijri_enabled = true,

        -- Shift the Hijri date by -2 to +2 days (moon-sighting adjustment).
        -- 0 uses the Umm al-Qura calendar as-is.
        hijri_day_adjustment = 0,
    },

    -- ------------------------------------------------------------------------
    -- Workspaces
    -- ------------------------------------------------------------------------
    workspaces = {
        -- true: scrolling the mouse wheel over the workspace list switches
        -- to the next/previous workspace.
        scroll = true,

        -- true: show workspace numbers. false: show minimal dots.
        show_numbers = false,
    },

    -- ------------------------------------------------------------------------
    -- Wallpaper selector and Pywal
    -- (The first-run setup wizard fills in directory and shortcut for you.)
    -- ------------------------------------------------------------------------
    wallpaper = {
        -- Folder that contains your wallpaper images (JPG, PNG, WebP).
        directory = "",

        -- Hyprland shortcut that opens the wallpaper selector,
        -- for example "SUPER + ALT + W". Written by the setup wizard.
        shortcut = "",

        -- true: also include images inside subfolders.
        recursive = true,
    },

    -- ------------------------------------------------------------------------
    -- Volume (optional tuning)
    -- ------------------------------------------------------------------------
    volume = {
        -- Maximum output volume in percent (10 - 150). Values above 100 amplify.
        max = 100,

        -- How much one mouse-wheel step changes the volume (1 - 25).
        step = 5,
    },

    -- ------------------------------------------------------------------------
    -- Brightness (optional tuning)
    -- ------------------------------------------------------------------------
    brightness = {
        -- How much one mouse-wheel step changes the brightness (1 - 25).
        step = 5,
    },

    -- ------------------------------------------------------------------------
    -- Keyboard layout badge (optional tuning)
    -- ------------------------------------------------------------------------
    keyboard = {
        -- false: clicking the layout badge opens the layout selector.
        -- true: clicking cycles to the next layout; right-click still opens
        -- the selector.
        click_to_cycle = false,
    },
}
