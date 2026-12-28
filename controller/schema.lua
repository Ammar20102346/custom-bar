-- Configuration schema, validation, and runtime.json generation.

local util = require("util")
local json = require("json")
local hypr = require("hypr")
local wallpaper = require("wallpaper")

local M = {}

M.VERSION = 1

M.DEFAULTS = {
    bar = {
        position = "left",
        thickness = 52,
        margin = 8,
        radius = 18,
        opacity = 0.92,
        auto_hide = false,
        icon_size = 20,
    },
    animations = {
        enabled = true,
        duration = 200,
        reduced_motion = false,
    },
    clock = {
        hour_12 = true,
        show_seconds = false,
        hijri_enabled = true,
        hijri_day_adjustment = 0,
    },
    workspaces = {
        scroll = true,
        show_numbers = false,
    },
    wallpaper = {
        directory = "",
        shortcut = "",
        recursive = true,
    },
    volume = {
        max = 100,
        step = 5,
    },
    brightness = {
        step = 5,
    },
    keyboard = {
        click_to_cycle = false,
    },
}

-- Field specs: type, optional enum/min/max/default
M.SPEC = {
    bar = {
        position = { type = "enum", values = { "left", "right", "top", "bottom" }, default = "left",
            doc = "Screen edge for the bar" },
        thickness = { type = "number", min = 36, max = 96, default = 52,
            doc = "Bar thickness in logical pixels" },
        margin = { type = "number", min = 0, max = 48, default = 8,
            doc = "Gap from the screen edge in logical pixels" },
        radius = { type = "number", min = 0, max = 48, default = 18,
            doc = "Corner radius of the bar" },
        opacity = { type = "number", min = 0.3, max = 1.0, default = 0.92,
            doc = "Background opacity (0.3 - 1.0)" },
        auto_hide = { type = "boolean", default = false,
            doc = "Hide the bar until the pointer touches the screen edge" },
        icon_size = { type = "number", min = 12, max = 40, default = 20,
            doc = "Icon glyph size in pixels" },
    },
    animations = {
        enabled = { type = "boolean", default = true, doc = "Master switch for animations" },
        duration = { type = "number", min = 80, max = 400, default = 200,
            doc = "Transition duration in milliseconds (160-240 recommended)" },
        reduced_motion = { type = "boolean", default = false,
            doc = "Disable slide/scale motion and keep only instant or minimal changes" },
    },
    clock = {
        hour_12 = { type = "boolean", default = true, doc = "Use 12-hour digital time" },
        show_seconds = { type = "boolean", default = false, doc = "Show seconds in digital time" },
        hijri_enabled = { type = "boolean", default = true, doc = "Show the Hijri calendar tab" },
        hijri_day_adjustment = { type = "integer", min = -2, max = 2, default = 0,
            doc = "Shift the Hijri date by -2..+2 days (moon sighting adjustment)" },
    },
    workspaces = {
        scroll = { type = "boolean", default = true, doc = "Mouse wheel over workspaces cycles workspaces" },
        show_numbers = { type = "boolean", default = false, doc = "Show workspace numbers instead of dots" },
    },
    wallpaper = {
        directory = { type = "string", default = "", doc = "Folder containing wallpapers (configured by the setup wizard)" },
        shortcut = { type = "string", default = "", doc = "Hyprland shortcut for the wallpaper selector, e.g. \"SUPER + ALT + W\"" },
        recursive = { type = "boolean", default = true, doc = "Include images from subfolders" },
    },
    volume = {
        max = { type = "number", min = 10, max = 150, default = 100, doc = "Maximum output volume in percent" },
        step = { type = "number", min = 1, max = 25, default = 5, doc = "Volume change per mouse-wheel step" },
    },
    brightness = {
        step = { type = "number", min = 1, max = 25, default = 5, doc = "Brightness change per mouse-wheel step" },
    },
    keyboard = {
        click_to_cycle = { type = "boolean", default = false,
            doc = "Clicking the layout badge cycles layouts; right-click always opens the selector" },
    },
}

