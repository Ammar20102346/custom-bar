#!/usr/bin/env lua
-- shellctl - Lua controller/CLI for the custom-bar Quickshell configuration.
-- Reads config.lua, validates it, generates runtime.json, and drives setup,
-- wallpaper/Pywal, and shell IPC operations.

local script_path = arg[0] or "shellctl.lua"
local function script_dir(p)
    local d = p:match("^(.*)/[^/]+$")
    return d or "."
end

package.path = script_dir(script_path) .. "/?.lua;" .. package.path

local util = require("util")
local json = require("json")
local schema = require("schema")
local hypr = require("hypr")
local wallpaper = require("wallpaper")
local setup = require("setup")

local root = script_dir(script_path):gsub("/controller$", "")
util.PROJECT_ROOT = root
local paths = util.paths()

local VERSION = "1.0.0"

-- Argument parsing ---------------------------------------------------------

local function parse_args(argv)
    local out = { _ = {} }
    local i = 1
    while i <= #argv do
        local a = argv[i]
        if a:match("^%-%-") then
            local k, v = a:match("^%-%-(.-)=(.*)$")
            if k then
                out[k] = v
            else
                k = a:sub(3)
                local nxt = argv[i + 1]
                if nxt ~= nil and not nxt:match("^%-%-") then
                    out[k] = nxt
                    i = i + 1
                else
                    out[k] = true
                end
            end
        else
            out._[#out._ + 1] = a
        end
        i = i + 1
    end
    return out
end

local function to_bool(v, default)
    if v == nil then return default end
    if type(v) == "boolean" then return v end
    local s = tostring(v):lower()
    if s == "true" or s == "1" or s == "yes" or s == "on" then return true end
    if s == "false" or s == "0" or s == "no" or s == "off" then return false end
    return nil
end

local function emit_json(tbl)
    print(json.encode(tbl, true))
end

local function die(msg, code)
    io.stderr:write(tostring(msg) .. "\n")
    os.exit(code or 1)
end

local function require_ok(cond, msg)
    if not cond then die(msg, 2) end
end

-- Shell IPC helpers ---------------------------------------------------------

local function ipc_call(target, fn, args)
    local argv = { "qs", "-c", "custom-bar", "ipc", "call", target, fn }
    for _, a in ipairs(args or {}) do argv[#argv + 1] = tostring(a) end
    local r = util.run_argv_out(argv)
    r.text = util.trim(r.output)
    return r
end

local function shell_alive()
    return ipc_call("shell", "ping").ok
end

local function notify_shell_reload()
    return ipc_call("shell", "reload").ok
end

local function start_shell(force_setup)
    local prefix = force_setup and "CUSTOM_BAR_FORCE_SETUP=1 " or ""
    -- `-n` guarantees a single instance; `-d` daemonizes quickshell.
    util.run(prefix .. "qs -c custom-bar -n -d >/dev/null 2>&1")
    for _ = 1, 50 do
        if shell_alive() then return true end
        util.sleep(0.1)
    end
    return shell_alive()
end

-- Report helpers ------------------------------------------------------------

local function record_error(text)
    util.mkdir_p(paths.state_dir)
    util.write_file(paths.last_error, text .. "\n")
end

local function print_validation(val, opts)
    opts = opts or {}
    if val.ok and opts.ok_label then
        print(opts.ok_label)
    end
    local diag = schema.format_diagnostics(val.errors, val.warnings)
    if diag ~= "" then
        if #val.errors > 0 then
            print(string.format("config.lua: %d error(s) found", #val.errors))
        else
            print("Warnings:")
        end
        print(diag)
    end
end

-- Commands ------------------------------------------------------------------

local commands = {}

commands["version"] = function(a)
    print("custom-bar shellctl " .. VERSION)
end

commands["help"] = function()
    print([[
custom-bar shellctl - Lua controller for the custom-bar Quickshell configuration

USAGE
  shellctl <command> [options]
  shellctl <command> --json

CONFIG
  check                         Validate config.lua and print diagnostics
  build [--quiet]               Validate and write runtime.json (atomic)
  reload [--hard]               Rebuild runtime.json; ask the running shell to apply it
                                (--hard asks Quickshell to reload its QML in-place)
  status                        Show config, shell, setup and wallpaper status

SHELL PROCESS
  start                         Start the single custom-bar Quickshell instance
  stop                          Stop only the custom-bar Quickshell instance

SETUP
  setup                         Open the setup wizard in the running shell (starts it if needed)
  setup-save --dir PATH --shortcut "SUPER + ALT + W" [--recursive true|false]
              [--no-reload] [--no-ipc] [--json]
                                Validate + persist wizard choices; update managed Hyprland binding
  autostart [--no-reload] [--json]
                                Start custom-bar on Hyprland login (hyprland.lua):
                                disables a Caelestia autostart line and adds a managed block
  shortcut-check "SUPER + ALT + W" [--json]
                                Validate a shortcut and check Hyprland bind conflicts
  check-dir PATH [--recursive true|false] [--json]
                                Validate a wallpaper folder
  dirs [PATH] [--json]          List subfolders (graphical folder chooser)

WALLPAPER / PYWAL
  images [PATH] [--recursive true|false] [--json]
                                List supported images (JPG, PNG, WebP)
  thumb PATH [--json]           Return (and cache) the thumbnail for an image
  wallpaper PATH [--json]       Apply wallpaper: awww + pywal -n + live palette refresh
  wallpaper-restore [--json]    Restore last selected wallpaper with awww
  toggle-wallpaper              Toggle the wallpaper selector via Quickshell IPC
  toggle-clipboard              Toggle the clipboard history popup (SUPER+X) via IPC
  prune-thumbs                  Delete cached thumbnails

EXAMPLES
  shellctl check
  shellctl reload
  shellctl wallpaper "/home/me/Pictures/wall.jpg"
  shellctl setup

runtime.json: ]] .. paths.runtime_json)
end

commands["check"] = function(a)
    local val = schema.validate(paths)
    if a.json then
        emit_json({ ok = val.ok, errors = val.errors, warnings = val.warnings, config = val.ok and val.cfg or nil })
        os.exit(val.ok and 0 or 1)
    end
    if not val.ok then
        record_error(schema.format_diagnostics(val.errors, val.warnings))
        print_validation(val)
        io.stderr:write("Config check failed. runtime.json was NOT changed.\n")
        os.exit(1)
    end
    print("config.lua: OK")
    local c = val.cfg
    print("  bar.position          = " .. c.bar.position)
    print("  bar.thickness         = " .. tostring(c.bar.thickness) .. "   bar.opacity = " .. tostring(c.bar.opacity))
    print("  animations            = " .. (c.animations.enabled and "on" or "off")
        .. "   duration = " .. tostring(c.animations.duration) .. " ms"
        .. "   reduced_motion = " .. tostring(c.animations.reduced_motion))
    print("  workspaces            = " .. (c.workspaces.show_numbers and "numbers" or "dots")
        .. (c.workspaces.scroll and ", scroll enabled" or ", scroll disabled"))
    print("  clock                 = " .. (c.clock.hour_12 and "12h" or "24h")
        .. ", hijri " .. (c.clock.hijri_enabled and "on" or "off")
        .. ", adjustment " .. string.format("%+d", c.clock.hijri_day_adjustment))
    local dcheck = { ok = false, image_count = 0, error = "not configured" }
    if c.wallpaper.directory ~= "" then dcheck = wallpaper.check_dir(c.wallpaper.directory, c.wallpaper.recursive) end
    if dcheck.ok then
        print(string.format("  wallpaper.directory   = %s (%d images)", c.wallpaper.directory, dcheck.image_count))
    elseif c.wallpaper.directory == "" then
        print("  wallpaper.directory   = (not configured - setup wizard will open)")
    else
        print("  wallpaper.directory   = " .. c.wallpaper.directory .. " (INVALID: " .. tostring(dcheck.error) .. ")")
    end
    if c.wallpaper.shortcut == "" then
        print("  wallpaper.shortcut    = (not configured - setup wizard will open)")
    else
        local sc = hypr.check_shortcut(c.wallpaper.shortcut, { paths = paths, skip_conflict = a["skip-conflict"] })
        if sc.ok then
            print("  wallpaper.shortcut    = " .. sc.normalized .. " (no conflicts)")
        elseif sc.conflict then
            print("  wallpaper.shortcut    = " .. tostring(sc.normalized) .. " (CONFLICT: " .. tostring(sc.conflict_detail or "already bound") .. ")")
            for i, s in ipairs(sc.suggestions or {}) do
                print("      suggestion " .. i .. ": " .. s)
            end
            val.warnings[#val.warnings + 1] = { path = "wallpaper.shortcut", message = "shortcut conflicts with an existing Hyprland binding" }
        else
            print("  wallpaper.shortcut    = " .. c.wallpaper.shortcut .. " (INVALID: " .. tostring(sc.error) .. ")")
        end
    end
    if #val.warnings > 0 then
        print("Warnings:")
        for _, w in ipairs(val.warnings) do
            print("  warning: " .. (w.path and (w.path .. ": ") or "") .. w.message)
        end
    end
    local needs_setup = (c.wallpaper.directory == "" or not dcheck.ok or c.wallpaper.shortcut == "")
    print(needs_setup and "Setup needed: yes (the setup wizard opens on first launch)" or "Setup needed: no")
end

commands["build"] = function(a)
    local quiet = a.quiet == true
    local ok, built = schema.write_runtime(paths, { skip_conflict = a["skip-conflict"] == true })
    if a.json then
        emit_json({ ok = ok, errors = built.errors, warnings = built.warnings, runtime = built.runtime })
        os.exit(ok and 0 or 1)
    end
    if not ok then
        local text = "config.lua: " .. #built.errors .. " error(s) found\n" .. schema.format_diagnostics(built.errors, built.warnings)
        record_error(text)
        if not quiet then
            io.stderr:write(text .. "\n")
            io.stderr:write("Build failed. Existing runtime.json was left untouched.\n")
        end
        os.exit(1)
    end
    if not quiet then
        print("runtime.json written: " .. paths.runtime_json)
        if #built.warnings > 0 then
            print("Warnings:")
            print(schema.format_diagnostics({}, built.warnings))
        end
    end
end

commands["reload"] = function(a)
    local ok, built = schema.write_runtime(paths, { skip_conflict = a["skip-conflict"] == true })
    if not ok then
        local text = schema.format_diagnostics(built.errors, built.warnings)
        record_error(text)
        if a.json then
            emit_json({ ok = false, errors = built.errors, warnings = built.warnings, shell = false })
        else
            io.stderr:write("config.lua: " .. #built.errors .. " error(s) found\n" .. text .. "\n")
            io.stderr:write("Reload aborted. The running shell was not touched.\n")
        end
        os.exit(1)
    end
    local alive = shell_alive()
    local mode = a.hard and "hardReload" or "reload"
    local ipc = { ok = false, text = "" }
    if alive then ipc = ipc_call("shell", mode) end
    if a.json then
        emit_json({ ok = true, runtime = true, shell_running = alive, shell_notified = ipc.ok, mode = mode, warnings = built.warnings })
        os.exit(0)
    end
    if #built.warnings > 0 then
        print("Warnings:")
        print(schema.format_diagnostics({}, built.warnings))
    end
    if not alive then
        print("runtime.json updated. The custom-bar shell is not running; it will use the new runtime on next start.")
    elseif ipc.ok then
        if a.hard then
            print("runtime.json updated and the running shell reloaded in-place (single instance preserved).")
        else
            print("runtime.json updated and applied live in the running shell.")
        end
    else
        print("runtime.json updated, but the running shell did not acknowledge the reload: " .. tostring(ipc.text))
        os.exit(1)
    end
end

commands["status"] = function(a)
    local val = schema.validate(paths)
    local alive = shell_alive()
    local wstate = wallpaper.read_state(paths)
    local pal = wallpaper.read_palette(paths)
    local runtime_ok = util.is_file(paths.runtime_json)
    local st = {
        version = VERSION,
        config_ok = val.ok,
        errors = val.errors,
        warnings = val.warnings,
        runtime_exists = runtime_ok,
        shell_running = alive,
        wallpaper = wstate,
        palette_ok = pal ~= nil,
        wal_colors = paths.wal_colors,
        hyprland_lua = paths.hyprland_lua,
        managed_binding = util.is_file(paths.hypr_bindings_lua),
    }
    if val.ok then
        local dcheck = { ok = false }
        if val.cfg.wallpaper.directory ~= "" then
            dcheck = wallpaper.check_dir(val.cfg.wallpaper.directory, val.cfg.wallpaper.recursive)
        end
        st.setup_needed = (not dcheck.ok) or val.cfg.wallpaper.shortcut == ""
        st.wallpaper_directory = val.cfg.wallpaper.directory
        st.wallpaper_image_count = dcheck.image_count or 0
        st.shortcut = val.cfg.wallpaper.shortcut
    end
    if a.json then emit_json(st); return end
    print("custom-bar shellctl " .. VERSION)
    print("  config.lua:        " .. (val.ok and "valid" or (#val.errors .. " error(s)")))
    print("  runtime.json:      " .. (runtime_ok and paths.runtime_json or "not built yet"))
    print("  shell instance:    " .. (alive and "running" or "not running"))
    if val.ok then
        print("  setup needed:      " .. (st.setup_needed and "yes" or "no"))
        print("  wallpaper folder:  " .. (st.wallpaper_directory == "" and "(not set)" or (st.wallpaper_directory .. " (" .. st.wallpaper_image_count .. " images)")))
        print("  wallpaper shortcut:" .. " " .. (st.shortcut == "" and "(not set)" or st.shortcut))
    end
    print("  last wallpaper:    " .. (wstate and wstate.image or "(none)"))
    print("  pywal palette:     " .. (pal and (paths.wal_colors .. " (ok)") or "(not found; using fallback palette)"))
    print("  managed binding:   " .. (st.managed_binding and paths.hypr_bindings_lua or "(not written yet)"))
end

commands["start"] = function(a)
    local ok, built = schema.write_runtime(paths)
    if not ok then
        die("config.lua has errors; fix them before starting:\n" .. schema.format_diagnostics(built.errors, built.warnings), 1)
    end
    if shell_alive() then
        if a.json then emit_json({ ok = true, already_running = true }) else print("custom-bar is already running (single instance).") end
        return
    end
    local started = start_shell(false)
    if a.json then
        emit_json({ ok = started, already_running = false })
        os.exit(started and 0 or 1)
    end
    if started then
        print("custom-bar started (single instance, config: custom-bar).")
    else
        die("Failed to start custom-bar. Run `qs -c custom-bar` in a terminal to see errors.", 1)
    end
end

commands["stop"] = function(a)
    local alive = shell_alive()
    if not alive then
        if a.json then emit_json({ ok = true, was_running = false }) else print("custom-bar is not running (other Quickshell configs were not touched).") end
        return
    end
    local r = util.run("qs kill -c custom-bar")
    util.sleep(0.2)
    local still = shell_alive()
    if a.json then
        emit_json({ ok = not still, was_running = true })
        os.exit(still and 1 or 0)
    end
    if still then
        die("custom-bar did not stop: " .. util.trim(r.output), 1)
    end
    print("custom-bar stopped (only the custom-bar Quickshell instance).")
end

commands["setup"] = function(a)
    local alive = shell_alive()
    if not alive then
        local started = start_shell(true)
        if not started then die("Could not start the shell to open the setup wizard.", 1) end
        util.sleep(0.2)
    end
    local ok = ipc_call("shell", "openSetup").ok
    if a.json then
        emit_json({ ok = ok, started = not alive })
        os.exit(ok and 0 or 1)
    end
    if ok then
        print("Setup wizard opened" .. (alive and " in the running shell." or " (shell was started)."))
    else
        die("Could not reach the shell IPC to open the setup wizard.", 1)
    end
end

commands["autostart"] = function(a)
    local res = hypr.ensure_autostart(paths.hyprland_lua, { dry_run = a["dry-run"] == true })
    if res.ok and res.changed and not a["no-reload"] and not a["dry-run"] then
        local rel = hypr.reload()
        res.reloaded = rel.ok
        if not rel.ok then res.warning = "Autostart saved, but `hyprctl reload` failed: " .. tostring(rel.output) end
    end
    if a.json then
        emit_json(res)
        os.exit(res.ok and 0 or 1)
    end
    if not res.ok then
        die(tostring(res.error or "Could not configure autostart"), 1)
    end
    if res.changed then
        if res.disabled_caelestia and res.disabled_caelestia > 0 then
            print("Disabled " .. tostring(res.disabled_caelestia) .. " Caelestia autostart line(s) in " .. paths.hyprland_lua)
        end
        print("Autostart configured: Hyprland will start `qs -c custom-bar -n -d` on login.")
        if res.backup then print("  backup: " .. tostring(res.backup)) end
        if res.reloaded then print("  hyprctl reload: ok") end
        if res.warning then print("  warning: " .. tostring(res.warning)) end
    else
        print("Autostart already configured in " .. paths.hyprland_lua .. " (`qs -c custom-bar -n -d`).")
    end
end

commands["setup-save"] = function(a)
    local dir = a.dir or a.directory
    local sc = a.shortcut
    require_ok(type(dir) == "string" and dir ~= "", "setup-save: --dir PATH is required")
    require_ok(type(sc) == "string" and sc ~= "", "setup-save: --shortcut KEY_COMBINATION is required")
    local recursive = nil
    if a.recursive ~= nil and a.recursive ~= true then
        recursive = to_bool(a.recursive, nil)
        require_ok(recursive ~= nil, "setup-save: --recursive expects true or false")
    end
    local res = setup.save({
        directory = dir,
        shortcut = sc,
        recursive = recursive,
    }, paths, {
        no_reload = a["no-reload"] == true,
        no_ipc = a["no-ipc"] == true,
        skip_conflict = a["skip-conflict"] == true,
        dry_run = a["dry-run"] == true,
    })
    if a.json then
        emit_json(res)
        os.exit(res.ok and 0 or 1)
    end
    if not res.ok then
        io.stderr:write("Setup could not be saved: " .. tostring(res.error) .. "\n")
        if res.suggestions and #res.suggestions > 0 then
            io.stderr:write("Suggested alternatives:\n")
            for _, s in ipairs(res.suggestions) do io.stderr:write("  - " .. s .. "\n") end
        end
        os.exit(1)
    end
    if res.dry_run then
        print("setup-save dry run: OK")
        return
    end
    print("Setup saved.")
    print("  wallpaper folder: " .. tostring(res.directory) .. " (" .. tostring(res.image_count) .. " images)")
    print("  shortcut:         " .. tostring(res.shortcut))
    print("  config.lua:       " .. (res.config_changed and ("updated; backup: " .. tostring(res.config_backup)) or "unchanged"))
    print("  binding file:     " .. (res.bindings_changed and "updated" or "unchanged") .. " (" .. paths.hypr_bindings_lua .. ")")
    print("  hyprland.lua:     " .. (res.hyprland_changed and ("managed include added; backup: " .. tostring(res.hyprland_backup)) or "already includes managed binding"))
    if res.reload_skipped then
        print("  hyprctl reload:   skipped")
    else
        print("  hyprctl reload:   " .. (res.reloaded and "ok" or "FAILED"))
    end
    if res.warning then print("Warning: " .. res.warning) end
end

commands["shortcut-check"] = function(a)
    local raw = a._[1] or a.shortcut
    require_ok(type(raw) == "string" and raw ~= "", "shortcut-check: provide a shortcut, e.g. \"SUPER + ALT + W\"")
    local res = hypr.check_shortcut(raw, { paths = paths, skip_conflict = a["skip-conflict"] == true })
    if a.json then
        emit_json(res)
    else
        if res.ok and res.conflict then
            print("Shortcut: " .. tostring(res.normalized))
            print("CONFLICT: " .. tostring(res.conflict_detail))
            for i, s in ipairs(res.suggestions or {}) do print("  suggestion " .. i .. ": " .. s) end
        elseif res.ok then
            print("Shortcut OK: " .. tostring(res.normalized) .. (res.bind_check_error and (" (warning: " .. res.bind_check_error .. ")") or " (no conflicts)"))
        else
            print("Shortcut INVALID: " .. tostring(res.error or res.conflict_detail))
        end
    end
    os.exit(res.ok and 0 or 1)
end

commands["check-dir"] = function(a)
    local dir = a._[1] or a.dir
    require_ok(type(dir) == "string" and dir ~= "", "check-dir: provide a folder path")
    local recursive = true
    if a.recursive ~= nil and a.recursive ~= true then
        local b = to_bool(a.recursive, nil)
        require_ok(b ~= nil, "check-dir: --recursive expects true or false")
        recursive = b
    end
    local res = wallpaper.check_dir(dir, recursive)
    if a.json then
        emit_json(res)
    else
        if res.ok then
            print(string.format("Folder OK: %s (%d supported images)", res.path, res.image_count))
        else
            print("Folder INVALID: " .. tostring(res.error))
        end
    end
    os.exit(res.ok and 0 or 1)
end

commands["dirs"] = function(a)
    local dir = a._[1] or a.dir or paths.home
    local res = wallpaper.list_dirs(dir)
    if a.json or true then
        emit_json(res)
    end
    os.exit(res.ok and 0 or 1)
end

commands["images"] = commands["wallpaper-list"] and nil or nil

local function cmd_images(a)
    local dir = a._[1] or a.dir or a._[1]
    if not dir or dir == "images" or dir == "wallpaper-list" then
        -- default to configured directory
        local val = schema.validate(paths)
        if val.ok then dir = val.cfg.wallpaper.directory end
    end
    require_ok(type(dir) == "string" and dir ~= "", "images: provide a folder path or configure wallpaper.directory")
    local recursive = true
    if a["no-recursive"] then
        recursive = false
    elseif a.recursive ~= nil and a.recursive ~= true then
        local b = to_bool(a.recursive, nil)
        require_ok(b ~= nil, "images: --recursive expects true or false")
        recursive = b
    end
    local res = wallpaper.list_images(dir, recursive, tonumber(a.limit) or 5000)
    if a.json then
        emit_json(res)
    else
        if not res.ok then
            io.stderr:write(tostring(res.error) .. "\n")
            os.exit(1)
        end
        for _, img in ipairs(res.images) do
            print(string.format("%s\t%d\t%s", img.ext, img.size, img.path))
        end
        io.stderr:write(string.format("%d image(s)%s\n", #res.images, res.truncated and " (truncated)" or ""))
    end
    os.exit(res.ok and 0 or 1)
end

commands["images"] = cmd_images
commands["wallpaper-list"] = cmd_images

commands["thumb"] = function(a)
    local img = a._[1] or a.path
    require_ok(type(img) == "string" and img ~= "", "thumb: provide an image path")
    local res = wallpaper.thumbnail(img, paths, { force = a.force == true })
    if a.json then
        emit_json(res)
    else
        if not res.ok then
            io.stderr:write(tostring(res.error) .. "\n")
            os.exit(1)
        end
        print(res.path)
    end
    os.exit(res.ok and 0 or 1)
end

commands["wallpaper"] = function(a)
    local img = a._[1]
    if img == "wallpaper" then img = nil end
    img = a.image or img
    require_ok(type(img) == "string" and img ~= "", "wallpaper: provide an image path, e.g. shellctl wallpaper /path/to/image.jpg")
    local res = wallpaper.apply(img, paths, {
        quiet = a.quiet == true,
        no_ipc = a["no-ipc"] == true,
        transition = a["transition-type"],
        duration = tonumber(a["transition-duration"]),
    })
    if a.json then
        emit_json(res)
        os.exit(res.ok and 0 or 1)
    end
    if res.ok then
        print("Wallpaper applied: " .. res.image)
        print("  awww:    ok (transition finished)")
        print("  pywal:   ok (wal -n, palette verified at " .. paths.wal_colors .. ")")
        print("  shell:   " .. (res.ipc and "palette refreshed live via IPC" or "IPC not needed (file watcher updates the shell)"))
        print("  hyprland:" .. (res.hyprland and " reloaded (window borders use the new palette)" or " not reloaded (no active Hyprland session)"))
    else
        io.stderr:write("Wallpaper failed" .. (res.stage and (" at " .. res.stage) or "") .. ": " .. tostring(res.error) .. "\n")
        if res.palette_ok == false and res.awww then
            io.stderr:write("The wallpaper itself was applied with awww; the palette could not be updated.\n")
        end
        os.exit(1)
    end
end

commands["wallpaper-restore"] = function(a)
    local res = wallpaper.restore(paths, { no_ipc = a["no-ipc"] == true })
    if a.json then
        emit_json(res)
        os.exit(res.ok and 0 or 1)
    end
    if res.ok then
        if res.already then print("Last wallpaper already active: " .. tostring((wallpaper.read_state(paths) or {}).image))
        elseif res.restored then print("Last wallpaper restored.")
        else print("Nothing to restore: " .. tostring(res.reason)) end
    else
        io.stderr:write("Restore failed: " .. tostring(res.error) .. "\n")
        os.exit(1)
    end
end

commands["toggle-wallpaper"] = function(a)
    local r = ipc_call("wallpaper", "toggle")
    if not r.ok then
        -- Shell not running: start it, then toggle the selector.
        if start_shell(false) then
            util.sleep(0.3)
            r = ipc_call("wallpaper", "toggle")
        end
    end
    if a.json then
        emit_json({ ok = r.ok, output = r.text })
        os.exit(r.ok and 0 or 1)
    end
    if r.ok then
        print("Wallpaper selector toggled.")
    else
        die("Could not open the wallpaper selector: " .. (r.text ~= "" and r.text or "shell is not running"), 1)
    end
end

commands["toggle-clipboard"] = function(a)
    local r = ipc_call("clipboard", "toggle")
    if not r.ok then
        if start_shell(false) then
            util.sleep(0.3)
            r = ipc_call("clipboard", "toggle")
        end
    end
    if a.json then
        emit_json({ ok = r.ok, output = r.text })
        os.exit(r.ok and 0 or 1)
    end
    if r.ok then
        print("Clipboard history toggled.")
    else
        die("Could not open the clipboard popup: " .. (r.text ~= "" and r.text or "shell is not running"), 1)
    end
end

commands["prune-thumbs"] = function(a)
    util.run_out("rm -rf " .. util.shq(paths.thumbs_dir))
    if a.json then emit_json({ ok = true }) else print("Thumbnail cache cleared: " .. paths.thumbs_dir) end
end

-- Dispatch ------------------------------------------------------------------

local argv = {}
for i = 1, #arg do argv[#argv + 1] = arg[i] end
if #argv == 0 then
    commands["help"]()
    os.exit(0)
end
local cmd = argv[1]
local rest = {}
for i = 2, #argv do rest[#rest + 1] = argv[i] end
local args = parse_args(rest)

local fn = commands[cmd]
if not fn then
    io.stderr:write("shellctl: unknown command '" .. tostring(cmd) .. "'\nTry `shellctl help`.\n")
    os.exit(2)
end
local ok, err = pcall(fn, args)
if not ok then
    io.stderr:write("shellctl: " .. tostring(err) .. "\n")
    os.exit(1)
end
