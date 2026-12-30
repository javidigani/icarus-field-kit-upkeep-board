-- Runs the F2 menu of several mods together against a small stand-in for the game. Each mod gets
-- its own copy of the files, as in UE4SS. It can't prove anything about the real game.
-- Run from the repository's folder: lua tests/menu_test.lua (Lua 5.4)
local SCRIPTS, PICTURES = ...
if not SCRIPTS then
    local found = io.popen('ls -d IcarusVanillaPlus_*'):read("l")
    SCRIPTS, PICTURES = found .. "/Scripts/", found .. "/menu/"
end

local checks = 0
local function check(what, got, want)
    checks = checks + 1
    if got ~= want then error(what .. ": got " .. tostring(got) .. ", wanted " .. tostring(want), 2) end
end
local function exists(name) local f = io.open(name, "rb"); if f then f:close() end; return f ~= nil end

-- The stand-in ------------------------------------------------------------------------------------
local now, shared, keys, tickers, logs = 100, {}, {}, {}, {}
local mouse, checkbox = { X = 960, Y = 540 }, nil
local viewport = {}
local function yes() return true end

local Widget = {}
Widget.__index = function(o, k)
    if Widget[k] then return Widget[k] end
    local set = type(k) == "string" and k:match("^Set(%u.*)")
    if set then return function(self, v) rawset(self, set, v) end end
    error("the stand-in has no " .. tostring(k) .. " on " .. tostring(rawget(o, "class")))