local TOP_LEVEL_ORDER = { "bar", "animations", "clock", "workspaces", "wallpaper", "volume", "brightness", "keyboard" }

local function type_name(v)
    if v == nil then return "nil" end
    if type(v) == "number" then
        if math.type and math.type(v) == "integer" then return "integer" end
        return "number"
    end
    return type(v)
end

local function fmt_value(v)
    if type(v) == "string" then return string.format("%q", v) end
    return tostring(v)
end

local function check_field(path, spec, value, errors)
    local tv = type(value)
    if spec.type == "boolean" then
        if tv ~= "boolean" then
            errors[#errors + 1] = { path = path, message = "expected true or false (got " .. tv .. ": " .. fmt_value(value) .. ")" }
            return nil
        end
        return value
    elseif spec.type == "string" then
        if tv ~= "string" then
            errors[#errors + 1] = { path = path, message = "expected text in quotes (got " .. tv .. ": " .. fmt_value(value) .. ")" }
            return nil
        end
        return value
    elseif spec.type == "enum" then
        if tv ~= "string" then
            errors[#errors + 1] = { path = path, message = "expected one of: " .. table.concat(spec.values, ", ") .. " (got " .. tv .. ": " .. fmt_value(value) .. ")" }
            return nil
        end
        for _, allowed in ipairs(spec.values) do
            if value == allowed then return value end
        end
        errors[#errors + 1] = { path = path, message = "expected one of: " .. table.concat(spec.values, ", ") .. " (got " .. fmt_value(value) .. ")" }
        return nil
    elseif spec.type == "number" or spec.type == "integer" then
        if tv ~= "number" then
            errors[#errors + 1] = { path = path, message = "expected a number (got " .. tv .. ": " .. fmt_value(value) .. ")" }
            return nil
        end
        if value ~= value or value == math.huge or value == -math.huge then
            errors[#errors + 1] = { path = path, message = "expected a finite number" }
            return nil
        end
        if spec.type == "integer" and value ~= math.floor(value) then
            errors[#errors + 1] = { path = path, message = "expected a whole number (got " .. tostring(value) .. ")" }
            return nil
        end
        if spec.min and value < spec.min then
            errors[#errors + 1] = { path = path, message = "must be at least " .. tostring(spec.min) .. " (got " .. tostring(value) .. ")" }
            return nil
        end
        if spec.max and value > spec.max then
            errors[#errors + 1] = { path = path, message = "must be at most " .. tostring(spec.max) .. " (got " .. tostring(value) .. ")" }
            return nil
        end
        return value
    end
    errors[#errors + 1] = { path = path, message = "internal: unknown schema type" }
    return nil
end

--- Load and validate config.lua.
--- Returns { ok, raw, cfg, errors, warnings }.
function M.validate(paths, opts)
    opts = opts or {}
    local errors, warnings = {}, {}
    local res = { ok = false, raw = nil, cfg = {}, errors = errors, warnings = warnings }
    local path = paths.config_lua
    if not util.is_file(path) then
        errors[#errors + 1] = { path = path, message = "file not found" }
        return res
    end
    local chunk, lerr = loadfile(path)
    if not chunk then
        local msg = tostring(lerr):gsub("^" .. path:gsub("([^%w])", "%%%1") .. ":", "config.lua:")
        errors[#errors + 1] = { path = "config.lua", message = "Lua syntax error: " .. msg }
        return res
    end
    local ok, data = pcall(chunk)
    if not ok then
        local msg = tostring(data):gsub("^" .. path:gsub("([^%w])", "%%%1") .. ":", "config.lua:")
        errors[#errors + 1] = { path = "config.lua", message = "Lua error while evaluating: " .. msg }
        return res
    end
    if type(data) ~= "table" then
        errors[#errors + 1] = { path = "config.lua", message = "must return a table, e.g. `return { bar = { ... } }` (got " .. type(data) .. ")" }
        return res
    end
    res.raw = data
    local cfg = {}
    -- Unknown top-level keys -> warnings.
    for k in pairs(data) do
        if not M.SPEC[k] then
            warnings[#warnings + 1] = { path = tostring(k), message = "unknown option (ignored)" }
        elseif type(data[k]) ~= "table" then
            errors[#errors + 1] = { path = tostring(k), message = "expected a table of options, e.g. `" .. tostring(k) .. " = { ... }` (got " .. type(data[k]) .. ")" }
        end
    end
    for _, section in ipairs(TOP_LEVEL_ORDER) do
        local spec_section = M.SPEC[section]
        local raw_section = data[section]
        cfg[section] = {}
        if raw_section ~= nil and type(raw_section) ~= "table" then
            -- already reported above; fill defaults
            raw_section = nil
        end
        if type(raw_section) == "table" then
            for k in pairs(raw_section) do
                if not spec_section[k] then
                    warnings[#warnings + 1] = { path = section .. "." .. tostring(k), message = "unknown option (ignored)" }
                end
            end
        end
        for _, field in ipairs((function()
            local keys = {}
            for k in pairs(spec_section) do keys[#keys + 1] = k end
            table.sort(keys)
            return keys
        end)()) do
            local fspec = spec_section[field]
            local fpath = section .. "." .. field
            local raw_val = raw_section and raw_section[field] or nil
            if raw_val == nil then
                cfg[section][field] = fspec.default
            else
                local v = check_field(fpath, fspec, raw_val, errors)
                cfg[section][field] = v ~= nil and v or fspec.default
            end
        end
    end
    -- Cross-field checks.
    if cfg.wallpaper.shortcut ~= "" then
        local sc = hypr.parse_shortcut(cfg.wallpaper.shortcut)
        if not sc.valid then
            errors[#errors + 1] = { path = "wallpaper.shortcut", message = sc.error .. " (got " .. fmt_value(cfg.wallpaper.shortcut) .. ")" }
        else
            cfg.wallpaper.shortcut = sc.normalized
        end
    end
    if cfg.animations.duration then
        cfg.animations.duration = math.floor(cfg.animations.duration + 0.5)
    end
    res.cfg = cfg
    res.ok = #errors == 0
    return res
end

local function runtime_round(cfg)
    -- Normalize numbers for QML (keep semantic clarity).
    for _, sec in ipairs({ "thickness", "margin", "radius", "icon_size" }) do
        cfg.bar[sec] = math.floor(cfg.bar[sec] + 0.5)
    end
    cfg.volume.max = math.floor(cfg.volume.max + 0.5)
    cfg.volume.step = math.floor(cfg.volume.step + 0.5)
    cfg.brightness.step = math.floor(cfg.brightness.step + 0.5)
    return cfg
end

--- Build the runtime configuration table (does not write).
--- Returns { ok, runtime, errors, warnings, checks }.
function M.build_runtime(paths, opts)
    opts = opts or {}
    local val = M.validate(paths, opts)
    local result = { ok = false, errors = val.errors, warnings = val.warnings, runtime = nil, checks = nil }
    if not val.ok then return result end
    local cfg = runtime_round(val.cfg)
    local warnings = val.warnings

    -- Wallpaper folder check (needs_setup is driven by this).
    local dir = cfg.wallpaper.directory
    local dir_check = { ok = false, exists = false, readable = false, image_count = 0, path = dir }
    if dir ~= "" then
        dir_check = wallpaper.check_dir(dir, cfg.wallpaper.recursive)
        if not dir_check.ok then
            warnings[#warnings + 1] = { path = "wallpaper.directory", message = dir_check.error }
        end
    end

    -- Shortcut checks (format already validated; now check conflicts for the report).
    local shortcut_check = { valid = cfg.wallpaper.shortcut ~= "", normalized = cfg.wallpaper.shortcut, conflict = false }
    if cfg.wallpaper.shortcut ~= "" then
        local sc = hypr.check_shortcut(cfg.wallpaper.shortcut, { paths = paths, skip_conflict = opts.skip_conflict })
        shortcut_check = sc
        if sc.conflict then
            warnings[#warnings + 1] = { path = "wallpaper.shortcut",
                message = (sc.conflict_detail or "shortcut conflict") .. ". Run `shellctl check` or the setup wizard to pick another shortcut." }
            if sc.suggestions and #sc.suggestions > 0 then
                warnings[#warnings + 1] = { path = "wallpaper.shortcut", message = "suggested alternative: " .. sc.suggestions[1] }
            end
        end
    end

    local setup_reasons = {}
    if dir == "" then
        setup_reasons[#setup_reasons + 1] = "Wallpaper folder is not configured"
    elseif not dir_check.ok then
        setup_reasons[#setup_reasons + 1] = dir_check.error
    end
    if cfg.wallpaper.shortcut == "" then
        setup_reasons[#setup_reasons + 1] = "Wallpaper shortcut is not configured"
    end
    local needs_setup = #setup_reasons > 0

    local logout = hypr.detect_logout()

    local runtime = {
        version = M.VERSION or 1,
        generated_at = util.iso_now(),
        bar = cfg.bar,
        animations = cfg.animations,
        clock = cfg.clock,
        workspaces = cfg.workspaces,
        wallpaper = cfg.wallpaper,
        volume = cfg.volume,
        brightness = cfg.brightness,
        keyboard = cfg.keyboard,
        setup = {
            needs_setup = needs_setup,
            reasons = json.array(setup_reasons),
            directory_ok = dir_check.ok == true,
            image_count = dir_check.image_count or 0,
            shortcut_valid = shortcut_check.ok == true,
            shortcut_conflict = shortcut_check.conflict == true,
            shortcut_suggestions = json.array(shortcut_check.suggestions or {}),
        },
        session = {
            logout_argv = json.array(logout.argv),
            logout_kind = logout.kind,
            restart_argv = json.array({ "systemctl", "reboot" }),
            shutdown_argv = json.array({ "systemctl", "poweroff" }),
        },
        paths = {
            home = paths.home,
            root = paths.root,
            shellctl = paths.shellctl,
            config_lua = paths.config_lua,
            state_dir = paths.state_dir,
            cache_dir = paths.cache_dir,
            thumbs_dir = paths.thumbs_dir,
            wal_dir = paths.wal_dir,
            wal_colors = paths.wal_colors,
            wallpaper_json = paths.wallpaper_json,
            hyprland_lua = paths.hyprland_lua,
            hypr_bindings_lua = paths.hypr_bindings_lua,
        },
        warnings = json.array({}),
    }
    for _, w in ipairs(warnings) do
        runtime.warnings[#runtime.warnings + 1] = (w.path and (w.path .. ": ") or "") .. w.message
    end
    result.ok = true
    result.runtime = runtime
    result.checks = { dir = dir_check, shortcut = shortcut_check, needs_setup = needs_setup, logout = logout }
    return result
end

--- Write runtime.json atomically. Returns ok/err and the build result.
function M.write_runtime(paths, opts)
    local built = M.build_runtime(paths, opts)
    if not built.ok then return false, built end
    util.mkdir_p(paths.state_dir)
    local ok, err = util.write_atomic(paths.runtime_json, json.encode(built.runtime, true) .. "\n")
    if not ok then
        built.ok = false
        built.errors[#built.errors + 1] = { path = paths.runtime_json, message = "could not write runtime configuration: " .. tostring(err) }
        return false, built
    end
    return true, built
end

--- Human-readable diagnostics.
function M.format_diagnostics(errors, warnings)
    local lines = {}
    for _, e in ipairs(errors or {}) do
        lines[#lines + 1] = "  error:   " .. (e.path and (e.path .. ": ") or "") .. tostring(e.message)
    end
    for _, w in ipairs(warnings or {}) do
        lines[#lines + 1] = "  warning: " .. (w.path and (w.path .. ": ") or "") .. tostring(w.message)
    end
    return table.concat(lines, "\n")
end

return M
