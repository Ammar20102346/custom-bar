-- Shared helpers for shellctl: paths, safe shell invocation, atomic writes.

local M = {}

M.PROJECT_ROOT = nil -- filled by shellctl.lua

--- POSIX single-quote escaping. Safe for arbitrary strings in sh -c.
function M.shq(s)
    s = tostring(s)
    return "'" .. s:gsub("'", "'\\''") .. "'"
end

function M.trim(s)
    return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

function M.home()
    local h = os.getenv("HOME")
    if not h or h == "" then h = "/" end
    return h
end

local function xdg_dir(env_name, fallback_suffix)
    local v = os.getenv(env_name)
    if v and v ~= "" then return v end
    return M.home() .. "/" .. fallback_suffix
end

function M.paths()
    local root = M.PROJECT_ROOT or "."
    local state = xdg_dir("XDG_STATE_HOME", ".local/state") .. "/custom-bar"
    local cache = xdg_dir("XDG_CACHE_HOME", ".cache") .. "/custom-bar"
    local wal = xdg_dir("XDG_CACHE_HOME", ".cache") .. "/wal"
    local config_home = xdg_dir("XDG_CONFIG_HOME", ".config")
    local hypr_dir = config_home .. "/hypr"
    return {
        root = root,
        home = M.home(),
        config_lua = root .. "/config.lua",
        shellctl = root .. "/shellctl",
        runtime_json = state .. "/runtime.json",
        state_dir = state,
        wallpaper_json = state .. "/wallpaper.json",
        lock_dir = state .. "/wallpaper.lock",
        last_error = state .. "/last-error.txt",
        cache_dir = cache,
        thumbs_dir = cache .. "/thumbs",
        wal_dir = wal,
        wal_colors = wal .. "/colors.json",
        backups_dir = state .. "/backups",
        config_home = config_home,
        hypr_dir = hypr_dir,
        hyprland_lua = hypr_dir .. "/hyprland.lua",
        hypr_managed_dir = hypr_dir .. "/custom-bar",
        hypr_bindings_lua = hypr_dir .. "/custom-bar/bindings.lua",
    }
end

function M.timestamp()
    return os.date("%Y%m%d-%H%M%S")
end

function M.iso_now()
    return os.date("!%Y-%m-%dT%H:%M:%SZ")
end

--- Run a shell command (caller MUST have quoted any dynamic values).
--- Returns { ok, code, output } with stdout+stderr combined.
function M.run(cmd)
    local f = io.popen("{ " .. cmd .. "\n} 2>&1", "r")
    if not f then return { ok = false, code = -1, output = "failed to spawn shell" } end
    local out = f:read("*a") or ""
    local a, how, c = f:close()
    local code = 0
    if a == true then
        code = 0
    elseif how == "exit" then
        code = c or 1
    else
        code = -1
    end
    return { ok = code == 0, code = code, output = out }
end

--- Run a command capturing stdout only (stderr discarded).
function M.run_out(cmd)
    local f = io.popen("{ " .. cmd .. "\n} 2>/dev/null", "r")
    if not f then return { ok = false, code = -1, output = "" } end
    local out = f:read("*a") or ""
    local a, how, c = f:close()
    local code = 0
    if a == true then code = 0 elseif how == "exit" then code = c or 1 else code = -1 end
    return { ok = code == 0, code = code, output = out }
end

--- Run an argv-style command. Arguments are quoted safely.
function M.run_argv(argv)
    local parts = {}
    for i, a in ipairs(argv) do parts[i] = M.shq(a) end
    return M.run(table.concat(parts, " "))
end

function M.run_argv_out(argv)
    local parts = {}
    for i, a in ipairs(argv) do parts[i] = M.shq(a) end
    return M.run_out(table.concat(parts, " "))
end

function M.sleep(seconds)
    local ok = os.execute(string.format("sleep %s", tostring(seconds)))
    return ok
end

function M.mkdir_p(dir)
    if dir == nil or dir == "" then return false end
    local r = M.run_out("mkdir -p " .. M.shq(dir))
    return r.ok
end

function M.read_file(path)
    local f, err = io.open(path, "rb")
    if not f then return nil, err end
    local data = f:read("*a")
    f:close()
    return data
end

function M.write_file(path, data)
    local f, err = io.open(path, "wb")
    if not f then return false, err end
    local ok, werr = f:write(data)
    f:close()
    if not ok then return false, werr end
    return true
end

--- Write file atomically: temp file in same directory, then rename.
function M.write_atomic(path, data)
    local dir = path:match("^(.*)/[^/]+$") or "."
    local r = M.run_out("mkdir -p " .. M.shq(dir))
    if not r.ok then return false, "cannot create directory " .. dir end
    local tmp = path .. ".tmp." .. tostring(os.time()) .. "." .. tostring(math.random(100000, 999999))
    local ok, err = M.write_file(tmp, data)
    if not ok then return false, err end
    local rn, rerr = os.rename(tmp, path)
    if not rn then
        os.remove(tmp)
        return false, rerr
    end
    return true
end

function M.file_exists(path)
    local f = io.open(path, "rb")
    if not f then return false end
    f:close()
    return true
end

function M.is_dir(path)
    if path == nil or path == "" then return false end
    return M.run_out("test -d " .. M.shq(path)).ok
end

function M.is_readable_dir(path)
    if path == nil or path == "" then return false end
    return M.run_out("test -d " .. M.shq(path) .. " && test -r " .. M.shq(path) .. " && test -x " .. M.shq(path)).ok
end

function M.is_file(path)
    if path == nil or path == "" then return false end
    return M.run_out("test -f " .. M.shq(path)).ok
end

function M.realpath(path)
    local r = M.run_out("readlink -f -- " .. M.shq(path))
    if r.ok then
        local p = M.trim(r.output)
        if p ~= "" then return p end
    end
    return path
end

--- Copy a file to a unique backup path next to it. Returns backup path or nil, err.
function M.backup_file(path, suffix)
    if not M.is_file(path) then return nil, "file does not exist" end
    local stamp = M.timestamp()
    local base = path .. (suffix or ".bak") .. "-" .. stamp
    local candidate = base
    local n = 2
    while M.file_exists(candidate) do
        candidate = base .. "-" .. tostring(n)
        n = n + 1
    end
    local data, err = M.read_file(path)
    if not data then return nil, err end
    local ok, werr = M.write_file(candidate, data)
    if not ok then return nil, werr end
    return candidate
end

--- FNV-1a 64-bit hash rendered as 16 hex chars.
function M.hash64(str)
    local h = 0xcbf29ce484222325
    for i = 1, #str do
        h = h ~ str:byte(i)
        h = h * 0x100000001b3
    end
    return string.format("%016x", h)
end

function M.shell_quote_path_for_lua(s)
    return M.shq(s)
end

--- Check whether another process with the given pid is alive.
function M.pid_alive(pid)
    if not pid or tonumber(pid) == nil then return false end
    return M.run_out("kill -0 " .. tostring(math.floor(tonumber(pid))) .. " 2>/dev/null").ok
end

--- Escape a string for inclusion inside a double-quoted Lua string literal.
function M.lua_quote(s)
    return string.format("%q", tostring(s))
end

function M.human_size(bytes)
    bytes = tonumber(bytes) or 0
    if bytes >= 1048576 then return string.format("%.1f MB", bytes / 1048576) end
    if bytes >= 1024 then return string.format("%.1f KB", bytes / 1024) end
    return tostring(bytes) .. " B"
end

return M
