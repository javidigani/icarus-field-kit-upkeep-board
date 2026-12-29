-- Tells the icon bar of Icarus Vanilla+ (IcarusVanillaPlus_ModBar) about this mod, if that mod is
-- there: "key;showing;count". showing: 1 while the mod has something on the screen. count: goes up
-- each time it has done something. This mod works the same without the bar.

local Bar = {}

local NAME = "IcarusVanillaPlus_UpkeepBoard.bar"
local told, count = nil, 0

-- key: the key as text, or "" without one.
function Bar.tell(key, showing)
    local text = key .. ";" .. (showing and 1 or 0) .. ";" .. count
    if text == told then return end
    told = text
    pcall(function() ModRef:SetSharedVariable(NAME, text) end)
end

-- For a mod without a key: its icon lights up for a moment.
function Bar.did()
    count = count + 1
    Bar.tell("", false)
end

return Bar
