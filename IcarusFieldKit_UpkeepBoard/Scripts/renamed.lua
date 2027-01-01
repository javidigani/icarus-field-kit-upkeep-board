-- This mod's folder had other names before. If a folder with one of those is still there and turned
-- on, UE4SS loads both copies and everything would happen twice. No game calls here.

local Renamed = {}

local OLD = { "IcarusVanillaPlus_UpkeepBoard", "IcarusUpkeepBoard" }

local function read(name)
    local file = io.open(name, "rb")
    if not file then return nil end
    local text = file:read("a")
    file:close()
    return text
end

local function isOn(mods, old)
    if not read(mods .. old .. "/Scripts/main.lua") then return false end
    if read(mods .. old .. "/enabled.txt") then return true end
    for line in (read(mods .. "mods.txt") or ""):gmatch("[^\r\n]+") do
        if line:match("^%s*" .. old .. "%s*:%s*1") then return true end
    end
    return false
end

-- True when an older copy runs too. folder: the mod's own folder.
function Renamed.oldCopyIsOn(folder)
    local mods = folder:match("^(.*[/\\])[^/\\]+$") or ""
    for _, old in ipairs(OLD) do
        if isOn(mods, old) then
            Renamed.MESSAGE = "not started: the older copy of this mod, " .. old .. ", is still turned on. See Updating in the README."
            return true
        end
    end
    return false
end

return Renamed
