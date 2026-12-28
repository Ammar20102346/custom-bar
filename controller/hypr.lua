-- Hyprland integration helpers: shortcut parsing, conflict detection,
-- managed binding file + include, logout command detection.

local util = require("util")
local json = require("json")

local M = {}

local MOD_BITS = {
    SHIFT = 1,
    CTRL = 4,
    ALT = 8,
    MOD2 = 16,
    MOD3 = 32,
    SUPER = 64,
    MOD5 = 128,
}
local MOD_ORDER = { "SUPER", "CTRL", "ALT", "SHIFT", "MOD2", "MOD3", "MOD5" }

local MOD_ALIASES = {
    super = "SUPER", win = "SUPER", windows = "SUPER", meta = "SUPER", mod4 = "SUPER", cmd = "SUPER", command = "SUPER",
    shift = "SHIFT",
    ctrl = "CTRL", control = "CTRL", strg = "CTRL",
    alt = "ALT", option = "ALT", opt = "ALT",
    mod2 = "MOD2", mod3 = "MOD3", mod5 = "MOD5",
}

-- Aliases are matched lowercase. Values are canonical Hyprland keysym names.
local KEY_ALIASES = {
    ["return"] = "Return", ["enter"] = "Return",
    ["esc"] = "Escape", ["escape"] = "Escape",
    ["space"] = "space", ["spacebar"] = "space",
    ["tab"] = "Tab",
    ["backspace"] = "BackSpace", ["back_space"] = "BackSpace",
    ["delete"] = "Delete", ["del"] = "Delete",
    ["insert"] = "Insert", ["ins"] = "Insert",
    ["home"] = "Home", ["end"] = "End",
    ["pageup"] = "Page_Up", ["page_up"] = "Page_Up", ["pgup"] = "Page_Up",
    ["pagedown"] = "Page_Down", ["page_down"] = "Page_Down", ["pgdown"] = "Page_Down",
    ["left"] = "left", ["right"] = "right", ["up"] = "up", ["down"] = "down",
    ["print"] = "Print", ["printscreen"] = "Print", ["print_screen"] = "Print",
    ["minus"] = "minus", ["equal"] = "equal", ["comma"] = "comma", ["period"] = "period",
    ["slash"] = "slash", ["backslash"] = "backslash", ["semicolon"] = "semicolon",
    ["apostrophe"] = "apostrophe", ["grave"] = "grave",
    ["bracketleft"] = "bracketleft", ["bracketright"] = "bracketright",
    ["menu"] = "Menu", ["pause"] = "Pause", ["scroll_lock"] = "Scroll_Lock", ["scrolllock"] = "Scroll_Lock",
    ["caps_lock"] = "Caps_Lock", ["capslock"] = "Caps_Lock", ["num_lock"] = "Num_Lock", ["numlock"] = "Num_Lock",
}

local MOD_SET = {}
for _, m in ipairs(MOD_ORDER) do MOD_SET[m] = true end

--- Normalize a single key token. Returns canonical name or nil.
function M.normalize_key(raw)
    local k = util.trim(raw)
    if k == "" then return nil end
    local lower = k:lower()
    if KEY_ALIASES[lower] then return KEY_ALIASES[lower] end
    if #k == 1 and k:match("[%w]") then
        if k:match("%a") then return k:upper() end
        return k
    end
    local fn = lower:match("^f(%d+)$")
    if fn then
        local n = tonumber(fn)
        if n and n >= 1 and n <= 24 then return "F" .. tostring(n) end
        return nil
    end
    if k:match("^XF86[%w_]+$") then return k end
    -- Pass through already-canonical keysym-looking names (e.g. Page_Up, Caps_Lock)
    if k:match("^[%a][%w_]*$") and #k > 1 then
        local canon = KEY_ALIASES[lower]
        if canon then return canon end
        -- Unknown multi-letter names are rejected to keep the managed Lua clean.
        return nil
    end
    return nil
end

