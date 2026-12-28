-- Wallpaper discovery, thumbnail cache, awww + Pywal apply pipeline.

local util = require("util")
local json = require("json")

local M = {}

M.SUPPORTED_EXTS = { jpg = true, jpeg = true, png = true, webp = true }

function M.ext_of(path)
    local ext = tostring(path):match("%.([%w]+)$")
    return ext and ext:lower() or nil
end

function M.is_supported_image(path)
    local ext = M.ext_of(path)
    return ext ~= nil and M.SUPPORTED_EXTS[ext] == true
end

local function basename(path)
    return (tostring(path):gsub("/+$", ""):match("([^/]+)$")) or path
end

local function dirname(path)
    local d = tostring(path):match("^(.*)/[^/]+$")
    if not d or d == "" then return "/" end
    return d
end

M.basename = basename
M.dirname = dirname

local function find_expr()
    return "\\( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \\)"
end

--- Count supported images in a directory (recursive optional).
function M.count_images(dir, recursive)
    if not util.is_readable_dir(dir) then return 0 end
    local depth = recursive and "" or "-maxdepth 1 "
    local r = util.run_out("find " .. util.shq(dir) .. " " .. depth .. "-type f " .. find_expr() .. " -print")
    if not r.ok and r.output == "" then return 0 end
    local n = 0
    for line in r.output:gmatch("[^\n]+") do n = n + 1 end
    return n
end

--- Validate a wallpaper directory. Returns { ok, readable, exists, image_count, error }.
function M.check_dir(dir, recursive)
    local res = { ok = false, exists = false, readable = false, image_count = 0, path = dir }
    if type(dir) ~= "string" or util.trim(dir) == "" then
        res.error = "No wallpaper folder configured"
        return res
    end
    if not util.is_dir(dir) then
        res.error = "Folder does not exist: " .. dir
        return res
    end
    res.exists = true
    if not util.is_readable_dir(dir) then
        res.error = "Folder is not readable: " .. dir
        return res
    end
    res.readable = true
    res.image_count = M.count_images(dir, recursive)
    if res.image_count == 0 then
        res.error = "No supported images (JPG, PNG, WebP) found in " .. dir
        return res
    end
    res.ok = true
    return res
end

--- List supported images with metadata and a deterministic thumbnail filename.
--- Returns { ok, dir, recursive, images = {...}, truncated, error }.
function M.list_images(dir, recursive, limit)
    limit = limit or 5000
    local res = {
        ok = false, dir = dir, recursive = recursive == true,
        images = json.array({}), truncated = false, directories = json.array({}),
    }
    if not util.is_readable_dir(dir) then
        res.error = "Folder is missing or not readable: " .. tostring(dir)
        return res
    end
    local depth = recursive and "" or "-maxdepth 1 "
    local r = util.run_out("find " .. util.shq(dir) .. " " .. depth .. "-type f " .. find_expr() .. " -printf '%T@\\t%s\\t%p\\n'")
    local images = {}
    local truncated = false
    for line in r.output:gmatch("[^\n]+") do
        local mtime, size, path = line:match("^([^\t]+)\t([^\t]+)\t(.+)$")
        if path then
            if #images >= limit then
                truncated = true
                break
            end
            local mt = tonumber(mtime) or 0
            local sz = tonumber(size) or 0
            local key = path .. "|" .. tostring(math.floor(mt)) .. "|" .. tostring(sz)
            images[#images + 1] = {
                path = path,
                name = basename(path),
                dir = dirname(path),
                ext = M.ext_of(path) or "",
                mtime = math.floor(mt),
                size = sz,
                thumb = key, -- hashed by QML/caller when needed; kept compact
                key = key,
            }
        end
    end
    res.ok = true
    res.images = json.array(images)
    res.truncated = truncated
    return res
end

