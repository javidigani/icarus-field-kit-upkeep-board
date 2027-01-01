-- Runs the F2 menu of several mods together against a small stand-in for the game. Each mod gets
-- its own copy of the files, as in UE4SS. It can't prove anything about the real game.
-- Run from the repository's folder: lua tests/menu_test.lua (Lua 5.4)
local SCRIPTS, PICTURES = ...
if not SCRIPTS then
    local found = io.popen('ls -d IcarusFieldKit_*'):read("l")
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
    options.mod, options.folder, options.entries = name, os.tmpname() .. "_mods/IcarusFieldKit_" .. name, entries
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
local function big() return wheel().WidgetTree.RootWidget.kids[2].child.kids end
-- What can be read in the big slices and the middle, and in the options that are out.
local function read(kids)
    local out = {}
    for _, s in ipairs(kids) do
        local t = rawget(s.child, "Text")
        if t then out[#out + 1] = (t:gsub("\n", " ")) end
    end
    return table.concat(out, "|")
end
local function texts()
    if not wheel() then error(table.concat(logs, "\n")) end
    return read(big())
end
local function out()
    local found
    for _, s in ipairs(big()) do
        if s.child.class == "CanvasPanel" and s.child.Visibility ~= 1 then check("one layer at most", found, nil); found = s.child end
    end
    return found
end
local function options() return out() and read(out().kids) or "" end
local function aim(degrees, radius)
    local a = math.rad(degrees)
    mouse = { X = 960 + radius * math.sin(a), Y = 540 - radius * math.cos(a) }
    tick()
end
-- Points at slice i of n, or at option j of its k options.
local function point(i, n, j, k)
    aim((i - 1) / n * 360, 200)
    if j then aim((i - 1) / n * 360 + (j - (k + 1) / 2) * 34, 380) end
end
local function click() checkbox.checked = not checkbox:IsChecked(); tick() end

-- The tests ---------------------------------------------------------------------------------------
local on = {}
local function toggle(id, name, label)
    return { id = id, name = name, label = label, icon = id, showing = function() return on[id] == true end,
        choose = function() on[id] = not on[id] end }
end

-- One mod alone: the key shows and hides it, without a menu.
local menu = mod("UpkeepBoard", { toggle("board", "Upkeep board") })
check("the key by default", menu.key, "F2")
press(2); check("shown at once", on.board, true); check("no wheel for one", wheel(), nil)
press(2); check("hidden again", on.board, false)

-- A second mod: now there is a wheel, and only one. Two views of one mod are one slice.
mod("NetworkGraph", { toggle("graph", "Power & water", "Power & water"), toggle("wiring", "Wiring", "Wiring") }, { name = "Network graph" })
press(2)
check("two places", texts(), "Upkeep board|OFF|Network graph|OFF||Point at a mod|F2 CLOSES")
check("no options yet", options(), "")
check("the game's mouse", pc.bShowMouseCursor, true)
check("others know", menu.isOpen(), true)
press(2); check("closed with the key", wheel(), nil); check("mouse given back", pc.pushed, 0)

-- All five. The choice of another mod than the one that draws works.
local window, closes = false, 0
local minimap = mod("Minimap", { toggle("minimap", "Minimap"), { id = "settings", name = "Minimap settings", label = "Settings", icon = "settings",
    choose = function() window = true; pc.pushed = pc.pushed + 1; pc.bShowMouseCursor = true end } },
    { onKey = function() if not window then return false end; window, closes = false, closes + 1; pc:PopUIInput(); return true end })
tickers[#tickers + 1] = function() minimap.setWindow(window) end
mod("OrbitalNotepad", { toggle("tasks", "To-do list") })
mod("CairnAtlas", { toggle("atlas", "Cairn atlas") })
on.minimap = true
press(2)
check("all of them", texts(), "Minimap|ON|Upkeep board|OFF|Network graph|OFF|Cairn atlas|OFF|To-do list|OFF||Point at a mod|F2 CLOSES")
click(); check("a click in the middle does nothing", wheel() ~= nil, true)
point(4, 5); check("says what a click does", texts():match("SHOW|Cairn atlas"), "SHOW|Cairn atlas")
check("one option has no second layer", options(), "")
point(1, 5); check("or hides", texts():match("HIDE|Minimap|"), "HIDE|Minimap|")
check("options slide out", options(), "Hide|Settings")
check("from under the slice", out().RenderScale.X > 0.7 and out().RenderScale.X < 1, true)
tick(15); check("all the way", out().RenderScale.X, 1); check("clear", out().RenderOpacity, 1)
point(1, 5, 2, 2); check("an option", texts():match("OPEN|Minimap settings"), "OPEN|Minimap settings"); check("still out", options(), "Hide|Settings")
aim(100, 380); check("another mod from outside", options(), "")
point(4, 5); click()
check("chosen", on.atlas, true); check("closed after the choice", wheel(), nil); check("mouse free", pc.bShowMouseCursor, false)
press(2); check("shows as on", texts():match("Cairn atlas|(%u+)"), "ON")
press(27); check("Esc closes", wheel(), nil)

-- A click on the big slice shows the first option, and hides whichever is showing.
press(2); point(3, 5); click(); check("the first one", on.graph, true)
on.graph = false; press(2); point(3, 5, 2, 2); check("names", options(), "Power & water|Wiring"); click()
check("the second one", on.wiring, true); check("not the first", on.graph, false)
press(2); point(3, 5); check("knows what shows", texts():match("HIDE|Wiring"), "HIDE|Wiring"); click(); check("hidden", on.wiring, false)
press(2); point(1, 5, 1, 2); click(); check("hidden by its option", on.minimap, false)
press(2); point(1, 5); check("then it says show", options(), "Show|Settings"); check("and is off", texts():match("^Minimap|(%u+)"), "OFF"); press(2)

-- A window of a mod: the key closes it and doesn't open the menu at once.
press(2); point(1, 5, 2, 2); click()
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

check("pictures of the second layer", exists(PICTURES .. "option.png") and exists(PICTURES .. "option-edge.png"), true)

-- The second layer: more options than fit over their own slice reach over the slices beside it.
local function at(degrees, radius, slices, open)
    local a = math.rad(degrees)
    local i, j = menu.pointsAt(radius * math.sin(a), -radius * math.cos(a), slices, open)
    return tostring(i) .. "," .. tostring(j)
end
for n = 2, 8 do
    for k = 2, 6 do
        local slices = {}
        for i = 1, n do slices[i] = { options = {} }; for j = 1, k do slices[i].options[j] = {} end end
        for i = 1, n do
            for j = 1, k do
                for _, off in ipairs({ -16, 0, 16 }) do
                    check("option", at((i - 1) / n * 360 + (j - (k + 1) / 2) * 34 + off, 380, slices, i), i .. "," .. j)
                end
            end
            check("the slice itself", at((i - 1) / n * 360, 300, slices, i), i .. ",nil")
            check("not open yet", at((i - 1) / n * 360, 380, slices, nil), i .. ",nil")
        end
    end
end

-- Alone with two options, a mod has both as big slices, also when its files are from version 1.
tickers, keys, shared, viewport, pc.pushed, pc.bShowMouseCursor = {}, {}, {}, {}, 0, false
mouse = { X = 960, Y = 540 }
mod("Minimap", { toggle("minimap", "Minimap"), { id = "settings", name = "Minimap settings", label = "Settings", icon = "settings", choose = function() end } })
press(2); check("both big", texts(), "Minimap|OFF|Minimap settings||Point at a mod|F2 CLOSES"); press(2)
shared["IcarusVanillaPlus_NetworkGraph.menu"] = "1\ngraph\tPower & water\ttoggle\t0\ta.png\tb.png\nwiring\tWiring\ttoggle\t1\tc.png\td.png"
mouse = { X = 960, Y = 540 }; press(2); check("an older mod beside it", texts(), "Minimap|OFF|Network graph|ON||Point at a mod|F2 CLOSES")
point(2, 2, 1, 2); check("its options", options(), "Power & water|Wiring"); click()
check("it gets the choice", shared["IcarusVanillaPlus_NetworkGraph.menu.pick"], "1;graph")

-- The key is kept in one file beside the mods.
local base = os.tmpname()
os.remove(base)
os.execute('mkdir "' .. base .. '"')
local path = base .. "/IcarusFieldKit_menu.txt"
check("F2 at first", menu.readKey(base .. "/IcarusFieldKit_X"), "F2")
check("the file is made", exists(path), true)
check("and read", menu.readKey(base .. "/IcarusFieldKit_X"), "F2")
local function write(text) local f = assert(io.open(path, "wb")); f:write(text); f:close() end
write("# KEY = F9\r\n key = x\r\nKEY = g\r\n"); check("another key", menu.readKey(base .. "/IcarusFieldKit_X"), "G")
write("KEY = SPACEBAR\n"); check("not a key", menu.readKey(base .. "/IcarusFieldKit_X"), "F2")
os.remove(path)
-- The file's name from before the mods were renamed. It stays for older versions of the mods.
local oldPath = base .. "/IcarusVanillaPlus_menu.txt"
local f = assert(io.open(oldPath, "wb")); f:write("# KEY = F9\nKEY = G\n"); f:close()
check("the key from before", menu.readKey(base .. "/IcarusFieldKit_X"), "G")
os.remove(oldPath)
check("is kept", menu.readKey(base .. "/IcarusFieldKit_X"), "G")
os.remove(path)
os.remove(base)
io.write("menu: ok, " .. checks .. " checks passed\n")
