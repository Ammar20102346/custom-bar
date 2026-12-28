-- Setup wizard persistence: safely update config.lua, write the managed
-- Hyprland binding file + include, verify, and reload.

local util = require("util")
local json = require("json")
local hypr = require("hypr")
local schema = require("schema")
local wallpaper = require("wallpaper")

local M = {}

local function count_char(line, ch)
    local n = 0
    local in_str, quote, escaped = false, nil, false
    local i = 1
    while i <= #line do
        local c = line:sub(i, i)
        if in_str then
            if escaped then
                escaped = false
            elseif c == "\\" then
                escaped = true
            elseif c == quote then
                in_str = false
            end
        else
            if c == '"' or c == "'" then
                in_str = true; quote = c
            elseif c == "-" and line:sub(i, i + 1) == "--" then
                break
            elseif c == ch then
                n = n + 1
            end
        end
        i = i + 1
    end
    return n
end

--- Replace the value portion of an option line, keeping indentation and trailing comment/comma.
local function replace_line_value(line, key, value)
    local prefix, rest = line:match("^(%s*" .. key .. "%s*=%s*)(.*)$")
    if not prefix then return nil end
    local tail = ""
    local first = rest:sub(1, 1)
    if first == '"' or first == "'" then
        local quote = first
        local i = 2
        local escaped = false
        local closed_at = nil
        while i <= #rest do
            local c = rest:sub(i, i)
            if escaped then
                escaped = false
            elseif c == "\\" then
                escaped = true
            elseif c == quote then
                closed_at = i
                break
            end
            i = i + 1
        end
        if not closed_at then return nil end
        tail = rest:sub(closed_at + 1)
    else
        -- Unquoted value (e.g. numeric): keep everything from the first comment onward.
        local comment_at = rest:find("%-%-")
        if comment_at then tail = rest:sub(comment_at) else tail = "" end
        if not tail:find(",", 1, true) and not tail:find("%-%-") then tail = "," .. tail end
    end
    if tail == "" then
        tail = ","
    elseif not tail:find(",", 1, true) and tail:find("%-%-") then
        tail = "," .. tail
    end
    return prefix .. util.lua_quote(value) .. tail
end