end
Widget.IsValid = yes
function Widget:AddToViewport(z) self.z = z; viewport[self] = true end
function Widget:RemoveFromParent() viewport[self] = nil end
function Widget:IsInViewport() return viewport[self] == true end
function Widget:SetBrushFromTexture(t) self.file = t.file end
function Widget:IsChecked() return rawget(self, "checked") == true end
function Widget:AddChild(c) self.child = c end
function Widget:AddChildToCanvas(child)
    local slot = setmetatable({ class = "Slot", child = child }, Widget)
    self.kids = rawget(self, "kids") or {}
    self.kids[#self.kids + 1] = slot
    return slot
end

local worldId, broken = 1, false
local pc = { Pawn = { IsValid = yes }, bShowMouseCursor = false, IsValid = yes, pushed = 0 }
function pc:GetAddress() return 77 end
function pc:GetWorld() return { IsValid = yes, GetAddress = function() return worldId end } end
function pc:PushUIInput(w) assert(viewport[w], "pushed a widget that isn't there"); self.pushed = self.pushed + 1; self.bShowMouseCursor = true end
function pc:PopUIInput() self.pushed = self.pushed - 1; self.bShowMouseCursor = self.pushed > 0 end

-- A mod: its own Lua state, more or less.
local function mod(name, entries, extra)
    local env = setmetatable({ package = nil }, { __index = _G })
    local loaded = { fonts = { apply = function(tb, _, size) tb.fontSize = size end } }
    env.require = function(part)
        if not loaded[part] then loaded[part] = assert(loadfile(SCRIPTS .. part .. ".lua", "t", env))() end
        return loaded[part]
    end
    env.os = setmetatable({ clock = function() return now end }, { __index = os })
    env.FText, env.FName = function(s) return s end, function(s) return s end
    env.ModRef = { GetSharedVariable = function(_, k) return shared[k] end, SetSharedVariable = function(_, k, v) shared[k] = v end }
    env.Key = { F2 = 2, G = 71, ESCAPE = 27 }
    env.RegisterKeyBind = function(key, fn) keys[#keys + 1] = { key = key, fn = fn } end
    env.EngineTickAvailable = true
    env.LoopInGameThreadAfterFrames = function(_, fn) tickers[#tickers + 1] = fn end
    env.StaticConstructObject = function(cls)
        local w = setmetatable({ class = cls.name }, Widget)
        if cls.name == "CheckBox" then
            w.WidgetStyle = setmetatable({}, { __index = function(t, k) local v = {}; rawset(t, k, v); return v end })
            checkbox = w
        end
        return w
    end
    env.StaticFindObject = function(path)
        if path:find("KismetRendering") then
            return { IsValid = yes, ImportFileAsTexture2D = function(_, _, file) return { file = file, IsValid = yes } end }
        elseif path:find("WidgetLayoutLibrary") then
            return { GetViewportSize = function() return { X = 3840, Y = 2160 } end, GetViewportScale = function() return 2 end,
                GetMousePositionOnViewport = function() if broken then error("no mouse") end; return mouse end }
        end
        return { name = path:match("([^.]+)$"), IsValid = yes }
    end
    env.FindFirstOf = function(class)
        if class == "GameEngine" then
            return { IsValid = yes, GameViewport = { GameInstance = { LocalPlayers = { { PlayerController = pc } } } } }
        end
        return setmetatable({ class = class }, Widget)
    end
    local options = extra or {}
    options.mod, options.folder, options.entries = name, os.tmpname() .. "_mods/IcarusVanillaPlus_" .. name, entries
    options.log = function(s) logs[#logs + 1] = name .. ": " .. s end
    local menu = env.require("menu")
    menu.start(options)
    return menu
end

local function tick(times) for _ = 1, times or 2 do now = now + 0.016; for _, t in ipairs(tickers) do t() end end end
local function press(key) for _, k in ipairs(keys) do if k.key == key then k.fn() end end; tick() end
local function wheel()
    local w
    for v in pairs(viewport) do if v.Visibility == 0 then check("one wheel at most", w, nil); w = v end end
    return w
end
local function texts()
    local out = {}
    if not wheel() then error(table.concat(logs, "\n")) end
    for _, s in ipairs(wheel().WidgetTree.RootWidget.kids[2].child.kids) do
        local t = rawget(s.child, "Text")
        if t then out[#out + 1] = (t:gsub("\n", " ")) end
    end
    return table.concat(out, "|")
end
local function point(i, n)
    local a = (i - 1) / n * 2 * math.pi
    mouse = { X = 960 + 200 * math.sin(a), Y = 540 - 200 * math.cos(a) }
    tick()
end
local function click() checkbox.checked = not checkbox:IsChecked(); tick() end

-- The tests ---------------------------------------------------------------------------------------
local on = {}
local function toggle(id, name)
    return { id = id, name = name, icon = id, showing = function() return on[id] == true end,
        choose = function() on[id] = not on[id] end }
end

-- One mod alone: the key shows and hides it, without a menu.
local menu = mod("UpkeepBoard", { toggle("board", "Upkeep board") })
check("the key by default", menu.key, "F2")
press(2); check("shown at once", on.board, true); check("no wheel for one", wheel(), nil)
press(2); check("hidden again", on.board, false)

-- A second mod: now there is a wheel, and only one.
mod("NetworkGraph", { toggle("graph", "Power & water"), toggle("wiring", "Wiring") })
press(2)
check("three places", texts(), "Upkeep board|OFF|Power & water|OFF|Wiring|OFF||Point at a mod|F2 CLOSES")
check("the game's mouse", pc.bShowMouseCursor, true)
check("others know", menu.isOpen(), true)
press(2); check("closed with the key", wheel(), nil); check("mouse given back", pc.pushed, 0)

-- All five. Settings come last, and the choice of another mod than the one that draws works.
local window, closes = false, 0
local minimap = mod("Minimap", { toggle("minimap", "Minimap"), { id = "settings", name = "Minimap settings", icon = "settings",
    choose = function() window = true; pc.pushed = pc.pushed + 1; pc.bShowMouseCursor = true end } },
    { onKey = function() if not window then return false end; window, closes = false, closes + 1; pc:PopUIInput(); return true end })
tickers[#tickers + 1] = function() minimap.setWindow(window) end
mod("OrbitalNotepad", { toggle("tasks", "To-do list") })
mod("CairnAtlas", { toggle("atlas", "Cairn atlas") })
on.minimap = true
press(2)
check("all of them", texts(), "Minimap|ON|Upkeep board|OFF|Power & water|OFF|Wiring|OFF|Cairn atlas|OFF|To-do list|OFF|Minimap settings||Point at a mod|F2 CLOSES")
click(); check("a click in the middle does nothing", wheel() ~= nil, true)
point(5, 7); check("says what a click does", texts():match("SHOW|Cairn atlas"), "SHOW|Cairn atlas")
point(1, 7); check("or hides", texts():match("HIDE|Minimap|"), "HIDE|Minimap|")
point(5, 7); click()
check("chosen", on.atlas, true); check("closed after the choice", wheel(), nil); check("mouse free", pc.bShowMouseCursor, false)
press(2); check("shows as on", texts():match("Cairn atlas|(%u+)"), "ON")
press(27); check("Esc closes", wheel(), nil)

-- A window of a mod: the key closes it and doesn't open the menu at once.
press(2); point(7, 7); click()
check("the window is open", window, true); check("without the wheel", wheel(), nil)
press(2); check("the key closes the window", closes, 1); check("and no more", wheel(), nil)
tick(30); press(2); check("later it opens the menu", wheel() ~= nil, true)

-- Things that can go wrong while it is open.
viewport, worldId, pc.pushed, pc.bShowMouseCursor = {}, 2, 0, false
tick(); check("forgotten in a new world", menu.isOpen(), false); check("nothing given back twice", pc.pushed, 0)
press(2); check("opens there too", wheel() ~= nil, true)
pc.Pawn = nil; tick(); check("closes when you die", wheel(), nil); check("mouse", pc.pushed, 0)
press(2); check("stays closed then", wheel(), nil); pc.Pawn = { IsValid = yes }
pc.bShowMouseCursor = true; press(2); check("not over the game's menus", wheel(), nil); pc.bShowMouseCursor = false
check("no errors so far", table.concat(logs, "\n"):find("error"), nil)
press(2); broken = true; tick(); check("an error closes it", wheel(), nil); check("and frees the mouse", pc.bShowMouseCursor, false)
broken = false; check("the error is in the log", table.concat(logs, "\n"):find("no mouse") ~= nil, true)

-- Directions.
for n = 2, 8 do
    for i = 1, n do
        local a = (i - 1) / n * 2 * math.pi
        check("direction", menu.entryAt(300 * math.sin(a), -300 * math.cos(a), n), i)
    end
    check("picture", exists(PICTURES .. "wedge-" .. n .. ".png") and exists(PICTURES .. "wedge-" .. n .. "-edge.png"), true)
end

-- The key is kept in one file beside the mods.
local base = os.tmpname()
os.remove(base)
os.execute('mkdir "' .. base .. '"')
local path = base .. "/IcarusVanillaPlus_menu.txt"
check("F2 at first", menu.readKey(base .. "/IcarusVanillaPlus_X"), "F2")
check("the file is made", exists(path), true)
check("and read", menu.readKey(base .. "/IcarusVanillaPlus_X"), "F2")
local function write(text) local f = assert(io.open(path, "wb")); f:write(text); f:close() end
write("# KEY = F9\r\n key = x\r\nKEY = g\r\n"); check("another key", menu.readKey(base .. "/IcarusVanillaPlus_X"), "G")
write("KEY = SPACEBAR\n"); check("not a key", menu.readKey(base .. "/IcarusVanillaPlus_X"), "F2")
os.remove(path)
os.remove(base)
io.write("menu: ok, " .. checks .. " checks passed\n")
