-- Minimal dependency-free JSON encoder/decoder for Lua 5.4+.
-- Used by shellctl to produce runtime.json and read state / hyprctl JSON.

local M = {}

local ARRAY_MT = { __jsonarray = true }

--- Mark a table as a JSON array (useful for empty arrays).
function M.array(t)
    return setmetatable(t or {}, ARRAY_MT)
end

local function escape_string(s)
    s = tostring(s)
    s = s:gsub('[%c"\\]', function(c)
        if c == '"' then return '\\"' end
        if c == '\\' then return '\\\\' end
        if c == '\b' then return '\\b' end
        if c == '\f' then return '\\f' end
        if c == '\n' then return '\\n' end
        if c == '\r' then return '\\r' end
        if c == '\t' then return '\\t' end
        return string.format('\\u%04x', c:byte())
    end)
    return '"' .. s .. '"'
end

local function is_array(t)
    local mt = getmetatable(t)
    if mt and mt.__jsonarray then return true end
    local n = 0
    for k in pairs(t) do
        if type(k) ~= "number" or k < 1 or k % 1 ~= 0 then return false end
        if k > n then n = k end
    end
    if n == 0 then return false end
    for i = 1, n do
        if t[i] == nil then return false end
    end
    return true
end

local function encode_number(v)
    if v ~= v or v == math.huge or v == -math.huge then return "null" end
    if math.type and math.type(v) == "integer" then
        return string.format("%d", v)
    end
    if v == math.floor(v) and math.abs(v) < 2^53 then
        return string.format("%d", math.floor(v))
    end
    local s = string.format("%.14g", v)
    return (s:gsub(",", "."))
end

