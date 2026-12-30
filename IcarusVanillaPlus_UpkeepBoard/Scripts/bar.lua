-- Tells the icon bar of Icarus Vanilla+ (IcarusVanillaPlus_ModBar), if that mod is there, that this
-- mod is running. This mod works the same without the bar.

local Bar = {}

-- "key;showing;count" is what older versions of the bar read. The newest one shows an icon for
-- each mod that has the text, whatever it says.
function Bar.start()
    pcall(function() ModRef:SetSharedVariable("IcarusVanillaPlus_UpkeepBoard.bar", ";0;0") end)
end

return Bar
