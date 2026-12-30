-- Runs the board and its settings window against a small stand-in for the game. It can't prove
-- anything about the real game. Run it with: python tests/run_board.py
local MODS, SLOW = ...      -- the folder that holds the mod; true: the game's own actor list fails
local SETTINGS = MODS .. "IcarusVanillaPlus_UpkeepBoard_settings.txt"
package.path = MODS .. "IcarusVanillaPlus_UpkeepBoard/Scripts/?.lua"

local function check(what, got, want)
    if got ~= want then error(what .. ": got " .. tostring(got) .. ", wanted " .. tostring(want), 2) end
end
local function read(path) local f = assert(io.open(path, "rb")); local s = f:read("a"); f:close(); return s end
local function write(path, s) local f = assert(io.open(path, "wb")); f:write(s); f:close() end

-- The stand-in ------------------------------------------------------------------------------------
-- Like UE4SS, a missing field gives an empty object, not nil.
local EMPTY = setmetatable({}, { __index = function(_, k)
    if k == "IsValid" then return function() return false end end
    error("nullptr member " .. tostring(k))
end })
local now = 100
os.clock = function() return now end
local function str(s) return { ToString = function() return s end } end
FName, FText = str, function(s) return s end

local objects, addresses = {}, 0
local function object(class, path, fields)
    addresses = addresses + 1
    local address, f, dead = addresses, fields or {}, false
    local methods = {
        IsValid = function() return not dead end, GetAddress = function() return address end,
        GetFullName = function() return class .. " " .. path end, GetFName = function() return str(path) end,
        GetClass = function() return { GetFName = function() return str(class) end, GetAddress = function() return class end } end,
        kill = function() dead = true end,
    }
    local o = setmetatable({}, { __newindex = f, __index = function(_, k)
        if f[k] ~= nil then return f[k] end
        return methods[k] or EMPTY
    end })
    objects[path] = o
    return o
end

