-- The menu of Icarus Field Kit: one key opens a wheel with everything the mods can show, and a
-- click shows or hides it. Each mod is one slice of the wheel. When it has more than one option,
-- they slide out as a second layer of smaller slices while the mouse points at the mod. Every mod that has something to show carries the same copy of this
-- file, wheel.lua and the menu folder, so each one works alone. With several of them, one mod
-- draws the wheel for all.
--
-- The mods only talk through shared variables of UE4SS, all of them short texts. They have the name
-- from before the mods were renamed, so that older and newer versions share one menu:
--   IcarusVanillaPlus_<Mod>.menu       what this mod adds to the wheel (see publish)
--   IcarusVanillaPlus_<Mod>.menu.pick  "number;id": the player chose this entry
--   IcarusVanillaPlus.menu             "1" while the wheel is open
--   IcarusVanillaPlus.window           "1" while a mod has a window of its own open

local Wheel = require("wheel")

local Menu = { log = function(_) end, key = "F2" }

local VERSION = 2       -- goes up when this file changes; the newest copy draws the wheel
local CLOSE_AFTER_CHOICE = true
local PREFIX = "IcarusVanillaPlus_"
local MODS = { "Minimap", "UpkeepBoard", "NetworkGraph", "CairnAtlas", "OrbitalNotepad" }  -- order in the wheel
local MOST, MOST_OPTIONS = 8, 6     -- mods that fit in the wheel, and options for one mod
local DEAD_ZONE = 60    -- this close to the middle, nothing is chosen
local RIM = 316         -- from here on, the mouse is in the second layer
local TICK_MS = 16

local FILE = "IcarusFieldKit_menu.txt"
local OLD_FILE = "IcarusVanillaPlus_menu.txt"   -- its name before; mods from then still read it, so it stays
local FILE_TEXT = "# The key that opens the menu of the Icarus Field Kit mods: F1-F12 or a letter.\n"
    .. "# Pick one the game doesn't use. F10 opens the console of UE4SS. Restart the game after a change.\n"
    .. "KEY = F2\n"

local function valid(o) return o ~= nil and o.IsValid ~= nil and o:IsValid() end

local function get(name)
    local ok, text = pcall(function() return ModRef:GetSharedVariable(name) end)
    return ok and type(text) == "string" and text or nil
end
local function set(name, text) pcall(function() ModRef:SetSharedVariable(name, text) end) end

-- True while the wheel is open. It shows the mouse cursor like the game's own menus do, but the
-- panels of the mods stay on the screen behind it.
function Menu.isOpen() return get("IcarusVanillaPlus.menu") == "1" end

-- For a mod with a window of its own, to call every frame: the menu key then belongs to that
-- window. It counts as open a moment longer, so that the key press that closes it does no more.
local WINDOW_SECONDS = 0.3
local windowUntil, windowTold = 0, nil
function Menu.setWindow(isOpen)
    local now = os.clock()
    if isOpen then windowUntil = now + WINDOW_SECONDS end
    local text = now < windowUntil and "1" or "0"
    if text ~= windowTold then windowTold = text; set("IcarusVanillaPlus.window", text) end
end

local function read(path)
    local file = io.open(path, "rb")
    if not file then return nil end
    local text = file:read("a")
    file:close()
    return text
end

-- The key is the same for all mods, so it is kept in one file in ue4ss\Mods.
-- Returns the key's name; the file is made if it isn't there.
function Menu.readKey(folder)
    local mods = folder:match("^(.*[/\\])[^/\\]+$") or ""
    local path = mods .. FILE
    local text = read(path)
    if not text then
        text = FILE_TEXT
        for line in (read(mods .. OLD_FILE) or ""):gmatch("[^\r\n]+") do
            local key = line:match("^%s*KEY%s*=%s*(%w+)")
            if key then text = FILE_TEXT:gsub("KEY = F2", "KEY = " .. key); break end
        end
        local file = io.open(path, "wb")
        if file then file:write(text); file:close() end
    end
    for line in text:gmatch("[^\r\n]+") do
        local key = line:match("^%s*KEY%s*=%s*(%w+)")
        if key then
            key = key:upper()
            if Key[key] then return key end
            Menu.log("can't use KEY = " .. key .. " in " .. path .. ", using F2")
        end
    end
    return "F2"
end

-- Which of n slices lies in this direction from the middle, or nil in the middle.
-- The first one is at the top, and they go clockwise.
function Menu.entryAt(x, y, n)
    if x * x + y * y < DEAD_ZONE * DEAD_ZONE then return nil end
    local turn = math.atan(x, -y) / (2 * math.pi)
    return math.floor(turn * n + 0.5) % n + 1