local function encode_value(v, pretty, indent, seen)
    local tv = type(v)
    if v == nil then return "null" end
    if tv == "boolean" then return v and "true" or "false" end
    if tv == "number" then return encode_number(v) end
    if tv == "string" then return escape_string(v) end
    if tv ~= "table" then return escape_string(tostring(v)) end
    if seen[v] then return '"<cycle>"' end
    seen[v] = true
    local nl, pad, pad2 = "", "", ""
    local next_indent = indent
    if pretty then
        nl = "\n"
        next_indent = indent .. "  "
        pad = next_indent
        pad2 = indent
    end
    local out
    if is_array(v) then
        if #v == 0 then
            out = "[]"
        else
            local parts = {}
            for i = 1, #v do
                parts[i] = pad .. encode_value(v[i], pretty, next_indent, seen)
            end
            out = "[" .. nl .. table.concat(parts, "," .. nl) .. nl .. pad2 .. "]"
        end
    else
        local keys = {}
        for k in pairs(v) do
            if type(k) == "string" or type(k) == "number" then keys[#keys + 1] = k end
        end
        table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
        if #keys == 0 then
            out = "{}"
        else
            local parts = {}
            for i, k in ipairs(keys) do
                parts[i] = pad .. escape_string(k) .. (pretty and ": " or ":")
                    .. encode_value(v[k], pretty, next_indent, seen)
            end
            out = "{" .. nl .. table.concat(parts, "," .. nl) .. nl .. pad2 .. "}"
        end
    end
    seen[v] = nil
    return out
end

--- Encode a Lua value as JSON.
function M.encode(value, pretty)
    return encode_value(value, pretty == true, "", {})
end

-- Decoder ------------------------------------------------------------------

local function utf8_char(code)
    if code < 0x80 then
        return string.char(code)
    elseif code < 0x800 then
        return string.char(0xC0 | (code >> 6), 0x80 | (code & 0x3F))
    elseif code < 0x10000 then
        return string.char(0xE0 | (code >> 12), 0x80 | ((code >> 6) & 0x3F), 0x80 | (code & 0x3F))
    else
        return string.char(0xF0 | (code >> 18), 0x80 | ((code >> 12) & 0x3F),
            0x80 | ((code >> 6) & 0x3F), 0x80 | (code & 0x3F))
    end
end

local function decode_error(str, pos, msg)
    error({ json_error = true, message = string.format("%s at byte %d", msg, pos) }, 0)
end

local parse_value

local function skip_ws(str, pos)
    local _, e = str:find("^[ \t\r\n]*", pos)
    return (e or pos - 1) + 1
end

local function parse_string(str, pos)
    -- pos points at opening quote
    local i = pos + 1
    local out = {}
    while true do
        local c = str:sub(i, i)
        if c == "" then decode_error(str, i, "unterminated string") end
        if c == '"' then
            return table.concat(out), i + 1
        elseif c == "\\" then
            local esc = str:sub(i + 1, i + 1)
            local map = { ['"'] = '"', ['\\'] = '\\', ['/'] = '/', b = '\b', f = '\f', n = '\n', r = '\r', t = '\t' }
            if map[esc] then
                out[#out + 1] = map[esc]
                i = i + 2
            elseif esc == 'u' then
                local hex = str:sub(i + 2, i + 5)
                if not hex:match("^%x%x%x%x$") then decode_error(str, i, "invalid unicode escape") end
                local code = tonumber(hex, 16)
                i = i + 6
                -- surrogate pair
                if code >= 0xD800 and code <= 0xDBFF and str:sub(i, i + 1) == "\\u" then
                    local hex2 = str:sub(i + 2, i + 5)
                    if hex2:match("^%x%x%x%x$") then
                        local low = tonumber(hex2, 16)
                        if low >= 0xDC00 and low <= 0xDFFF then
                            code = 0x10000 + ((code - 0xD800) << 10) + (low - 0xDC00)
                            i = i + 6
                        end
                    end
                end
                out[#out + 1] = utf8_char(code)
            else
                decode_error(str, i, "invalid escape sequence")
            end
        else
            -- fast path: read a run of plain characters
            local j = str:find('["\\]', i)
            if not j then decode_error(str, i, "unterminated string") end
            out[#out + 1] = str:sub(i, j - 1)
            i = j
        end
    end
end

local function parse_number(str, pos)
    local s, e = str:find("^-?%d+%.?%d*[eE]?[+-]?%d*", pos)
    if not s then decode_error(str, pos, "invalid number") end
    local raw = str:sub(s, e)
    local num = tonumber(raw)
    if not num then decode_error(str, pos, "invalid number") end
    -- Keep integers as integers when possible
    if not raw:find("[%.eE]") then
        local iv = math.tointeger and math.tointeger(num)
        if iv then num = iv end
    end
    return num, e + 1
end

parse_value = function(str, pos)
    pos = skip_ws(str, pos)
    local c = str:sub(pos, pos)
    if c == "" then decode_error(str, pos, "unexpected end of input") end
    if c == '"' then
        return parse_string(str, pos)
    elseif c == '{' then
        local obj = {}
        pos = skip_ws(str, pos + 1)
        if str:sub(pos, pos) == '}' then return obj, pos + 1 end
        while true do
            pos = skip_ws(str, pos)
            if str:sub(pos, pos) ~= '"' then decode_error(str, pos, "expected string key") end
            local key
            key, pos = parse_string(str, pos)
            pos = skip_ws(str, pos)
            if str:sub(pos, pos) ~= ':' then decode_error(str, pos, "expected ':'") end
            local val
            val, pos = parse_value(str, pos + 1)
            obj[key] = val
            pos = skip_ws(str, pos)
            local d = str:sub(pos, pos)
            if d == ',' then
                pos = pos + 1
            elseif d == '}' then
                return obj, pos + 1
            else
                decode_error(str, pos, "expected ',' or '}'")
            end
        end
    elseif c == '[' then
        local arr = M.array({})
        pos = skip_ws(str, pos + 1)
        if str:sub(pos, pos) == ']' then return arr, pos + 1 end
        while true do
            local val
            val, pos = parse_value(str, pos)
            arr[#arr + 1] = val
            pos = skip_ws(str, pos)
            local d = str:sub(pos, pos)
            if d == ',' then
                pos = pos + 1
            elseif d == ']' then
                return arr, pos + 1
            else
                decode_error(str, pos, "expected ',' or ']'")
            end
        end
    elseif str:sub(pos, pos + 3) == "true" then
        return true, pos + 4
    elseif str:sub(pos, pos + 4) == "false" then
        return false, pos + 5
    elseif str:sub(pos, pos + 3) == "null" then
        return nil, pos + 4
    else
        return parse_number(str, pos)
    end
end

--- Decode a JSON string. Returns value or nil, error message.
function M.decode(str)
    if type(str) ~= "string" then return nil, "not a string" end
    local ok, val, pos = pcall(parse_value, str, 1)
    if not ok then
        if type(val) == "table" and val.json_error then return nil, val.message end
        return nil, tostring(val)
    end
    pos = skip_ws(str, pos)
    if pos <= #str then
        return nil, string.format("trailing garbage at byte %d", pos)
    end
    return val, nil
end

return M
