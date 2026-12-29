-- This mod's folder was called IcarusUpkeepBoard before. If that folder is still there and turned on,
-- UE4SS loads both copies and everything would happen twice. No game calls here.

local Renamed = {}

local OLD = "IcarusUpkeepBoard"

local function read(name)
    local file = io.open(name, "rb")
    if not file then return nil end
    local text = file:read("a")
    file:close()
    return text
end

-- True when the old copy runs too. folder: the mod's own folder.
function Renamed.oldCopyIsOn(folder)
    local mods = folder:match("^(.*[/\\])[^/\\]+$") or ""
    if not read(mods .. OLD .. "/Scripts/main.lua") then return false end
    if read(mods .. OLD .. "/enabled.txt") then return true end
    for line in (read(mods .. "mods.txt") or ""):gmatch("[^\r\n]+") do
        if line:match("^%s*" .. OLD .. "%s*:%s*1") then return true end
    end
    return false
end

Renamed.MESSAGE = "not started: the older copy of this mod, " .. OLD .. ", is still turned on. See Updating in the README."

return Renamed
