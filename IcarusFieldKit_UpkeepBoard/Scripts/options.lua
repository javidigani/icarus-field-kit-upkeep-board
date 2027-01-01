-- The settings a player can change. They are kept in a text file beside the mod's folder,
-- directly in ue4ss\Mods, so updating the mod doesn't touch them. The file is made at the first
-- start. Settings that a new version adds are added to it. No game calls here.

local Options = { log = function(_) end }

local MOD = "IcarusFieldKit_UpkeepBoard"
local OLD_MODS = { "IcarusVanillaPlus_UpkeepBoard", "IcarusUpkeepBoard" }     -- the folder's names in earlier versions, the latest first

local HEAD = "# Settings for " .. MOD .. ". Change a value, save, then restart the game.\n"
    .. "# Delete this file to go back to the defaults. Updating the mod keeps it.\n"

-- A value written in the file, or nil when it doesn't fit the setting.
local function parse(text, default)
    if type(default) == "boolean" then return ({ ["true"] = true, ["false"] = false })[text:lower()] end
    if type(default) == "number" then return tonumber(text) end
    return text:match("^%w+$") and text:upper()
end

local current = nil     -- the file in use

-- Changes one setting in the file and leaves everything else in it as the player wrote it.
function Options.save(name, value)
    if not current then return end
    local file = io.open(current, "rb")
    local text = "\n" .. (file and file:read("a") or "")
    if file then file:close() end
    local changed, n = text:gsub("(\n[ \t]*" .. name .. "[ \t]*=[ \t]*)[^#%s]*", function(start) return start .. tostring(value) end)
    if n == 0 then changed = text:gsub("\n*$", "\n") .. name .. " = " .. tostring(value) .. "\n" end
    local out, err = io.open(current, "wb")
    if not out then return Options.log("could not save the settings: " .. tostring(err)) end
    out:write((changed:sub(2)))
    out:close()
end

local function exists(name)
    local file = io.open(name, "rb")
    if file then file:close() end
    return file ~= nil
end

-- folder: the mod's own folder. list: { name, default, comment } for each setting.
-- old: values from before this file existed, or nil. Returns the values by name, and
-- whether the file has them all.
function Options.load(folder, list, old)
    local mods = folder:match("^(.*[/\\])[^/\\]+$") or ""
    local path = mods .. MOD .. "_settings.txt"
    for _, old in ipairs(OLD_MODS) do
        local oldPath = mods .. old .. "_settings.txt"
        if not exists(path) and exists(oldPath) then
            local ok, err = os.rename(oldPath, path)
            Options.log(ok and "moved " .. oldPath .. " to " .. path or "could not move " .. oldPath .. ": " .. tostring(err))
            if not ok then path = oldPath end
        end
    end
    current = path
    local values, defaults, inFile = {}, {}, {}
    for _, o in ipairs(list) do
        defaults[o[1]] = o[2]
        local before = old and old[o[1]]
        if type(before) == type(o[2]) then values[o[1]] = before else values[o[1]] = o[2] end
    end

    local text = ""
    local file = io.open(path, "rb")
    if file then text = file:read("a"); file:close() end
    for line in text:gmatch("[^\r\n]+") do
        local name, value = line:match("^%s*([%w_]+)%s*=%s*([^#]-)%s*$")
        if not name then name, value = line:match("^%s*([%w_]+)%s*=%s*([^#]-)%s*#") end
        if name and defaults[name] ~= nil then
            inFile[name] = true
            local parsed = parse(value, defaults[name])
            if parsed == nil then
                values[name] = defaults[name]
                Options.log("can't use " .. name .. " = " .. value .. " in " .. path .. ", using " .. tostring(defaults[name]))
            else
                values[name] = parsed
            end
        end
    end

    local add = {}
    for _, o in ipairs(list) do
        if not inFile[o[1]] then add[#add + 1] = string.format("\n# %s\n%s = %s\n", o[3], o[1], tostring(values[o[1]])) end
    end
    if #add > 0 then
        local out, err = io.open(path, "ab")      -- only adds, so nothing a player wrote is lost
        if not out then Options.log("could not write the settings: " .. tostring(err)); return values, false end
        if text == "" then out:write(HEAD) elseif not text:find("\n$") then out:write("\n") end
        out:write(table.concat(add))
        out:close()
    end
    return values, true
end

return Options