--- Edit the wallpaper.directory / wallpaper.shortcut values in config.lua.
--- Returns { ok, changed, backup, error }.
function M.edit_config(paths, values, opts)
    opts = opts or {}
    local res = { ok = false, changed = false }
    local content, rerr = util.read_file(paths.config_lua)
    if not content then
        res.error = "Cannot read config.lua: " .. tostring(rerr)
        return res
    end
    local ended_nl = content:sub(-1) == "\n"
    local lines = {}
    for line in (content .. "\n"):gmatch("([^\n]*)\n") do lines[#lines + 1] = line end
    if ended_nl and #lines > 0 and lines[#lines] == "" then table.remove(lines) end

    -- Locate the wallpaper block.
    local start_idx, end_idx = nil, nil
    for i, line in ipairs(lines) do
        if line:match("^%s*wallpaper%s*=%s*{") then
            start_idx = i
            break
        end
    end
    if not start_idx then
        res.error = "Could not find the `wallpaper = { ... }` block in config.lua"
        return res
    end
    local depth = 0
    for i = start_idx, #lines do
        local line = lines[i]
        local opens = count_char(line, "{")
        local closes = count_char(line, "}")
        if i == start_idx then
            -- Only count braces after the opening brace of the wallpaper table
            local inline_body = line:match("wallpaper%s*=%s*{(.*)$") or ""
            opens = count_char(inline_body, "{")
            closes = count_char(inline_body, "}")
            depth = 1 + opens - closes
        else
            depth = depth + opens - closes
        end
        if depth <= 0 then
            end_idx = i
            break
        end
    end
    if not end_idx then
        res.error = "The `wallpaper = { ... }` block in config.lua is not closed properly"
        return res
    end
    if end_idx == start_idx then
        res.error = "Put wallpaper options on separate lines in config.lua so the wizard can edit them (see the template)"
        return res
    end

    local changed_keys = {}
    for key, value in pairs(values) do
        local found = false
        for i = start_idx + 1, end_idx - 1 do
            if lines[i]:match("^%s*" .. key .. "%s*=") then
                local new_line = replace_line_value(lines[i], key, value)
                if not new_line then
                    res.error = "Could not parse the existing wallpaper." .. key .. " line in config.lua"
                    return res
                end
                if new_line ~= lines[i] then
                    lines[i] = new_line
                    changed_keys[#changed_keys + 1] = key
                end
                found = true
                break
            end
        end
        if not found then
            res.error = "Could not find `" .. key .. " = ...` inside the wallpaper block of config.lua. Add it manually or restore the template."
            return res
        end
    end

    if #changed_keys == 0 then
        res.ok = true
        res.changed = false
        return res
    end

    local new_content = table.concat(lines, "\n") .. "\n"
    -- Verify by compiling and evaluating before touching the real file.
    local tmp_check = paths.state_dir .. "/config.lua.verify." .. tostring(os.time()) .. ".lua"
    util.mkdir_p(paths.state_dir)
    local okw, werr = util.write_file(tmp_check, new_content)
    if not okw then
        res.error = "Could not write verification copy: " .. tostring(werr)
        return res
    end
    local chunk, lerr = loadfile(tmp_check)
    local verify_ok, verify_data = false, nil
    if chunk then
        local pok, pdata = pcall(chunk)
        if pok and type(pdata) == "table" and type(pdata.wallpaper) == "table" then
            verify_ok = true
            verify_data = pdata
            for key, value in pairs(values) do
                if verify_data.wallpaper[key] ~= value then verify_ok = false end
            end
        end
    end
    os.remove(tmp_check)
    if not verify_ok then
        res.error = "Refusing to save: the updated config.lua did not validate (" .. tostring(lerr or "values mismatch") .. ")"
        return res
    end

    if opts.dry_run then
        res.ok = true
        res.changed = true
        res.would_change = changed_keys
        return res
    end

    local backup, berr = util.backup_file(paths.config_lua, ".bak")
    if not backup then
        res.error = "Could not back up config.lua: " .. tostring(berr)
        return res
    end
    local wok, werr2 = util.write_atomic(paths.config_lua, new_content)
    if not wok then
        res.error = "Could not update config.lua: " .. tostring(werr2)
        return res
    end
    res.ok = true
    res.changed = true
    res.backup = backup
    res.changed_keys = changed_keys
    return res
end

local function restore_file(path, original_content)
    if original_content then
        util.write_atomic(path, original_content)
    end
end

--- Full wizard save.
--- args = { directory=..., shortcut=..., recursive=bool|nil }
--- opts = { no_reload=bool, skip_conflict=bool, dry_run=bool }
function M.save(args, paths, opts)
    opts = opts or {}
    local res = {
        ok = false,
        directory = args.directory,
        shortcut = args.shortcut,
        steps = {},
    }
    -- 1. Validate inputs.
    local recursive = args.recursive
    if recursive == nil then
        local v = schema.validate(paths, {})
        recursive = v.raw and type(v.raw.wallpaper) == "table" and v.raw.wallpaper.recursive
        if recursive == nil then recursive = true end
    end
    local dcheck = wallpaper.check_dir(args.directory, recursive)
    if not dcheck.ok then
        res.error = dcheck.error or "Invalid wallpaper folder"
        res.field = "directory"
        return res
    end
    if type(args.directory) ~= "string" or args.directory:find("[\n\r%z]") then
        res.error = "Folder path contains unsupported control characters"
        res.field = "directory"
        return res
    end
    local scheck = hypr.check_shortcut(args.shortcut, {
        paths = paths,
        skip_conflict = opts.skip_conflict == true,
    })
    if not scheck.ok then
        res.error = scheck.error or scheck.conflict_detail or "Invalid or conflicting shortcut"
        res.field = "shortcut"
        res.conflict = scheck.conflict == true
        res.suggestions = scheck.suggestions or json.array({})
        res.shortcut_check = scheck
        return res
    end
    local shortcut = scheck.normalized
    res.shortcut = shortcut

    -- 2. Pre-flight: Hyprland config must exist and be readable.
    if not util.is_file(paths.hyprland_lua) then
        res.error = "Hyprland configuration not found at " .. paths.hyprland_lua ..
            ". Save aborted; nothing was changed."
        res.field = "hyprland"
        return res
    end
    local inc_dry = hypr.ensure_include(paths.hyprland_lua, paths.hypr_bindings_lua, { dry_run = true })
    if not inc_dry.ok then
        res.error = inc_dry.error
        res.field = "hyprland"
        return res
    end

    -- 3. Dry-run config edit to ensure it is safely possible before writing anything.
    local edit_dry = M.edit_config(paths, { directory = args.directory, shortcut = shortcut }, { dry_run = true })
    if not edit_dry.ok then
        res.error = edit_dry.error
        res.field = "config"
        return res
    end
    if opts.dry_run then
        res.ok = true
        res.dry_run = true
        res.would = { edit_config = edit_dry.changed, include = inc_dry.changed }
        return res
    end

    -- 4. Apply. Keep originals for rollback.
    local orig_config = util.read_file(paths.config_lua)
    local orig_bindings = util.read_file(paths.hypr_bindings_lua)
    local orig_hypr = util.read_file(paths.hyprland_lua)
    local edit = M.edit_config(paths, { directory = args.directory, shortcut = shortcut })
    if not edit.ok then
        res.error = edit.error
        return res
    end
    res.config_backup = edit.backup
    local bind = hypr.write_binding_file(paths.hypr_bindings_lua, shortcut, paths.shellctl, paths.backups_dir)
    if not bind.ok then
        restore_file(paths.config_lua, orig_config)
        res.error = bind.error
        return res
    end
    res.bindings_backup = bind.backup
    local inc = hypr.ensure_include(paths.hyprland_lua, paths.hypr_bindings_lua)
    if not inc.ok then
        restore_file(paths.config_lua, orig_config)
        if orig_bindings then restore_file(paths.hypr_bindings_lua, orig_bindings) end
        res.error = inc.error
        res.hyprland_backup = inc.backup
        return res
    end
    res.hyprland_backup = inc.backup
    res.hyprland_changed = inc.changed == true
    res.bindings_changed = bind.changed == true
    res.config_changed = edit.changed == true

    -- 5. Rebuild runtime.json from the updated config.
    local built_ok, built = schema.write_runtime(paths)
    if not built_ok then
        restore_file(paths.config_lua, orig_config)
        if orig_bindings then restore_file(paths.hypr_bindings_lua, orig_bindings) end
        if inc.changed then restore_file(paths.hyprland_lua, orig_hypr) end
        schema.write_runtime(paths)
        res.error = "Updated settings did not validate: " .. schema.format_diagnostics(built.errors, {})
        res.errors = built.errors
        return res
    end
    res.runtime_ok = true

    -- 6. Reload Hyprland so the binding takes effect.
    if not opts.no_reload then
        local rel = hypr.reload()
        res.reloaded = rel.ok
        if not rel.ok then
            res.ok = true
            res.warning = "Settings saved, but `hyprctl reload` failed: " .. tostring(rel.output)
        end
    else
        res.reloaded = false
        res.reload_skipped = true
    end

    -- 7. Tell a running shell to re-read runtime.json immediately.
    if not opts.no_ipc then
        local ipc = util.run_argv_out({ "qs", "-c", "custom-bar", "ipc", "call", "shell", "reload" })
        res.shell_notified = ipc.ok
    end
    res.ok = true
    res.image_count = dcheck.image_count
    if not built.checks then res.needs_setup = true else res.needs_setup = built.checks.needs_setup end
    return res
end

return M