local widgets, viewport = {}, {}
local function widget(class, name)
    local f = { vis = 0, kids = {} }
    local slot = setmetatable({}, { __index = function() return function() end end })
    for _, n in ipairs({ "AddChild", "SetContent", "AddChildToCanvas", "AddChildToVerticalBox", "AddChildToHorizontalBox" }) do
        f[n] = function(_, kid) f.kids[#f.kids + 1] = kid; return slot end
    end
    for _, n in ipairs({ "SetColorAndOpacity", "SetFont", "SetBrushColor", "SetPadding", "SetMinDesiredWidth",
        "SetJustification", "SetWidthOverride", "SetHeightOverride",
        "SetSliderBarColor", "SetSliderHandleColor" }) do f[n] = function() end end
    f.SetText = function(_, t) f.words = t end
    f.SetVisibility = function(_, v) f.vis = v end
    f.SetIsChecked = function(_, v) f.checked = v end
    f.IsChecked = function() return f.checked == true end
    f.IsHovered = function() return false end
    f.GetValue = function() return f.value or 0 end
    f.SetValue = function(_, v) f.value = v end
    f.Font = { FontObject = EMPTY }
    f.WidgetStyle = setmetatable({}, { __index = function(t, k) rawset(t, k, {}); return rawget(t, k) end })
    local w = object(class, name, f)
    f.AddToViewport = function() viewport[w] = true end
    f.RemoveFromParent = function() viewport[w] = nil end
    f.IsInViewport = function() return viewport[w] == true end
    widgets[#widgets + 1] = w
    return w
end
for _, n in ipairs({ "UserWidget", "WidgetTree", "CanvasPanel", "Border", "VerticalBox", "HorizontalBox", "TextBlock",
    "CheckBox", "Image", "SizeBox", "Slider" }) do object(n, "/Script/UMG." .. n) end
object("Lib", "/Script/UMG.Default__WidgetLayoutLibrary", {
    GetViewportSize = function() return { X = 1920, Y = 1080 } end, GetViewportScale = function() return 1 end })
StaticConstructObject = function(class, _, name) return widget(class:GetFullName():match("^%S+"), name:ToString()) end

local lostLookups = 0
StaticFindObject = function(path)
    local o = objects[path]
    if o and o:IsValid() then return o end
    lostLookups = lostLookups + 1
    return EMPTY
end

local pawn = object("Pawn", "pawn", { K2_GetActorLocation = function() return { X = 0, Y = 0, Z = 0 } end })
local world, map, host, loading, pushed = 77, "Terrain_016", true, false, 0
local pc
pc = object("PC", "/World/controller", { Pawn = pawn, bShowMouseCursor = false,
    GetWorld = function() return { GetAddress = function() return world end, GetFName = function() return str(map) end } end,
    HasAuthority = function() return host end,
    PushUIInput = function() pushed = pushed + 1; pc.bShowMouseCursor = true end,
    PopUIInput = function() pushed = pushed - 1; pc.bShowMouseCursor = pushed > 0 end })

for _, n in ipairs({ "Icarus.Deployable", "Icarus.IcarusMountCharacter", "Icarus.BuildingBase", "Icarus.ResourceComponent",
    "Icarus.EnergyComponent", "Icarus.WaterComponent", "Icarus.FillableComponent", "Icarus.GeneratorComponent",
    "Icarus.InventoryComponent", "Engine.PlayerController" }) do
    object("Class", "/Script/" .. n)
end
local function actors(class)
    local list = {}
    for path, o in pairs(objects) do
        if o:IsValid() and path:find("^/World/" .. class) then list[#list + 1] = o end
    end
    table.sort(list, function(a, b) return a:GetAddress() < b:GetAddress() end)
    return list
end
local FOLDER = { Deployable = "thing", IcarusMountCharacter = "tame", BuildingBase = "building", PlayerController = "controller" }
local queries, scans = 0, 0
local listCost = 0
object("Statics", "/Script/Engine.Default__GameplayStatics", { GetTimeSeconds = function() return now end, GetAllActorsOfClass = function(_, context, class, out)
    if SLOW then error("not here") end
    assert(context:IsValid() and #out == 0)
    queries, now = queries + 1, now + listCost
    for i, o in ipairs(actors(FOLDER[class:GetFullName():match("([^.]+)$")])) do out[i] = { get = function() return o end } end
end })
FindAllOf = function(class)
    if FOLDER[class] then scans = scans + 1; return actors(FOLDER[class]) end
    return {}
end
FindFirstOf = function(name)
    if name ~= "GameEngine" then return object(name, name) end
    return { IsValid = function() return true end,
        GameViewport = { GameInstance = { LocalPlayers = { setmetatable({}, { __index = function()
            return loading and EMPTY or pc
        end }) } } } }
end
NotifyOnNewObject = function() error("nothing should be watched") end

local board, frame, keys, logs = nil, nil, {}, {}
LoopInGameThreadWithDelay = function(_, fn) board = fn end
LoopInGameThreadAfterFrames = function(_, fn) frame = fn end
EngineTickAvailable = true
Key = { ESCAPE = "esc", ZERO = 0, ONE = 1, TWO = 2, THREE = 3, FOUR = 4, FIVE = 5, SIX = 6, SEVEN = 7, EIGHT = 8, NINE = 9 }
RegisterKeyBind = function(key, fn) keys[key] = fn end
print = function(s) logs[#logs + 1] = s end

-- The menu has a test of its own.
local menu, menuOpen, windowTold = nil, false, nil
package.loaded.menu = { key = "F2", start = function(o) menu = o end, isOpen = function() return menuOpen end,
    setWindow = function(v) windowTold = v end }
package.loaded.bar = { start = function() end }

local function tick(seconds) now = now + (seconds or 0.1); frame(); board() end
local function choose(id) for _, e in ipairs(menu.entries) do if e.id == id then e.choose() end end; tick() end

-- What a window shows: one text for each row, or nil when it isn't there.
local function shown(title)
    for w in pairs(viewport) do
        local lines, all = {}, {}
        local function walk(o, line)
            if o.vis == 1 or o.vis == 2 then return end
            if type(o.words) == "string" then line[#line + 1] = o.words; all[#all + 1] = o.words end
            for _, kid in ipairs(o.kids) do
                if kid:GetFullName():find("^HorizontalBox") then
                    local inner = {}
                    walk(kid, inner)
                    if #inner > 0 then lines[#lines + 1] = table.concat(inner, " | ") end
                else walk(kid, line) end
            end
        end
        if w.vis ~= 1 then walk(w.WidgetTree.RootWidget, {}) end
        if table.concat(all, "\n"):find(title, 1, true) then return table.concat(lines, "\n"), all[#all] end
    end
end
local function boardText() return shown("NEARBY UPKEEP") end

-- The world ---------------------------------------------------------------------------------------
local function at(m) return function() return { X = m * 100, Y = 0, Z = 0 } end end
local function list(items)      -- an array of the game
    return { ForEach = function(_, fn) for i, x in ipairs(items) do fn(i, { get = function() return x end }) end end }
end
-- "Stick:7=20" is an item with a value for one of its properties.
local function item(words)
    local name, property, value = words:match("^([^:]+):?(%d*)=?(%d*)$")
    return { ItemStaticData = { RowName = str(name) }, ItemDynamicData = list(property ~= "" and {
        { PropertyType = tonumber(property), Value = tonumber(value) } } or {}) }
end
local function inventory(...)
    local slots = {}
    for i, words in ipairs({ ... }) do slots[i] = { ItemData = item(words) } end
    return object("Inventory", "inventory" .. addresses, { Slots = { Slots = list(slots) } })
end
local function tame(name, m, food, water, extra)
    local f = { K2_GetActorLocation = at(m), MountName = str(name), ActorState = object("State", "state" .. addresses, {
        FoodLevel = food, MaxFood = 200, WaterLevel = water, MaxWater = 200, Health = 100, MaxHealth = 100, CurrentAliveState = 0 }) }
    for k, v in pairs(extra or {}) do f[k] = v end
    return object("BP_Mount_Horse_C", "/World/tame" .. addresses, f)
end
local function thing(class, m, f, on, parts)
    f.K2_GetActorLocation = at(m)
    parts = parts or {}
    if on ~= nil then
        parts.ResourceComponent = parts.ResourceComponent or {}
        parts.ResourceComponent.bDeviceTurnedOn = on
    end
    local comps = {}
    for name, fields in pairs(parts) do
        if fields.row then fields.DataRowHandle = { RowName = str(fields.row) } end
        comps[name] = object(name, "part" .. addresses, fields)
    end
    f.GetComponentByClass = function(_, c) return comps[c:GetFullName():match("([^.]+)$")] or EMPTY end
    return object(class, "/World/" .. (f.folder or "thing") .. addresses, f)
end
local bess = tame("Bess", 10, 20, 190)
tame("Far", 500, 1, 1); tame("Fine", 5, 200, 200); tame("Wild", 5, 1, 1, { bIsWildTame = true }); tame("", 7, 60, 200)
object("BP_Mount_SpeederBike_C", "/World/tamebike", { K2_GetActorLocation = at(3) })
thing("BP_Food_Trough_C", 2, { TroughContainsFood = false }); thing("BP_Crop_Plot_T3_v2_C", 2, {})
thing("BP_Prop_Damaged_Generator_C", 2, { bIsDeviceRunning = false })
thing("BP_Deep_Mining_Ice_Deposit_v2_C", 2, {})
thing("BP_Generator_C", 20, { bIsDeviceRunning = false, FuelInventory = inventory("None") }, false)
thing("BP_Generator_C", 21, { bIsDeviceRunning = true, FuelInventory = inventory("Fuel") }, true)
thing("BP_Portable_Generator_C", 22, { bIsDeviceRunning = false, FuelInventory = inventory("Fuel") }, false)
thing("BP_Uranium_Generator_C", 23, { bIsDeviceRunning = false, FuelInventory = inventory("Rod") }, true)
thing("BP_WaterWheel_Generator_C", 24, { bIsDeviceRunning = false, IsClogged = function() return true end }, true)
thing("BP_Crude_Oil_Power_Generator_C", 25, {})
thing("BP_Deep_Mining_Drill_Biofuel_C", 40, { IsActive = false, IsEnergyDrill = false,
    FuelInventory = inventory("None"), OreInventory = inventory("Iron", "None") })
thing("BP_Extractor_Electric_C", 41, { IsActive = false, IsEnergyDrill = true, OreInventory = inventory("Iron", "Iron") })
thing("BP_Deep_Mining_Drill_Electric_C", 42, { IsActive = true })
-- Two more generators at the same place, one of them across a border of the map's grid, and one far
-- away at a place whose cell is known from the game's own map. The last one is in somebody's bag.
thing("BP_Generator_C", 30, { bIsDeviceRunning = false, FuelInventory = inventory("None") })
local across = thing("BP_Generator_C", 30, { bIsDeviceRunning = false, FuelInventory = inventory("None") })
across.K2_GetActorLocation = function() return { X = 3000, Y = -10, Z = 0 } end
local far = thing("BP_Generator_C", 0, { bIsDeviceRunning = false, FuelInventory = inventory("None") })
far.K2_GetActorLocation = function() return { X = 344400, Y = 51500, Z = 0 } end
thing("BP_Generator_C", 0, { bIsDeviceRunning = false, FuelInventory = inventory("None") })

-- The tests ---------------------------------------------------------------------------------------
write(SETTINGS, "# mine\r\nTROUGHS = true\r\nDRILLS = true   # keep\r\nRADIUS_M = 100\r\n")
require("main")
check("one slice for the mod", menu.name, "Nearby upkeep")
for _ = 1, 20 do tick() end
check("nothing is read while hidden", queries + scans + #widgets, 0)

choose("board")
check("rows", boardText(), table.concat({
    "Bess | Food 10% | I9 | 10 m", "Biofuel Generator x2 | Stopped, no fuel | I9 | 20 m", "Biofuel Generator | Stopped, no fuel | I8 | 30 m",
    "Deep-Mining Drill | Stopped, no fuel | I9 | 40 m", "Extractor | Stopped, no free slot | I9 | 41 m",
    "Horse | Food 30% | I9 | 7 m", "Nuclear Reactor | Stopped | I9 | 23 m",
    "Water Wheel | Stopped, clogged | I9 | 24 m", "Portable Generator | Switched off | I9 | 22 m" }, "\n"))
check("foot", select(2, boardText()), "Checked 3 tames, 7 generators, 1 wind, water or solar generator, 3 drills within 100 m (1 could not be read)")
check("the way it reads", SLOW and scans > 0 or queries > 0, true)

for _ = 1, 50 do tick() end
bess.kill()
tick(6)
check("a tame that is gone", boardText():find("Bess"), nil)

menuOpen, pc.bShowMouseCursor = true, true
tick(6); check("stays behind the menu", boardText() ~= nil, true)
menuOpen = false
tick(); check("hides behind the game's menus", boardText(), nil)
pc.bShowMouseCursor = false
tick(); check("comes back", boardText() ~= nil, true)

-- The settings window.
choose("settings")
check("window", shown("UPKEEP SETTINGS") ~= nil, true)
check("the menu knows", windowTold, true)
check("has the mouse", pushed, 1)
check("board beside it", boardText() ~= nil, true)
keys[4]()
tick(); tick()
check("drills gone", boardText():find("Drill"), nil)
local MINE = "# mine\r\nTROUGHS = true\r\nDRILLS = false   # keep\r\nRADIUS_M = 100\r\n"
check("saved, the rest untouched", read(SETTINGS):sub(1, #MINE), MINE)
local boxes = {}
for _, w in ipairs(widgets) do if w:GetFullName():find("^CheckBox") then boxes[#boxes + 1] = w end end
check("a box for each group and each range", #boxes, 12)
check("the box follows the key", boxes[4]:IsChecked(), false)
boxes[1]:SetIsChecked(false)
tick(); tick()
check("tames gone", boardText():find("Horse"), nil)
for _, n in ipairs({ 2, 3, 5, 6, 7, 8, 9 }) do keys[n]() end
tick(); tick()
check("all off", select(2, boardText()), "Everything is turned off in the settings")
for n = 1, 9 do keys[n]() end

-- The range.
tick(); tick()
check("100 m is chosen", boxes[10]:IsChecked() and not boxes[11]:IsChecked() and not boxes[12]:IsChecked(), true)
boxes[11]:SetIsChecked(true)
tick(); tick()
check("only one range", boxes[10]:IsChecked() or boxes[12]:IsChecked(), false)
check("500 m", boardText():find("Far | Food 1%%, water 1%% | I9 | 500 m") ~= nil, true)
check("not further", boardText():find("O10"), nil)
boxes[11]:SetIsChecked(false)
tick(); check("the chosen range stays", boxes[11]:IsChecked(), true)
keys[0]()
tick(); tick()
check("full map", boardText():find("Biofuel Generator | Stopped, no fuel | O10 | 3482 m") ~= nil, true)
check("full map, foot", select(2, boardText()), "Checked 3 tames, 8 generators, 1 wind, water or solar generator, 3 drills on the whole map (1 could not be read)")
check("range saved", read(SETTINGS):find("RADIUS_M = 0\r\n", 1, true) ~= nil, true)
host = false; tick(6)
check("a guest is told", select(2, boardText()):match("\n(.*)"), "Placed things more than about 500 m away only show for the host")
host, map = true, "SomewhereNew"; tick(6)
check("no cell on an unknown map", boardText():find("Horse | Food 30%% |  | 7 m") ~= nil, true)
map = "Outpost_002"; tick(6)
check("cells of an outpost", boardText():find("Horse | Food 30%% | C3 | 7 m") ~= nil, true)
map = "Terrain_016"
keys[0]()
tick(); tick()
check("back to 100 m", select(2, boardText()):find("within 100 m") ~= nil, true)
check("F2 belongs to the window", menu.onKey(), true)
tick()
check("closed", shown("UPKEEP SETTINGS"), nil)
check("mouse given back", pushed, 0)
check("F2 opens the menu again", menu.onKey(), false)
choose("settings")
keys.esc(); tick(); tick()
check("Esc closes it", shown("UPKEEP SETTINGS"), nil)
check("all on again", select(2, read(SETTINGS):gsub("= false", "")), 0)

-- Loading a world while the window is open.
choose("settings")
loading = true; tick(); tick()
loading, world, viewport, pushed, pc.bShowMouseCursor = false, 78, {}, 0, false
tick(); tick()
check("board back after loading", boardText() ~= nil, true)
check("window gone after loading", windowTold, false)

-- Everything else ----------------------------------------------------------------------------------
local function clear() for path, o in pairs(objects) do if path:find("^/World/[tb][hu]i") then o.kill() end end end
local function expect(what, want) tick(61); tick(); check(what, boardText(), table.concat(want, "\n")) end
local function energy(network, supply, active, full) return {
    HasConnectedNetwork = function() return network end, HasConnectedNetworkSupply = function() return supply end,
    IsResourceActive = function() return active end, IsConnectedAndReceivingFullFlow = function() return full end } end
keys[1](); choose("settings"); keys[1]()      -- a number does nothing while the window is closed
tick(); keys.esc(); tick(); tick()

clear()
thing("BP_WindTurbine_C", 1, { Powered = false, Sheltered = true }, true)
thing("BP_WindTurbine_C", 2, { Powered = false, Sheltered = false }, false)
thing("BP_WindTurbine_C", 3, { Powered = true, ReducedOutput = true }, true)
thing("BP_SolarPanel_C", 4, { CanSeeSun = false }, true); thing("BP_FlatSolarPanel_C", 5, { CanSeeSun = true }, true)
thing("BP_SolarPanel_C", 6, { CanSeeSun = false }, true)
expect("wind and sun", { "Wind Turbine | Stopped, sheltered from the wind | I9 | 1 m", "Wind Turbine | Switched off | I9 | 2 m",
    "Wind Turbine | Reduced output | I9 | 3 m", "Solar Panel x2 | No sun | I9 | 4 m" })

clear()
local function fridge(m, on, power) return thing("BP_Refrigerator_C", m, { bIsDeviceRunning = on, ItemData = item("Refrigerator") }, on,
    { ResourceComponent = { row = "Refrigerator" }, EnergyComponent = power }) end
fridge(1, true, energy(true, true, true, true)); fridge(2, false, energy(false, false, false, false))
fridge(3, false, energy(true, false, false, false)); fridge(4, true, energy(true, true, true, false))
fridge(5, false, energy(true, true, false, false))
thing("BP_Chair_C", 1, {}); thing("BP_Kitchen_Stove_C", 1, {}, false, { ResourceComponent = { row = "Kitchen_Stove" } })
thing("BP_RainReservior_C", 6, { ItemData = item("Rain_Reservoir") }, nil, { FillableComponent = { StoredUnits = 20000 } })
thing("BP_RainReservior_T3_C", 7, { ItemData = item("Rain_Reservoir_T3") }, nil, { FillableComponent = { StoredUnits = 0 } })
thing("BP_WaterPump_C", 8, { bIsDeviceRunning = false, ItemData = item("Water_Pump") }, true,
    { ResourceComponent = { row = "Water_Pump" }, EnergyComponent = energy(true, false, false, false) })
expect("power and water", { "Refrigerator | Stopped, no power cable | I9 | 2 m", "Refrigerator | Stopped, no power | I9 | 3 m",
    "Metal Rain Reservoir | Water: empty | I9 | 7 m", "Electric Water Pump | Stopped, no power | I9 | 8 m",
    "Refrigerator | Not enough power | I9 | 4 m", "Rain Reservoir | Water 20% | I9 | 6 m", "Refrigerator | Switched off | I9 | 5 m" })
host = false
expect("a guest doesn't know the flow", { "Refrigerator | Stopped, no power cable | I9 | 2 m", "Metal Rain Reservoir | Water: empty | I9 | 7 m",
    "Rain Reservoir | Water 20% | I9 | 6 m", "Electric Water Pump | Stopped | I9 | 8 m",
    "Refrigerator x2 | Switched off | I9 | 3 m" })
host = true

clear()
-- As in the real game: the fuel is in the inventory component, and the generator's own field is empty.
local function burner(class, m, row, active, info, inv, now_) return thing(class, m, { bIsDeviceRunning = active, ItemData = item(class:sub(4, -3)) }, active, {
    GeneratorComponent = { row = row, bGeneratorActive = active, CurrentTransmutationItem = item(now_ or "None") },
    InventoryComponent = { OwnedBehaviours = list({ inventory("None"), inv }) } }), rawset(inv, "InventoryInfoRowHandle", { RowName = str(info) }) end
local can = "Jerrycan:10="
local gen = burner("BP_Generator_C", 1, "Kit_Generator_Energy_Generator", true, "Fuel_Biofuel", inventory(can .. 8000))
burner("BP_Generator_C", 2, "Kit_Generator_Energy_Generator", true, "Fuel_Biofuel", inventory(can .. 1000))
burner("BP_Generator_C", 3, "Kit_Generator_Energy_Generator", false, "Fuel_Biofuel", inventory(can .. 0))
burner("BP_Campfire_C", 4, "Basic_Energy_Generator", true, "Fuel_Any", inventory("Wood:7=20", "None"), "Wood:9=75000")
burner("BP_Campfire_C", 5, "Basic_Energy_Generator", false, "Fuel_Any", inventory("Wood:7=20"))
burner("BP_Uranium_Generator_C", 6, "Uranium_Generator", true, "Fuel_Uranium_Rod", inventory("None"), "Uranium_Rod:9=54000")
burner("BP_Smoker_T3_C", 7, "Smoker_T3", true, "Smoker_T3_Fuel", inventory("Charcoal:7=2", "Coal_Ore:7=1"))
burner("BP_Brazier_C", 8, "Wood_Torch_Generator", true, "Fuel_Any", inventory("Unheard_Of:7=2"))
expect("fuel", { "Generator x2 | Fuel 10%, about 25 min | I9 | 1 m", "Generator | Stopped, no fuel | I9 | 3 m",
    "Smoker | Fuel x3, about 6 min | I9 | 7 m", "Campfire | Wood x20, about 20 min | I9 | 4 m",
    "Nuclear Reactor | Last fuel, about 1 h 30 min | I9 | 6 m" })
clear()
-- An alteration makes this one burn a quarter slower. The board notices after a minute.
local pit = inventory("Coal_Ore:7=1")
burner("BP_Firepit_C", 1, "Basic_Energy_Generator", true, "Fuel_Any", pit, "Coal_Ore:9=600000")
tick(6); tick(1)
check("by the tables", boardText(), "Firepit | Coal Ore x1, about 8 min | I9 | 1 m")
local comp = nil      -- the newest one
for path, o in pairs(objects) do
    if path:find("^part") and o:GetFullName():find("^GeneratorComponent") and (not comp or o:GetAddress() > comp:GetAddress()) then comp = o end
end
for second = 1, 70 do
    comp.CurrentTransmutationItem = item("Coal_Ore:9=" .. 600000 - second * 1875)
    tick(0.9); tick(0.1)
end
check("by what it really burns", boardText(), "Firepit | Coal Ore x1, about 9 min | I9 | 1 m")
burner("BP_Brazier_C", 8, "Wood_Torch_Generator", true, "Fuel_Any", inventory("Unheard_Of:7=2"))
tick(6); tick(1)
check("a fuel that isn't known", select(2, boardText()):find("(1 could not be read)", 1, true) ~= nil, true)

clear()
local function worn(folder, class, m, health, max, name) return thing(class, m, { folder = folder, ItemData = name and item(name),
    ActorState = object("State", "state" .. addresses, { Health = health, MaxHealth = max }) }) end
worn("thing", "BP_Chair_C", 1, 999, 1000, "Wood_Chair"); worn("thing", "BP_Chair_C", 2, 1000, 1000, "Wood_Chair")
worn("thing", "BP_Chair_C", 3, 300, 1000, "Wood_Chair"); worn("thing", "BP_Bunker_Prop_C", 1, 5, 10)
worn("thing", "BP_Odd_Thing_C", 4, 1, 1000)
for m = 1, 30 do worn("building", "BP_Building_Wall_C", 10 + m, 1000 - m * 10, 1000) end
worn("building", "BP_Building_Wall_C", 9, 1000, 1000)
local wide = "Building pieces x30 | Durability 70%% | I9 | 11 m"
expect("durability", { "Odd Thing | Durability 1% | I9 | 4 m", "Wooden Chair x2 | Durability 30% | I9 | 1 m",
    (wide:gsub("%%%%", "%%")) })
-- The durability limit: the slider changes both rows and the board, without reading the base again.
choose("settings")
local limit = nil
for _, w in ipairs(widgets) do if w:GetFullName():find("^Slider") then limit = w end end
local function slideTo(percent) limit:SetValue((percent - 5) / 95); tick(); tick() end
check("starts at 100%", limit:GetValue(), 1)
local reads = queries + scans
slideTo(91)
local window = shown("UPKEEP SETTINGS")
check("both rows say it", select(2, window:gsub("below 90%% durability", "")), 2)
check("the slider says it", window:find("Durability limit | 90%", 1, true) ~= nil, true)
check("saved", read(SETTINGS):find("DURABILITY = 90", 1, true) ~= nil, true)
check("only what is below 90%", boardText(), "Odd Thing | Durability 1% | I9 | 4 m\nWooden Chair | Durability 30% | I9 | 3 m\n"
    .. "Building pieces x20 | Durability 70% | I9 | 21 m")
slideTo(30)
check("not at the limit itself", boardText(), "Odd Thing | Durability 1% | I9 | 4 m")
check("building pieces weren't read again", queries + scans - reads <= 4, true)
slideTo(100)
check("everything again", boardText():find("Wooden Chair x2 | Durability 30% | I9 | 1 m\n" .. (wide:gsub("%%%%", "%%")), 1, true) ~= nil, true)
keys.esc(); tick(); tick()

if not SLOW then      -- a big base: the list alone takes longer than a step should, and reading takes time
    for m = 1, 400 do worn("building", "BP_Building_Wall_C", 50, 500, 1000) end
    local clock, before = 0, queries
    os.clock = function() clock = clock + 0.0005; return now + clock end
    listCost = 0.02
    tick(61)
    check("not finished in one step", queries - before, 2)
    check("the old rows stay meanwhile", boardText():find(wide) ~= nil, true)
    for _ = 1, 15 do tick() end
    check("finished soon after", boardText():find("Building pieces x430 | Durability 50%", 1, true) ~= nil, true)
    os.clock, listCost = function() return now end, 0
end
keys[9]()
for path, o in pairs(objects) do if path:find("^/World/building") then o.kill() end end
expect("gone", { "Odd Thing | Durability 1% | I9 | 4 m", "Wooden Chair x2 | Durability 30% | I9 | 1 m" })

for path, o in pairs(objects) do if path:find("^/World/thing") then o.kill() end end
tick(6)
check("machines that are gone", boardText():find("enerator"), nil)
check("lookups of deleted objects", lostLookups, 0)
choose("board")
check("hidden", boardText(), nil)
for _, l in ipairs(logs) do
    if l:find("error") or l:find("failed") or l:find("could not") then error("logged: " .. l) end
end
io.stdout:write("board tests passed" .. (SLOW and " with the slow way of reading" or "") .. "\n")