--- Return subdirectories for the graphical folder chooser.
function M.list_dirs(dir)
    local res = { ok = false, path = dir, parent = nil, dirs = json.array({}), image_count = 0, error = nil }
    if type(dir) ~= "string" or dir == "" then
        res.error = "No path given"
        return res
    end
    if not util.is_dir(dir) then
        res.error = "Folder does not exist: " .. dir
        return res
    end
    if not util.is_readable_dir(dir) then
        res.error = "Folder is not readable: " .. dir
        return res
    end
    local real = util.realpath(dir)
    res.path = real
    if real ~= "/" then res.parent = dirname(real) end
    local r = util.run_out("find " .. util.shq(real) .. " -mindepth 1 -maxdepth 1 -type d -printf '%f\\n'")
    local dirs = {}
    for name in r.output:gmatch("[^\n]+") do
        if not name:match("^%.") then dirs[#dirs + 1] = name end
    end
    table.sort(dirs, function(a, b) return a:lower() < b:lower() end)
    for _, name in ipairs(dirs) do
        local p = (real == "/" and "" or real) .. "/" .. name
        res.dirs[#res.dirs + 1] = { name = name, path = p }
    end
    res.image_count = M.count_images(real, true)
    res.ok = true
    return res
end

--- Compute or generate the cached thumbnail path for an image.
--- Returns { ok, path, cached, fallback, error }.
function M.thumbnail(path, paths, opts)
    opts = opts or {}
    local res = { ok = false, path = nil, cached = false, fallback = false }
    if not util.is_file(path) then
        res.error = "Image not found: " .. path
        return res
    end
    if not M.is_supported_image(path) then
        res.error = "Unsupported image type: " .. path
        return res
    end
    local real = util.realpath(path)
    local st = util.run_out("stat -c '%Y %s' -- " .. util.shq(real))
    if not st.ok then
        res.error = "Cannot stat image: " .. path
        return res
    end
    local mtime, size = util.trim(st.output):match("^(%d+)%s+(%d+)$")
    local key = real .. "|" .. tostring(mtime or "0") .. "|" .. tostring(size or "0")
    local thumb = paths.thumbs_dir .. "/" .. util.hash64(key) .. ".jpg"
    if util.file_exists(thumb) and (not opts.force) then
        local chk = util.run_out("test -s " .. util.shq(thumb))
        if chk.ok then
            res.ok = true; res.path = thumb; res.cached = true
            return res
        end
    end
    if not util.mkdir_p(paths.thumbs_dir) then
        res.ok = true; res.path = real; res.fallback = true
        return res
    end
    local tool = nil
    if util.run_out("command -v magick").ok then tool = "magick"
    elseif util.run_out("command -v convert").ok then tool = "convert" end
    if not tool then
        res.ok = true; res.path = real; res.fallback = true
        return res
    end
    local tmp = thumb .. ".tmp." .. tostring(os.time()) .. "." .. tostring(math.random(10000, 99999)) .. ".jpg"
    local cmd = tool .. " " .. util.shq(real .. "[0]")
        .. " -auto-orient -thumbnail '480x300^' -gravity center -extent 480x300 -quality 82 "
        .. util.shq("jpg:" .. tmp)
    local r = util.run_out(cmd)
    if r.ok and util.file_exists(tmp) then
        os.rename(tmp, thumb)
        res.ok = true; res.path = thumb
        return res
    end
    os.remove(tmp)
    -- Last resort: let QML display the original (Qt image plugins support jpg/png/webp).
    res.ok = true; res.path = real; res.fallback = true
    return res
end

-- Locking ------------------------------------------------------------------

local function read_lock_pid(lock_dir)
    local s = util.read_file(lock_dir .. "/pid")
    return s and tonumber(util.trim(s)) or nil
end

local function acquire_lock(paths, wait_seconds)
    util.mkdir_p(paths.state_dir)
    local deadline = os.time() + (wait_seconds or 0)
    while true do
        local r = util.run_out("mkdir " .. util.shq(paths.lock_dir))
        if r.ok then
            util.write_file(paths.lock_dir .. "/pid", tostring(os.time()) .. "\n")
            util.write_file(paths.lock_dir .. "/started", util.iso_now() .. "\n")
            return true
        end
        -- Stale lock? older than 120s or owning shellctl gone.
        local started = tonumber(util.trim(util.read_file(paths.lock_dir .. "/started") or ""))
        local age = started and (os.time() - started) or 999
        if age > 120 or age < -5 then
            util.run_out("rm -rf " .. util.shq(paths.lock_dir))
        elseif os.time() >= deadline then
            return false
        else
            util.sleep(0.1)
        end
    end
end

local function release_lock(paths)
    util.run_out("rm -rf " .. util.shq(paths.lock_dir))
end

-- Wallpaper backends --------------------------------------------------------

local function awww_query(paths)
    local r = util.run_argv_out({ "awww", "query" })
    return r.ok, r.output
end

--- Make sure awww-daemon is running. Returns true/false.
function M.ensure_awww_daemon()
    local ok = awww_query()
    if ok then return true end
    if not util.run_out("command -v awww-daemon").ok then return false end
    util.run("nohup awww-daemon >/dev/null 2>&1 </dev/null &")
    for _ = 1, 30 do
        util.sleep(0.1)
        if awww_query() then return true end
    end
    return false
end

--- Set wallpaper through awww. Returns { ok, error }.
function M.set_awww(path, opts)
    opts = opts or {}
    if not util.run_out("command -v awww").ok then
        return { ok = false, error = "awww is not installed" }
    end
    if not M.ensure_awww_daemon() then
        return { ok = false, error = "awww-daemon is not running and could not be started" }
    end
    local argv = {
        "awww", "img", path,
        "--resize", "crop",
        "--transition-type", opts.transition or "grow",
        "--transition-pos", "0.5,0.5",
        "--transition-duration", tostring(opts.duration or 1.1),
        "--transition-fps", "60",
        "--transition-bezier", "0.22,1,0.36,1",
    }
    local r = util.run_argv(argv)
    if not r.ok then
        return { ok = false, error = util.trim(r.output) ~= "" and util.trim(r.output) or "awww img failed" }
    end
    return { ok = true }
end

local function read_palette(paths)
    local raw = util.read_file(paths.wal_colors)
    if not raw or raw == "" then return nil end
    local ok, data = pcall(json.decode, raw)
    if not ok or type(data) ~= "table" then return nil end
    if type(data.special) ~= "table" or type(data.colors) ~= "table" then return nil end
    if not data.special.background or not data.special.foreground then return nil end
    return data
end

M.read_palette = read_palette

-- Reload Hyprland so window borders pick up the new Pywal colours.lua template.
-- Best-effort: harmless when hyprctl is unavailable or no Hyprland session runs.
function M.reload_hyprland()
    if not util.run_out("command -v hyprctl").ok then return false end
    local sig = os.getenv("HYPRLAND_INSTANCE_SIGNATURE")
    if not sig or sig == "" then return false end
    local r = util.run_argv_out({ "hyprctl", "reload" })
    return r.ok
end

--- Run Pywal without touching the wallpaper (-n). Returns { ok, error }.
function M.run_pywal(path, paths, opts)
    opts = opts or {}
    if not util.run_out("command -v wal").ok then
        return { ok = false, error = "pywal (wal) is not installed" }
    end
    util.mkdir_p(paths.wal_dir)
    local argv = { "wal", "-n", "-q", "-i", path }
    local r = util.run_argv(argv)
    if not r.ok then
        return { ok = false, error = util.trim(r.output) ~= "" and util.trim(r.output) or "wal failed" }
    end
    -- Pywal has exited (synchronous). Verify the palette was fully written:
    -- colors.json must exist, parse, and belong to the chosen wallpaper.
    local real = util.realpath(path)
    local deadline = os.time() + 4
    local last_err = nil
    while os.time() <= deadline do
        local pal = read_palette(paths)
        if pal then
            local pal_wall = tostring(pal.wallpaper or "")
            local wall_ok = pal_wall == "" or pal_wall == real or pal_wall == path
                or util.realpath(pal_wall) == real
            if wall_ok then
                return { ok = true, palette = pal }
            end
            last_err = "palette belongs to a different wallpaper (" .. pal_wall .. ")"
        else
            last_err = "colors.json is missing or incomplete"
        end
        util.sleep(0.1)
    end
    return { ok = false, error = "Pywal finished but the palette could not be verified (" .. tostring(last_err) .. ")" }
end

local function save_state(paths, image)
    local data = {
        version = 1,
        image = image,
        applied_at = util.iso_now(),
    }
    return util.write_atomic(paths.wallpaper_json, json.encode(data, true) .. "\n")
end

--- Read last wallpaper state.
function M.read_state(paths)
    local raw = util.read_file(paths.wallpaper_json)
    if not raw then return nil end
    local ok, data = pcall(json.decode, raw)
    if ok and type(data) == "table" and type(data.image) == "string" then return data end
    return nil
end

--- Full apply pipeline: awww -> pywal (-n) -> verify palette -> state -> IPC.
function M.apply(path, paths, opts)
    opts = opts or {}
    local res = { ok = false }
    if type(path) ~= "string" or util.trim(path) == "" then
        res.error = "No image path given"
        return res
    end
    local real = util.realpath(path)
    if not util.is_file(real) then
        res.error = "Image not found: " .. path
        return res
    end
    if not M.is_supported_image(real) then
        res.error = "Unsupported image format (use JPG, PNG or WebP): " .. real
        return res
    end
    if not opts.quiet then
        -- friendly progress goes to stderr in shellctl; nothing needed here
    end
    if not acquire_lock(paths, 5) then
        res.error = "Another wallpaper change is already in progress"
        return res
    end
    res.image = real
    local ok, err = pcall(function()
        -- 1. Set the wallpaper with awww.
        local aw = M.set_awww(real, { transition = opts.transition, duration = opts.duration })
        if not aw.ok then
            res.stage = "awww"
            res.error = aw.error
            return
        end
        res.awww = true
        -- 2. Run Pywal once, explicitly skipping wallpaper handling.
        local pal = M.run_pywal(real, paths)
        if not pal.ok then
            res.stage = "pywal"
            res.error = pal.error
            res.palette_ok = false
            -- The wallpaper is already on screen; remember it so restore stays consistent.
            save_state(paths, real)
            return
        end
        res.palette_ok = true
        res.palette = pal.palette
        -- 3. Persist selection.
        local sok, serr = save_state(paths, real)
        if not sok then
            res.stage = "state"
            res.error = "Wallpaper applied, but state could not be saved: " .. tostring(serr)
        end
        -- 4. Ask the running shell to re-read the palette live (optional).
        res.ipc = false
        if not opts.no_ipc then
            local ipc = util.run_argv_out({ "qs", "-c", "custom-bar", "ipc", "call", "shell", "refreshPalette" })
            res.ipc = ipc.ok
        end
        -- 5. Reload Hyprland so borders follow the new palette too.
        res.hyprland = M.reload_hyprland()
    end)
    release_lock(paths)
    if not ok then
        res.error = "Unexpected error: " .. tostring(err)
        return res
    end
    res.ok = res.awww == true and res.palette_ok == true and res.error == nil
    return res
end

--- Restore the last selected wallpaper (called at shell start).
function M.restore(paths, opts)
    opts = opts or {}
    local state = M.read_state(paths)
    local res = { ok = true, restored = false, already = false }
    if not state then
        res.ok = true; res.restored = false; res.reason = "no wallpaper saved yet"
        return res
    end
    local image = state.image
    if not util.is_file(image) then
        res.ok = false; res.error = "Last wallpaper no longer exists: " .. image
        return res
    end
    local real = util.realpath(image)
    local query_ok, query_out = awww_query()
    if query_ok and query_out:find(real, 1, true) then
        res.already = true
    else
        local aw = M.set_awww(real, { transition = "grow", duration = 0.8 })
        if not aw.ok then
            res.ok = false; res.error = aw.error
            return res
        end
        res.restored = true
    end
    -- If the palette cache disappeared, regenerate it (still without touching awww).
    if not read_palette(paths) then
        local pal = M.run_pywal(real, paths)
        if not pal.ok then
            res.ok = false
            res.error = "Wallpaper restored, but palette regeneration failed: " .. tostring(pal.error)
            return res
        end
        M.reload_hyprland()
        if not opts.no_ipc then
            util.run_argv_out({ "qs", "-c", "custom-bar", "ipc", "call", "shell", "refreshPalette" })
        end
    end
    return res
end

return M