--- Parse a shortcut like "SUPER + ALT + W". Returns a table with ok/error.
function M.parse_shortcut(raw)
    local res = { valid = false, raw = raw, mods = {}, modmask = 0, key = nil }
    if type(raw) ~= "string" or util.trim(raw) == "" then
        res.error = "Shortcut is empty"
        return res
    end
    local tokens = {}
    for part in (raw .. "+"):gmatch("(.-)%+") do
        local t = util.trim(part)
        if t ~= "" then tokens[#tokens + 1] = t end
    end
    if #tokens == 0 then
        res.error = "Shortcut is empty"
        return res
    end
    local seen_mods = {}
    local key_token = nil
    for i, t in ipairs(tokens) do
        local mod = MOD_ALIASES[t:lower()]
        if mod then
            if i == #tokens then
                -- trailing token is a modifier: no real key
                key_token = nil
            else
                if seen_mods[mod] then
                    res.error = "Modifier " .. mod .. " is listed more than once"
                    return res
                end
                seen_mods[mod] = true
                res.mods[mod] = true
            end
        else
            if key_token ~= nil then
                res.error = "Shortcut must contain exactly one non-modifier key (found '" .. key_token .. "' and '" .. t .. "')"
                return res
            end
            if i ~= #tokens then
                if M.normalize_key(t) then
                    res.error = "Key '" .. t .. "' must be the last part of the shortcut"
                else
                    res.error = "Unknown modifier '" .. t .. "' (use SUPER, CTRL, ALT, SHIFT)"
                end
                return res
            end
            key_token = t
        end
    end
    if not key_token then
        res.error = "Shortcut needs a key in addition to modifiers"
        return res
    end
    local key = M.normalize_key(key_token)
    if not key then
        res.error = "Unsupported key '" .. key_token .. "'"
        return res
    end
    res.key = key
    local modmask = 0
    for _, m in ipairs(MOD_ORDER) do
        if seen_mods[m] then modmask = modmask + MOD_BITS[m] end
    end
    res.modmask = modmask
    if not (seen_mods.SUPER or seen_mods.CTRL or seen_mods.ALT) then
        res.error = "Add at least one primary modifier (SUPER, CTRL or ALT)"
        return res
    end
    local parts = {}
    for _, m in ipairs(MOD_ORDER) do
        if seen_mods[m] then parts[#parts + 1] = m end
    end
    parts[#parts + 1] = key
    res.normalized = table.concat(parts, " + ")
    res.valid = true
    return res
end

--- Read active Hyprland binds. Returns list or nil, error.
function M.read_binds()
    local r = util.run_out("hyprctl binds -j")
    if not r.ok then
        return nil, "could not query Hyprland bindings (is Hyprland running?)"
    end
    local binds, err = json.decode(r.output)
    if type(binds) ~= "table" then
        return nil, "unexpected output from hyprctl binds -j" .. (err and (": " .. err) or "")
    end
    return binds, nil
end

local MANAGED_MARKER = "custom%-bar%-shortcut:"

--- Shortcut currently written in the managed binding file, normalized.
function M.managed_shortcut(paths)
    local content = util.read_file(paths.hypr_bindings_lua)
    if not content then return nil end
    local line = content:match("%-%- " .. MANAGED_MARKER .. " ([^\r\n]+)")
    if not line then return nil end
    local parsed = M.parse_shortcut(line)
    if parsed.valid then return parsed.normalized end
    return nil
end

local function bind_matches(bind, parsed)
    if type(bind) ~= "table" then return false end
    if bind.catch_all or bind.mouse then return false end
    if bind.submap and bind.submap ~= "" then return false end
    local key = tostring(bind.key or "")
    if key == "" then return false end
    if key:lower() ~= tostring(parsed.key):lower() then return false end
    local mask = tonumber(bind.modmask) or 0
    -- Ignore Caps Lock bit (0x02); compare remaining modifier bits exactly.
    if (mask & 0x02) ~= 0 then return false end
    if (mask & 0xFD) ~= (parsed.modmask & 0xFD) then return false end
    return true
end

--- Find conflicts for a parsed shortcut. Returns list of binds + whether ignored.
function M.find_conflicts(parsed, binds, opts)
    opts = opts or {}
    local matches = {}
    for _, b in ipairs(binds or {}) do
        if bind_matches(b, parsed) then matches[#matches + 1] = b end
    end
    if opts.ignore_managed and opts.managed_shortcut == parsed.normalized and #matches == 1 then
        -- The single binding is our own managed binding.
        return {}, true
    end
    return matches, false
end

local function describe_bind(b)
    local mods = {}
    local m = tonumber(b.modmask) or 0
    if m & 64 ~= 0 then mods[#mods + 1] = "SUPER" end
    if m & 4 ~= 0 then mods[#mods + 1] = "CTRL" end
    if m & 8 ~= 0 then mods[#mods + 1] = "ALT" end
    if m & 1 ~= 0 then mods[#mods + 1] = "SHIFT" end
    mods[#mods + 1] = tostring(b.key or "?")
    local disp = tostring(b.dispatcher or ""):gsub("^HL%.Dispatcher%((.*)%)$", "%1")
    local desc = (b.description and b.description ~= "") and (" — " .. b.description) or ""
    local arg = (b.arg and tostring(b.arg) ~= "") and (" " .. tostring(b.arg)) or ""
    return table.concat(mods, " + ") .. " (" .. disp .. arg .. ")" .. desc
end

--- Check shortcut validity + conflicts + suggestions. Never throws.
function M.check_shortcut(raw, opts)
    opts = opts or {}
    local paths = opts.paths or util.paths()
    local parsed = M.parse_shortcut(raw)
    local result = {
        ok = false,
        input = raw,
        normalized = parsed.normalized,
        error = parsed.error,
        conflict = false,
        conflict_detail = nil,
        suggestions = json.array({}),
        managed = false,
        checked_binds = false,
    }
    if not parsed.valid then return result end
    result.ok = true
    if opts.skip_conflict then
        result.suggestions = json.array({})
        return result
    end
    local binds, err = M.read_binds()
    if not binds then
        result.bind_check_error = err
        return result
    end
    result.checked_binds = true
    local managed = M.managed_shortcut(paths)
    local matches, was_managed = M.find_conflicts(parsed, binds, { ignore_managed = true, managed_shortcut = managed })
    if #matches > 0 then
        local primary = matches[1]
        result.ok = false
        result.conflict = true
        result.conflict_detail =
            string.format("Already bound to %s", tostring(primary.dispatcher or "a dispatcher"))
            .. (primary.arg and tostring(primary.arg) ~= "" and (" [" .. tostring(primary.arg) .. "]") or "")
            .. (primary.description and primary.description ~= "" and (" — " .. primary.description) or "")
            .. (primary.has_description == false and (primary.dispatcher and tostring(primary.dispatcher):find("exec_cmd", 1, true)) and
                " (an exec command already uses this shortcut)" or "")
        -- Suggest alternatives: add modifiers, then try swapping/adding more.
        local candidates = {}
        local base_mods = {}
        for _, m in ipairs(MOD_ORDER) do
            if parsed.mods[m] then base_mods[m] = true end
        end
        local function try(mods, key)
            local parts = {}
            local mm = 0
            for _, m in ipairs(MOD_ORDER) do
                if mods[m] then parts[#parts + 1] = m; mm = mm + MOD_BITS[m] end
            end
            parts[#parts + 1] = key
            return { normalized = table.concat(parts, " + "), modmask = mm, key = key }
        end
        local tries = {}
        local add_order = { "ALT", "SHIFT", "CTRL" }
        for _, add in ipairs(add_order) do
            if not base_mods[add] then
                local m = {}
                for k, v in pairs(base_mods) do m[k] = v end
                m[add] = true
                tries[#tries + 1] = try(m, parsed.key)
            end
        end
        if not base_mods.ALT and not base_mods.SHIFT then
            local m = {}
            for k, v in pairs(base_mods) do m[k] = v end
            m.ALT = true; m.SHIFT = true
            tries[#tries + 1] = try(m, parsed.key)
        end
        if not base_mods.CTRL and not base_mods.ALT then
            local m = {}
            for k, v in pairs(base_mods) do m[k] = v end
            m.CTRL = true; m.ALT = true
            tries[#tries + 1] = try(m, parsed.key)
        end
        for _, cand in ipairs(tries) do
            local cm = M.find_conflicts(cand, binds, { ignore_managed = true, managed_shortcut = managed })
            if #cm == 0 then
                local dup = false
                for _, s in ipairs(result.suggestions) do if s == cand.normalized then dup = true end end
                if not dup then result.suggestions[#result.suggestions + 1] = cand.normalized end
                if #result.suggestions >= 3 then break end
            end
        end
        result.conflict_detail = string.format("%s is already bound to %s", parsed.normalized, describe_bind(primary))
    end
    result.managed = (managed ~= nil and managed == parsed.normalized)
    return result
end

-- Managed Hyprland include -------------------------------------------------

local INCLUDE_BEGIN = "-- >>> custom-bar managed include (do not edit) >>>"
local INCLUDE_END = "-- <<< custom-bar managed include <<<"

local function include_block(bindings_path)
    return INCLUDE_BEGIN .. "\n" ..
        "pcall(dofile, " .. util.lua_quote(bindings_path) .. ")\n" ..
        INCLUDE_END
end

--- Idempotently add/replace the managed include block in hyprland.lua.
--- opts.dry_run: compute result without writing.
function M.ensure_include(hyprland_path, bindings_path, opts)
    opts = opts or {}
    local res = { ok = false, changed = false, backup = nil }
    if not util.is_file(hyprland_path) then
        res.error = "Hyprland configuration not found at " .. hyprland_path
        return res
    end
    local content, rerr = util.read_file(hyprland_path)
    if not content then
        res.error = "Cannot read " .. hyprland_path .. ": " .. tostring(rerr)
        return res
    end
    local block = include_block(bindings_path)
    local bstart, bend = content:find(INCLUDE_BEGIN, 1, true), content:find(INCLUDE_END, 1, true)
    local new_content
    if bstart and bend then
        if bend < bstart then
            res.error = "Managed include markers are out of order in " .. hyprland_path .. "; please fix them manually."
            return res
        end
        local after = bend + #INCLUDE_END
        new_content = content:sub(1, bstart - 1) .. block .. content:sub(after)
    elseif bstart or bend then
        res.error = "Found only one custom-bar include marker in " .. hyprland_path .. "; please fix it manually."
        return res
    else
        local sep = ""
        if #content > 0 and content:sub(-1) ~= "\n" then sep = "\n\n" elseif content:sub(-2) ~= "\n\n" then sep = "\n" end
        new_content = content .. sep .. block .. "\n"
    end
    if new_content == content then
        res.ok = true
        res.changed = false
        return res
    end
    if opts.dry_run then
        res.ok = true
        res.changed = true
        return res
    end
    local backup, berr = util.backup_file(hyprland_path, ".bak-custom-bar")
    if not backup then
        res.error = "Could not back up " .. hyprland_path .. ": " .. tostring(berr)
        return res
    end
    -- Verify the modified content with Hyprland before committing when possible.
    local tmp = hyprland_path .. ".custom-bar-verify.tmp.lua"
    local ok, werr = util.write_file(tmp, new_content)
    if not ok then
        res.error = "Could not write temporary verification file: " .. tostring(werr)
        return res
    end
    local verify = { ok = true, output = "" }
    if util.run_out("command -v Hyprland").ok then
        verify = util.run_out("Hyprland --verify-config --config " .. util.shq(tmp))
    end
    os.remove(tmp)
    if not verify.ok then
        res.error = "Hyprland rejected the updated configuration; nothing was changed.\n" .. util.trim(verify.output)
        res.backup = backup
        return res
    end
    local wok, werr2 = util.write_atomic(hyprland_path, new_content)
    if not wok then
        res.error = "Could not write " .. hyprland_path .. ": " .. tostring(werr2)
        return res
    end
    res.ok = true
    res.changed = true
    res.backup = backup
    return res
end

--- Idempotently configure automatic startup for custom-bar in
--- ~/.config/hypr/hyprland.lua. If an active Caelestia autostart line exists
--- it is commented out, and a guarded managed block is appended unless a
--- custom-bar autostart call is already present.
--- opts.dry_run: compute result without writing.
local AUTOSTART_BEGIN = "-- >>> custom-bar autostart (managed) >>>"
local AUTOSTART_END = "-- <<< custom-bar autostart <<<"

local function autostart_block()
    return AUTOSTART_BEGIN .. "\n" ..
        "if hl and hl.on and hl.exec_cmd then\n" ..
        "    hl.on(\"hyprland.start\", function()\n" ..
        "        hl.exec_cmd(\"qs -c custom-bar -n -d\")\n" ..
        "    end)\n" ..
        "end\n" ..
        AUTOSTART_END
end

local function is_active_line(line)
    return line:match("^%s*%-%-") == nil
end

function M.ensure_autostart(hyprland_path, opts)
    opts = opts or {}
    local res = { ok = false, changed = false, disabled_caelestia = 0, already = false, backup = nil }
    if not util.is_file(hyprland_path) then
        res.error = "Hyprland configuration not found at " .. hyprland_path
        return res
    end
    local content, rerr = util.read_file(hyprland_path)
    if not content then
        res.error = "Cannot read " .. hyprland_path .. ": " .. tostring(rerr)
        return res
    end

    local lines = {}
    local has_custom = false
    local disabled = 0
    for line in (content .. "\n"):gmatch("(.-)\n") do
        local out_line = line
        local active = is_active_line(out_line)
        if active and out_line:find("qs %-c custom%-bar") then
            has_custom = true
        end
        if active and out_line:find("hl%.exec_cmd") and out_line:find("qs %-c caelestia") then
            out_line = out_line:gsub("^(%s*)", "%1-- [custom-bar] disabled Caelestia autostart: ")
            disabled = disabled + 1
        end
        lines[#lines + 1] = out_line
    end
    local updated = table.concat(lines, "\n")

    local bstart, bend = updated:find(AUTOSTART_BEGIN, 1, true), updated:find(AUTOSTART_END, 1, true)
    if bstart and bend then
        if bend < bstart then
            res.error = "Managed autostart markers are out of order in " .. hyprland_path .. "; please fix them manually."
            return res
        end
        local after = bend + #AUTOSTART_END
        updated = updated:sub(1, bstart - 1) .. autostart_block() .. updated:sub(after)
        has_custom = true
    elseif bstart or bend then
        res.error = "Found only one custom-bar autostart marker in " .. hyprland_path .. "; please fix it manually."
        return res
    elseif not has_custom then
        local sep = "\n"
        if #updated > 0 and updated:sub(-1) ~= "\n" then sep = "\n\n" end
        updated = updated .. sep .. autostart_block() .. "\n"
        has_custom = true
    end
    -- Normalise trailing newline added by line splitting only if we edited.
    if updated == content then
        res.ok = true
        res.already = has_custom
        return res
    end
    if updated:sub(-1) ~= "\n" then updated = updated .. "\n" end
    if updated == content then
        res.ok = true
        res.already = has_custom
        return res
    end
    res.disabled_caelestia = disabled
    if opts.dry_run then
        res.ok = true
        res.changed = true
        res.already = false
        return res
    end
    local backup, berr = util.backup_file(hyprland_path, ".bak-custom-bar")
    if not backup then
        res.error = "Could not back up " .. hyprland_path .. ": " .. tostring(berr)
        return res
    end
    local tmp = hyprland_path .. ".custom-bar-autostart-verify.tmp.lua"
    local wok, werr = util.write_file(tmp, updated)
    if not wok then
        res.error = "Could not write temporary verification file: " .. tostring(werr)
        return res
    end
    local verify = { ok = true, output = "" }
    if util.run_out("command -v Hyprland").ok then
        verify = util.run_out("Hyprland --verify-config --config " .. util.shq(tmp))
    end
    os.remove(tmp)
    if not verify.ok then
        res.error = "Hyprland rejected the updated configuration; nothing was changed.\n" .. util.trim(verify.output)
        res.backup = backup
        return res
    end
    local wok2, werr2 = util.write_atomic(hyprland_path, updated)
    if not wok2 then
        res.error = "Could not write " .. hyprland_path .. ": " .. tostring(werr2)
        return res
    end
    res.ok = true
    res.changed = true
    res.backup = backup
    res.already = false
    return res
end

--- Write the managed binding file. Returns { ok, changed, backup, error, shortcut }.
function M.write_binding_file(bindings_path, shortcut_normalized, shellctl_path, backup_dir)
    local res = { ok = false, changed = false }
    if not shortcut_normalized then
        res.error = "internal: missing shortcut"
        return res
    end
    local cmd = util.shq(shellctl_path) .. " toggle-wallpaper"
    local new_content = table.concat({
        "-- Managed by custom-bar. Do not edit by hand.",
        "-- Re-run `shellctl setup` (or the setup wizard) to change the wallpaper shortcut.",
        "-- custom-bar-shortcut: " .. shortcut_normalized,
        "",
        "if hl and hl.bind and hl.dsp and hl.dsp.exec_cmd then",
        "    hl.bind(" .. util.lua_quote(shortcut_normalized) .. ", hl.dsp.exec_cmd(" .. util.lua_quote(cmd) .. "), {",
        "        description = " .. util.lua_quote("custom-bar: open wallpaper selector") .. ",",
        "    })",
        "end",
        "",
        "-- Soft blur behind the translucent custom-bar card only (layer namespace: custom-bar).",
        "-- ignore_alpha skips the transparent padding and the soft gradient shadow;",
        "-- only pixels with alpha >= 0.25 (the card, opacity >= 0.3) are blurred.",
        "if hl and hl.layer_rule then",
        "    hl.layer_rule({",
        "        name = \"custom-bar-blur\",",
        "        match = { namespace = \"^custom-bar$\" },",
        "        blur = true,",
        "        ignore_alpha = 0.25,",
        "    })",
        "end",
        "",
    }, "\n")
    local old = util.read_file(bindings_path)
    if old == new_content then
        res.ok = true
        res.changed = false
        return res
    end
    if old then
        local backup
        if backup_dir then
            util.mkdir_p(backup_dir)
            local stamp = util.timestamp()
            backup = backup_dir .. "/bindings.lua." .. stamp .. ".bak"
            local n = 2
            while util.file_exists(backup) do backup = backup_dir .. "/bindings.lua." .. stamp .. "-" .. n .. ".bak"; n = n + 1 end
            if not util.write_file(backup, old) then backup = nil end
        else
            backup = util.backup_file(bindings_path, ".bak")
        end
        res.backup = backup
    end
    local ok, werr = util.write_atomic(bindings_path, new_content)
    if not ok then
        res.error = "Could not write " .. bindings_path .. ": " .. tostring(werr)
        return res
    end
    res.ok = true
    res.changed = true
    return res
end

--- Reload Hyprland configuration.
function M.reload()
    local r = util.run_argv_out({ "hyprctl", "reload" })
    return { ok = r.ok, output = util.trim(r.output) }
end

--- Detect the logout command appropriate for the installed Hyprland.
function M.detect_logout()
    local repl = util.run_argv_out({
        "hyprctl", "repl",
        "return (type(hl) == 'table' and hl.dsp and type(hl.dsp.exit) == 'function') and 'lua' or 'legacy'",
    })
    if repl.ok then
        local v = util.trim(repl.output)
        if v:match("lua$") or v == "lua" then
            return { argv = { "hyprctl", "dispatch", "hl.dsp.exit()" }, kind = "hyprland-lua" }
        end
    end
    if util.run_out("command -v hyprshutdown").ok then
        return { argv = { "hyprshutdown" }, kind = "hyprshutdown" }
    end
    return { argv = { "hyprctl", "dispatch", "exit" }, kind = "hyprland-legacy" }
end

return M