end

-- What the mouse points at: a slice, and one of its options when the mouse is further out.
-- open: the slice whose options are out now. They keep the mouse also where they reach over the
-- slices beside it.
function Menu.pointsAt(x, y, slices, open)
    local options = open and slices[open] and #slices[open].options or 0
    if options > 1 and x * x + y * y > RIM * RIM then
        local away = math.deg(math.atan(x, -y)) - (open - 1) / #slices * 360
        away = (away + 180) % 360 - 180
        local option = math.floor(away / Wheel.OPTION_ANGLE + options / 2) + 1
        if option >= 1 and option <= options then return open, option end
    end
    return Menu.entryAt(x, y, #slices), nil
end

local me = nil                  -- the options given to start
local told = nil

-- Tells the others what this mod adds. The first line has the version, and the name, picture and
-- lit picture of the mod's slice. Then one line for each entry: id, name, "toggle" or "open",
-- 1 or 0, picture, the picture while it is showing, and a short label for the second layer.
local function publish()
    local function picture(name) return me.folder .. "\\menu\\" .. name .. ".png" end
    local first = me.entries[1]
    local icon = me.icon or first.icon
    local lines = { table.concat({ VERSION, me.name or first.name, picture(icon), first.showing and picture(icon .. "-lit") or "" }, "\t") }
    for i, e in ipairs(me.entries) do
        lines[i + 1] = table.concat({ e.id, e.name, e.showing and "toggle" or "open",
            e.showing and e.showing() and "1" or "0", picture(e.icon),
            e.showing and picture(e.icon .. "-lit") or "", e.label or "" }, "\t")
    end
    local text = table.concat(lines, "\n")
    if text ~= told then
        told = text
        set(PREFIX .. me.mod .. ".menu", text)
    end
end

local function fields(line)
    local list = {}
    for field in (line .. "\t"):gmatch("([^\t]*)\t") do list[#list + 1] = field end
    return list
end

-- A slice is on while any of its options is.
local function slice(mod, name, icon, lit, options)
    local s = { mod = mod, name = name, icon = icon, lit = lit, options = options, on = false, toggles = false }
    local toggles = 0
    for _, o in ipairs(options) do
        s.on = s.on or o.on
        if not o.opens then toggles = toggles + 1 end
    end
    s.toggles = toggles > 0
    -- Without a label, the only option that can be shown says Show or Hide.
    for _, o in ipairs(options) do
        if not o.label and (o.opens or toggles > 1) then o.label = o.name end
    end
    return s
end

-- Everything in the wheel, and the mod that draws it.
local function collect()
    local slices, leader, newest = {}, nil, 0
    for _, mod in ipairs(MODS) do
        local text = get(PREFIX .. mod .. ".menu")
        local version = tonumber(text and text:match("^%d+"))
        if version then
            if version > newest then leader, newest = mod, version end
            local options = {}
            for line in text:gmatch("\n([^\n]+)") do
                local f = fields(line)
                if #f >= 6 and #options < MOST_OPTIONS then
                    options[#options + 1] = { mod = mod, id = f[1], name = f[2], opens = f[3] == "open", on = f[4] == "1",
                        icon = f[5], lit = f[6], label = f[7] ~= "" and f[7] or nil }
                end
            end
            local head, first = fields(text:match("^[^\n]*")), options[1]
            if first and #slices < MOST then
                -- Version 1 of this file had no name for the slice.
                slices[#slices + 1] = slice(mod, head[2] or (mod == "NetworkGraph" and "Network graph" or first.name),
                    head[3] or first.icon, head[4] or first.lit, options)
            end
        end
    end
    -- With one mod, its options are the big slices.
    if #slices == 1 and #slices[1].options > 1 then
        local only = slices[1]
        slices = {}
        for i, o in ipairs(only.options) do slices[i] = slice(o.mod, o.name, o.icon, o.lit, { o }) end
    end
    return slices, leader
end

-- What a click on the big slice does: hide what the mod shows, or else take its first option.
local function main(s)
    for _, o in ipairs(s.options) do
        if o.on then return o end
    end
    return s.options[1]
end

local function choose(e)
    local name = PREFIX .. e.mod .. ".menu.pick"
    local number = tonumber((get(name) or ""):match("^%d+")) or 0
    set(name, (number + 1) .. ";" .. e.id)
    Menu.log("chosen: " .. e.name)
end

-- What the player chose for this mod, in any mod's wheel.
local lastPick = nil
local function answer()
    local text = get(PREFIX .. me.mod .. ".menu.pick")
    if text == lastPick then return end
    lastPick = text
    local id = text and text:match("^%d+;(.+)$")
    for _, e in ipairs(me.entries) do
        if e.id == id then e.choose() end
    end
end

-- The engine object lives as long as the game, so it is safe to keep. Everything else is
-- looked up again on each use, because the game frees objects on its own.
local engine = nil
local function localController()
    if not valid(engine) then engine = FindFirstOf("GameEngine") end
    if not valid(engine) then return nil end
    local ok, pc = pcall(function() return engine.GameViewport.GameInstance.LocalPlayers[1].PlayerController end)
    return ok and valid(pc) and pc or nil
end

-- Set by the key binds, which run outside the game thread.
local pressed, escaped = false, false
local open = nil                -- { world, controller, at } while this mod has the wheel open

local function setOpen(state)
    open = state
    set("IcarusVanillaPlus.menu", state and "1" or "0")
end

local function close(pc)
    setOpen(nil)
    Wheel.hide()
    pc:PopUIInput()
end

local function tick()
    publish()
    answer()
    local key, esc = pressed, escaped
    pressed, escaped = false, false
    if not key and not open then return end

    local pc = localController()
    local w = pc and pc:GetWorld()
    local world = valid(w) and w:GetAddress() or nil
    -- A new world has already freed the old widgets, so they are only forgotten.
    if open and (not world or open.world ~= world or open.controller ~= pc:GetAddress()) then
        Wheel.forget()
        setOpen(nil)
        return
    end
    if not world then return end
    local playing = valid(pc.Pawn)

    if not open then
        if me.onKey and me.onKey() then return end
        if not playing or pc.bShowMouseCursor == true or get("IcarusVanillaPlus.window") == "1" then return end
        local slices, leader = collect()
        if leader ~= me.mod or #slices == 0 then return end
        if #slices == 1 then return choose(slices[1].options[1]) end
        Wheel.show(pc, world, slices, Menu.key)
        setOpen({ world = world, controller = pc:GetAddress() })
        pc:PushUIInput(Wheel.widget(), false, true)
        Menu.log("menu open with " .. #slices .. " slices")
        return
    end

    if key or esc or not playing then return close(pc) end
    local slices = collect()
    if #slices < 2 or not Wheel.alive() then return close(pc) end
    local x, y = Wheel.pointer(pc)
    local at, option
    if x then at, option = Menu.pointsAt(x, y, slices, open.at) end
    open.at = at
    local target = at and (slices[at].options[option] or main(slices[at]))
    if Wheel.clicked() and target then
        -- A window opens only once the mouse is free again.
        if CLOSE_AFTER_CHOICE or target.opens then close(pc) end
        return choose(target)
    end
    Wheel.show(pc, world, slices, Menu.key, at, option, target)
end

local lastError = nil
local function safeTick()
    local ok, err = pcall(tick)
    if ok then return end
    if tostring(err) ~= lastError then
        lastError = tostring(err)
        Menu.log("menu error: " .. lastError)
    end
    -- Never leave the player with a mouse cursor and no menu.
    if open then
        local pc = localController()
        setOpen(nil)
        pcall(Wheel.hide)
        if pc then pcall(function() pc:PopUIInput() end) end
    end
end

-- options: mod, the name after "IcarusFieldKit_"; name and icon of its slice, by default those of
-- the first entry; folder, the mod's own folder; log; onKey, optional, returns true when the key was
-- meant for the mod's own window; and entries, a list of { id, name, icon, choose = function } with
-- showing = function for what can be shown and hidden. More than one entry makes a second layer.
-- label is a short text for it. Without one, it says its name, or Show or Hide when it is the only
-- one that can be shown.
function Menu.start(options)
    me = options
    Menu.log, Wheel.log = options.log, options.log
    Wheel.pictures = options.folder .. "\\menu\\"
    Menu.key = Menu.readKey(options.folder)
    lastPick = get(PREFIX .. me.mod .. ".menu.pick")
    publish()
    -- A dedicated server may have no keyboard to listen to.
    pcall(RegisterKeyBind, Key[Menu.key], function() pressed = true end)
    pcall(RegisterKeyBind, Key.ESCAPE, function() if open then escaped = true end end)
    if EngineTickAvailable then
        LoopInGameThreadAfterFrames(1, safeTick)
    else
        LoopInGameThreadWithDelay(TICK_MS, safeTick)
    end
end

return Menu
