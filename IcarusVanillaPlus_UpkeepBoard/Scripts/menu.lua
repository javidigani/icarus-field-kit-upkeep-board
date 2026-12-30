-- The menu of Icarus Vanilla+: one key opens a wheel with everything the mods can show, and a
-- click shows or hides it. Every mod that has something to show carries the same copy of this
-- file, wheel.lua and the menu folder, so each one works alone. With several of them, one mod
-- draws the wheel for all.
--
-- The mods only talk through shared variables of UE4SS, all of them short texts:
--   IcarusVanillaPlus_<Mod>.menu       what this mod adds to the wheel (see publish)
--   IcarusVanillaPlus_<Mod>.menu.pick  "number;id": the player chose this entry
--   IcarusVanillaPlus.menu             "1" while the wheel is open
--   IcarusVanillaPlus.window           "1" while a mod has a window of its own open

local Wheel = require("wheel")

local Menu = { log = function(_) end, key = "F2" }

local VERSION = 1       -- goes up when this file changes; the newest copy draws the wheel
local CLOSE_AFTER_CHOICE = true
local PREFIX = "IcarusVanillaPlus_"
local MODS = { "Minimap", "UpkeepBoard", "NetworkGraph", "CairnAtlas", "OrbitalNotepad" }  -- order in the wheel
local MOST = 8          -- entries that fit
local DEAD_ZONE = 60    -- this close to the middle, nothing is chosen
local TICK_MS = 16

local FILE = "IcarusVanillaPlus_menu.txt"
local FILE_TEXT = "# The key that opens the menu of the Icarus Vanilla+ mods: F1-F12 or a letter.\n"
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

-- The key is the same for all mods, so it is kept in one file in ue4ss\Mods.
-- Returns the key's name; the file is made if it isn't there.
function Menu.readKey(folder)
    local path = (folder:match("^(.*[/\\])[^/\\]+$") or "") .. FILE
    local file = io.open(path, "rb")
    if not file then
        file = io.open(path, "wb")
        if file then file:write(FILE_TEXT); file:close() end
        return "F2"
    end
    local text = file:read("a")
    file:close()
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

-- Which of n entries lies in this direction from the middle, or nil in the middle.
-- The first one is at the top, and they go clockwise.
function Menu.entryAt(x, y, n)
    if x * x + y * y < DEAD_ZONE * DEAD_ZONE then return nil end
    local turn = math.atan(x, -y) / (2 * math.pi)
    return math.floor(turn * n + 0.5) % n + 1
end

local me = nil                  -- the options given to start
local told = nil

-- Tells the others what this mod adds: a version, then one line for each entry with
-- id, name, "toggle" or "open", 1 or 0, picture, and the picture while it is showing.
local function publish()
    local lines = { tostring(VERSION) }
    for i, e in ipairs(me.entries) do
        lines[i + 1] = table.concat({ e.id, e.name, e.showing and "toggle" or "open",
            e.showing and e.showing() and "1" or "0", me.folder .. "\\menu\\" .. e.icon .. ".png",
            e.showing and me.folder .. "\\menu\\" .. e.icon .. "-lit.png" or "" }, "\t")
    end
    local text = table.concat(lines, "\n")
    if text ~= told then
        told = text
        set(PREFIX .. me.mod .. ".menu", text)
    end
end

-- Everything in the wheel, and the mod that draws it.
local function collect()
    local entries, windows, leader, newest = {}, {}, nil, 0
    for _, mod in ipairs(MODS) do
        local text = get(PREFIX .. mod .. ".menu")
        local version = tonumber(text and text:match("^%d+"))
        if version then
            if version > newest then leader, newest = mod, version end
            for line in text:gmatch("\n([^\n]+)") do
                local id, name, kind, on, icon, lit = line:match("^([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)")
                if id then
                    local e = { mod = mod, id = id, name = name, opens = kind == "open", on = on == "1", icon = icon, lit = lit }
                    local list = e.opens and windows or entries
                    list[#list + 1] = e
                end
            end
        end
    end
    for _, e in ipairs(windows) do entries[#entries + 1] = e end    -- settings come last
    for i = #entries, MOST + 1, -1 do entries[i] = nil end
    return entries, leader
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
local open = nil                -- { world, controller } while this mod has the wheel open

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
        local entries, leader = collect()
        if leader ~= me.mod or #entries == 0 then return end
        if #entries == 1 then return choose(entries[1]) end
        Wheel.show(pc, world, entries, Menu.key)
        setOpen({ world = world, controller = pc:GetAddress() })
        pc:PushUIInput(Wheel.widget(), false, true)
        Menu.log("menu open with " .. #entries .. " entries")
        return
    end

    if key or esc or not playing then return close(pc) end
    local entries = collect()
    if #entries < 2 or not Wheel.alive() then return close(pc) end
    local x, y = Wheel.pointer(pc)
    local at = x and Menu.entryAt(x, y, #entries)
    if Wheel.clicked() and at then
        local e = entries[at]
        -- A window opens only once the mouse is free again.
        if CLOSE_AFTER_CHOICE or e.opens then close(pc) end
        return choose(e)
    end
    Wheel.show(pc, world, entries, Menu.key, at)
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

-- options: mod, the name after "IcarusVanillaPlus_"; folder, the mod's own folder; log; onKey,
-- optional, returns true when the key was meant for the mod's own window; and entries, a list of
-- { id, name, icon, choose = function } with showing = function for what can be shown and hidden.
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
