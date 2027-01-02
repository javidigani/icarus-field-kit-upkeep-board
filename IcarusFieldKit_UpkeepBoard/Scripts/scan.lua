-- Reads tames, machines and everything else that is placed into plain Lua tables.
-- Read-only: it only looks at values the game has already sent to this PC.
-- A value that can't be read stays nil ("unknown"), so it never causes a false alarm.

local Data = require("data")

local Scan = { log = function(_) end }

-- Class name prefix -> what it is. The first match wins. The name is only used when the game's own
-- name for it isn't known. Other machines are recognized by what they are connected to (Data.USES).
local KINDS = {
    { "^BP_Generator_",             "generator", "Biofuel Generator" },
    { "^BP_Portable_Generator",     "generator", "Portable Generator" },
    { "^BP_Crude_Oil_Power_Gen",    "generator", "Crude Oil Generator" },
    { "^BP_Uranium_Generator",      "generator", "Nuclear Reactor" },
    { "^BP_WaterWheel_Generator",   "nature", "Water Wheel" },
    { "^BP_WindTurbine",            "nature", "Wind Turbine" },
    { "^BP_Windmill",               "nature", "Windmill" },
    { "^BP_SolarPanel",             "nature", "Solar Panel" },
    { "^BP_FlatSolarPanel",         "nature", "Flat Solar Panel" },
    { "^BP_Deep_Mining_Drill",      "drill", "Deep-Mining Drill" },
    { "^BP_Deep_Mining_Ice_Borer",  "drill", "Ice Borer" },
    { "^BP_Extractor",              "drill", "Extractor" },
    { "^BP_Exotic_Harvester",       "drill", "Exotic Harvester" },
    { "^BP_Exotic_Uranium_Collector", "drill", "Uranium Collector" },
    { "^BP_WaterPump",              "water", "Electric Water Pump" },
    { "^BP_Biofuel_WaterPump",      "water", "Biofuel Water Pump" },
    { "^BP_Water_Borer",            "water", "Water Borer" },
    { "^BP_RainReservior",          "water", "Rain Reservoir" },      -- the game's spelling
    { "^BP_Well_C",                 "water", "Well" },
    { "^BP_Water_Barrel",           "water", "Water Barrel" },
    { "^BP_Portable_Tank_Water",    "water", "Water Tank" },
    { "^BP_Water_Tank",             "water", "Water Tank" },
    { "^BP_Battery_Shelf",          "powered", "Battery Rack" },
}
-- Part of the landscape, not placed by a player.
local SCENERY = { "^BP_Bunker_", "^BP_Prop_", "_Deposit", "_Dead_" }

function Scan.classify(cls)
    for _, k in ipairs(KINDS) do
        if cls:find(k[1]) then return k[2], k[3] end
    end
    return nil
end

local function scenery(cls)
    for _, s in ipairs(SCENERY) do if cls:find(s) then return true end end
    return false
end

local function valid(o) return o ~= nil and o.IsValid ~= nil and o:IsValid() end

-- These belong to the game's own code, so they exist as long as the game runs.
local TAMES, DEPLOYABLES, BUILDINGS = "IcarusMountCharacter", "Deployable", "BuildingBase"
local function engineObject(path)
    local o = StaticFindObject(path)
    if not valid(o) then error("missing " .. path) end
    return o
end

-- The game's own list of the living actors of a class in the current world: a function that gives
-- one of them by its number, and how many there are.
local function ask(context, classPath)
    local out = {}
    engineObject("/Script/Engine.Default__GameplayStatics"):GetAllActorsOfClass(context, engineObject(classPath), out)
    return function(i) return out[i]:get() end, #out
end

-- nil until tried. True when that list can't be used and every object has to be looked through
-- instead. That is slow, so the board is then read less often.
Scan.slow = nil

-- Tries the list with a class that always has an actor: the player's own controller.
local function try(context)
    local ok, err = pcall(function()
        local get, n = ask(context, "/Script/Engine.PlayerController")
        for i = 1, n do
            if get(i):GetAddress() == context:GetAddress() then return end
        end
        error("the list doesn't hold the player's controller")
    end)
    Scan.slow = not ok
    Scan.log(ok and "actor lists: from the game" or "actor lists: full scan, because: " .. tostring(err))
end

-- Asked for again on every read and never kept: looking up an object the game has deleted by its
-- old name freezes the game for about 50 ms, and a kept reference could point to freed memory.
local function living(context, class)
    if Scan.slow == nil then try(context) end
    if Scan.slow then
        local all = FindAllOf(class) or {}
        return function(i) return all[i] end, #all
    end
    return ask(context, "/Script/Icarus." .. class)
end

-- Typed reads. UE4SS returns an empty object, not nil, for a field a class lacks.
local function read(o, field, want)
    local ok, v = pcall(function() return o[field] end)
    if ok and type(v) == want then return v end
    return nil
end
local function bool(o, f) return read(o, f, "boolean") end
local function num(o, f) return read(o, f, "number") end
local function object(o, f)
    local ok, v = pcall(function() return o[f] end)
    if ok and valid(v) then return v end
    return nil
end
local function text(get)
    local ok, s = pcall(function() return get():ToString() end)
    if ok and type(s) == "string" and s ~= "" and s ~= "None" then return s end
    return nil
end

-- The component of an object that is of a class, or nil.
local function component(a, class)
    local ok, c = pcall(function() return a:GetComponentByClass(engineObject("/Script/Icarus." .. class)) end)
    if ok and valid(c) then return c end
    return nil
end
-- The row of the game's data tables that a component got its values from.
local function rowOf(c) return c and text(function() return c.DataRowHandle.RowName end) end
-- What a function of the game answers, when that is yes or no.
local function answer(c, name)
    local ok, v = pcall(function() return c[name](c) end)
    if ok and type(v) == "boolean" then return v end
    return nil
end

local logged = {}
local function describe(v)
    if type(v) ~= "table" then return tostring(v) end
    local parts = {}
    for k, x in pairs(v) do parts[#parts + 1] = k .. "=" .. describe(x) end
    table.sort(parts)
    return "{" .. table.concat(parts, ", ") .. "}"
end
local function debugOnce(cls, rec)
    local key = cls .. (rec.running == false and " stopped" or rec.fuel and " burning" or "")
    if not Scan.debug or logged[key] then return end
    logged[key] = true
    Scan.log("first " .. key .. ": " .. describe(rec):sub(2, -2))
end

------------------------------------------------------------------------------
-- Inventories
------------------------------------------------------------------------------

local STACK, UNITS_LEFT, FILLED = 7, 9, 10      -- EDynamicItemProperties

-- The game's name for the kind of item, and its numbers by property. nil for an empty slot.
local function itemOf(data)
    local item = data.ItemStaticData.RowName:ToString()
    if item == "None" or item == "" then return nil end
    local numbers = {}
    data.ItemDynamicData:ForEach(function(_, p)
        local property = p:get()
        numbers[property.PropertyType] = property.Value
    end)
    return item, numbers
end

-- The inventories of a machine: the one for its fuel, and the others.
local function inventoriesOf(a)
    local fuel, others = nil, {}
    pcall(function()
        component(a, "InventoryComponent").OwnedBehaviours:ForEach(function(_, elem)
            local inv = elem:get()
            if not valid(inv) then return end
            local name = text(function() return inv.InventoryInfoRowHandle.RowName end) or ""
            if name:find("Fuel") then fuel = fuel or inv else others[#others + 1] = inv end
        end)
    end)
    return fuel or object(a, "FuelInventory"), others
end

-- What is in an inventory: { { item, numbers }, ... } and the number of slots. nil when the slots
-- have not been sent to this PC.
local function itemsIn(inv)
    local items, total = {}, 0
    local ok = pcall(function()
        inv.Slots.Slots:ForEach(function(_, elem)
            total = total + 1
            local item, numbers = itemOf(elem:get().ItemData)
            if item then items[#items + 1] = { item, numbers } end
        end)
    end)
    if ok and total > 0 then return items, total end
    return nil
end

------------------------------------------------------------------------------
-- Machines
------------------------------------------------------------------------------

-- The switch of a machine, and whether it gets the electricity and water it needs.
-- uses: "E", "W" or both. host: only the host knows how much flows; others get the connections.
local NETWORKS = { E = { "EnergyComponent", "power" }, W = { "WaterComponent", "piped" } }
local function readSupply(a, r, uses, host)
    local switch = component(a, "ResourceComponent")
    if switch then r.on = bool(switch, "bDeviceTurnedOn") end
    for letter in (uses or ""):gmatch(".") do
        local n = NETWORKS[letter]
        local c = component(a, n[1])
        if c then
            if answer(c, "HasConnectedNetwork") == false then r[n[2]] = "unconnected"
            elseif host and answer(c, "HasConnectedNetworkSupply") == false then r[n[2]] = "none"
            elseif host and r.on and answer(c, "IsResourceActive") and answer(c, "IsConnectedAndReceivingFullFlow") == false then
                r[n[2]] = "low"
            end
        end
    end
end

-- Whether the fuel is gone. nil for machines without a place for fuel, or when it can't be read.
local function outOfFuel(a)
    local fuel, others = inventoriesOf(a)
    local items = fuel and itemsIn(fuel)
    if not items then return nil, others end
    for _, i in ipairs(items) do
        if not Data.CONTAINERS[i[1]] or (i[2][FILLED] or 0) > 0 then return false, others end
    end
    return true, others      -- nothing there, or only empty cans
end

local readers = {}

function readers.generator(a, r)
    r.running = bool(a, "bIsDeviceRunning")
    if r.running == false then r.noFuel = (outOfFuel(a)) end
end

function readers.drill(a, r)
    r.running = bool(a, "IsActive")
    if r.running ~= false then return end
    local noFuel, others = outOfFuel(a)
    if bool(a, "IsEnergyDrill") ~= true then r.noFuel = noFuel end
    local ore = object(a, "OreInventory") or others[1]
    local items, total = itemsIn(ore)
    if items then r.full = #items == total end
end

function readers.nature(a, r, cls)
    if cls:find("SolarPanel") then
        r.sun = bool(a, "CanSeeSun")
        r.running = r.sun
    elseif cls:find("WaterWheel") then
        r.running = bool(a, "bIsDeviceRunning")
        if r.running == false then r.clogged = answer(a, "IsClogged") end
    else
        r.running = bool(a, "Powered")
        r.sheltered, r.reduced = bool(a, "Sheltered"), bool(a, "ReducedOutput")
    end
end

-- How full something is that stores water or electricity.
local function readStore(a, r, item)
    local store = Data.STORES[item]
    local c = store and component(a, "FillableComponent")
    local units = c and num(c, "StoredUnits")
    if units then r.stored, r.storedMax, r.storedWhat = units, store[2], store[1] end
end

function readers.water(a, r, _, item)
    r.running = bool(a, "bIsDeviceRunning")
    if r.running == false then r.noFuel = (outOfFuel(a)) end
    readStore(a, r, item)
end

function readers.powered(a, r, _, item)
    r.running = bool(a, "bIsDeviceRunning")
    readStore(a, r, item)
end

-- How fast things really burn. The game's tables have a rate for each kind, but an alteration such
-- as "Efficiency" slows a single one down, so the real rate is worked out from what goes missing
-- while the board is open.
local MEASURE_SECONDS, FORGET_SECONDS = 60, 20
local burning = {}      -- by address: { cls, first units and time, last units and time }
-- time: of the game, which stands still while it is paused.
local function burnRate(a, cls, units, time, rate)
    if not time then return rate end
    local key = a:GetAddress()
    local b = burning[key]
    if not b or b.cls ~= cls or units > b.last or time < b.seen or time - b.seen > FORGET_SECONDS then
        burning[key] = { cls = cls, units = units, at = time, last = units, seen = time }
        return rate
    end
    b.last, b.seen = units, time
    if time - b.at < MEASURE_SECONDS or units >= b.units then return rate end
    local real = (b.units - units) / (time - b.at)
    if Scan.debug and not logged["burn " .. cls] then
        logged["burn " .. cls] = true
        Scan.log(string.format("%s burns %.3f units a second, expected %.3f", cls, real, rate))
    end
    return real
end

-- For everything that burns fuel: what is left and for how long.
local function readFuel(a, r, cls, time)
    local c = component(a, "GeneratorComponent")
    local rate = Data.BURN[rowOf(c) or ""]
    if not rate or bool(c, "bGeneratorActive") ~= true then return end
    local f = {}
    r.fuel = f
    local inv = inventoriesOf(a)
    local items = inv and itemsIn(inv)
    if not items then return end
    local units, level, max = 0, 0, 0
    local kinds, one, count = 0, nil, 0
    for _, i in ipairs(items) do
        local item, numbers = i[1], i[2]
        local holds, each = Data.CONTAINERS[item], Data.UNITS[item]
        if holds then
            local filled = numbers[FILLED] or 0
            units, level, max = units + filled, level + filled, max + holds
        elseif each then
            local n = numbers[STACK] or 1
            units = units + n * each
            if one ~= item then kinds, one = kinds + 1, item end
            count = count + n
        else
            return      -- a fuel this mod doesn't know
        end
    end
    -- What is burning now has already left the slots.
    pcall(function()
        local item, numbers = itemOf(c.CurrentTransmutationItem)
        if item and Data.UNITS[item] then units = units + (numbers[UNITS_LEFT] or 0) end
    end)
    f.seconds = units / burnRate(a, cls, units, time, rate)
    if max > 0 then f.level = level / max end
    if count > 0 then f.count, f.item = count, kinds == 1 and Scan.nameOf(one) or "Fuel" end
end

-- The condition of something, when it isn't like new. nil when it is, or when it isn't known.
local function damage(a)
    local st = object(a, "ActorState")
    local health, max = st and num(st, "Health"), st and num(st, "MaxHealth")
    if health and max and max > 0 and health > 0 and health < max then return { health, max } end
    return nil
end

------------------------------------------------------------------------------
-- Names
------------------------------------------------------------------------------

-- The game's name for an item, from its row in the game's tables.
function Scan.nameOf(row) return Data.NAMES[row] or (row:gsub("_", " ")) end

local function classToName(cls)
    return (cls:gsub("_C$", ""):gsub("^BP_", ""):gsub("_", " "))
end

local function speciesName(cls)
    local n = cls:gsub("_C$", ""):gsub("^BP_", ""):gsub("^Mount_", ""):gsub("^Tamed?_", "")
    return (n:gsub("_", " "))
end

local function readTame(a, cls, r)
    if bool(a, "bIsWildTame") then return false end
    local st = object(a, "ActorState")
    if st and num(st, "CurrentAliveState") == 1 then return false end   -- dead
    r.name = text(function() return a.MountName end) or speciesName(cls)
    if st then
        r.food, r.maxFood = num(st, "FoodLevel"), num(st, "MaxFood")
        r.water, r.maxWater = num(st, "WaterLevel"), num(st, "MaxWater")
        r.health, r.maxHealth = num(st, "Health"), num(st, "MaxHealth")
    end
    return true
end

------------------------------------------------------------------------------

-- The square of the game's own map grid, such as "O10": 504 m wide, letters along X from the
-- west, numbers along Y from the north. nil on a map whose size isn't known.
local CELL = 50400
local HALF_SIZE = { { "^Outpost_013", 151200 }, { "^Outpost_", 100800 }, { "^Terrain_", 403200 } }
local function cellAt(map, x, y)
    for _, h in ipairs(HALF_SIZE) do
        if map:find(h[1]) then
            local column, row = (x + h[2]) // CELL, (y + h[2]) // CELL
            local last = 2 * h[2] // CELL - 1
            if column < 0 or row < 0 or column > last or row > last then return nil end
            return string.char(65 + math.floor(column)) .. math.floor(row + 1)
        end
    end
    return nil
end

-- Fills in the record of one deployable. Returns false when there is nothing to say about it.
-- k: what is known about its class, shared by all of the class in one read.
local function readThing(a, k, r, job, host)
    local want = job.want
    if not k.checked then
        k.checked = true
        k.uses = Data.USES[rowOf(component(a, "ResourceComponent")) or ""]
        k.kind = k.kind or k.uses and "powered"
        k.burns = Data.BURN[rowOf(component(a, "GeneratorComponent")) or ""] ~= nil
    end
    local item = nil
    if k.kind and want[k.kind] then
        r.kind = k.kind
        item = text(function() return a.ItemData.ItemStaticData.RowName end)
        readers[k.kind](a, r, k.cls, item)
        if r.kind ~= "nature" or r.running == false then readSupply(a, r, k.uses, host) end
    end
    if want.fuel and k.burns then readFuel(a, r, k.cls, job.time) end
    if want.damage then r.damage = damage(a) end
    if not (r.kind or r.fuel or r.damage) then return false end
    item = item or text(function() return a.ItemData.ItemStaticData.RowName end)
    r.name = item and Scan.nameOf(item) or k.name or classToName(k.cls)
end

local function readBuilding(a, _, r)
    r.damage = damage(a)
    r.name, r.building = "Building pieces", true
    return r.damage ~= nil
end

local function readMount(a, k, r)
    r.kind = "tame"
    return readTame(a, k.cls, r)
end

-- One object. known: what has been found out about each class in this read, by class.
local function readOne(a, pass, job, host)
    if not valid(a) then return end
    local c = a:GetClass()
    local address = c:GetAddress()
    local k = pass.known[address]
    if not k then
        local cls = c:GetFName():ToString()
        k = { cls = cls, skip = pass.skip(cls) }
        k.kind, k.name = Scan.classify(cls)
        pass.known[address] = k
    end
    if k.skip then return end
    local r = {}
    if pass.fill(a, k, r, job, host) == false then return end
    local l, where = a:K2_GetActorLocation(), job.where
    if l.X == 0 and l.Y == 0 and l.Z == 0 then return end   -- packed up in an inventory
    local dx, dy, dz = l.X - where.x, l.Y - where.y, l.Z - where.z
    local d2 = dx * dx + dy * dy + dz * dz
    if where.radius and d2 > where.radius * where.radius then return end
    r.dist, r.cell = math.floor(math.sqrt(d2) / 100 + 0.5), cellAt(where.map, l.X, l.Y)
    if not pass.quiet then debugOnce(k.cls, r) end
    job.list[#job.list + 1] = r
end

local MIN_ITEMS = 50      -- a step always gets this far, however slow the PC is
local MACHINES = { "generator", "nature", "drill", "water", "powered", "fuel", "damage" }

-- Starts a read. where: { x, y, z, map = name of the map, radius = in cm, or nil for the whole map }.
-- want: which of tame, generator, nature, drill, water, powered, fuel, damage and buildings to read.
function Scan.start(where, want)
    local job = { where = where, want = want, list = {}, passes = {} }
    local function add(name, class, fill, skip, quiet)
        job.passes[#job.passes + 1] = { name = name, class = class, fill = fill, skip = skip, quiet = quiet, at = 1, known = {} }
    end
    -- A speeder bike is a mount to the game, but it needs no care.
    if want.tame then add("tames", TAMES, readMount, function(cls) return cls:find("SpeederBike", 1, true) end) end
    for _, m in ipairs(MACHINES) do
        if want[m] then add("things", DEPLOYABLES, readThing, scenery); break end
    end
    if want.buildings then add("building pieces", BUILDINGS, readBuilding, scenery, true) end
    return job
end

-- Goes on with a read until it is done or the time is up, so that a big base doesn't cost one long
-- frame. Returns true when it is done; the records are then in job.list. context: the player's
-- controller. host: whether this PC runs the world.
function Scan.step(context, job, host, seconds)
    local started = os.clock()
    local ok, time = pcall(function()
        return engineObject("/Script/Engine.Default__GameplayStatics"):GetTimeSeconds(context)
    end)
    job.time = ok and type(time) == "number" and time or nil
    while job.passes[1] do
        local pass = job.passes[1]
        -- The list is asked for again in every step, because objects may be gone by now. In a big
        -- base the list alone takes a while, so then as much time goes to reading what is on it.
        local before = os.clock()
        local get, n = living(context, pass.class)
        local now = os.clock()
        local stop, from = math.max(started + seconds, now + (now - before)), pass.at
        while pass.at <= n do
            local ok, err = pcall(function() readOne(get(pass.at), pass, job, host) end)
            if not ok and not logged["!" .. pass.name] then
                logged["!" .. pass.name] = true
                Scan.log("could not read one of the " .. pass.name .. ": " .. tostring(err))
            end
            pass.at = pass.at + 1
            if not Scan.slow and pass.at - from >= MIN_ITEMS and os.clock() >= stop and pass.at <= n then return false end
        end
        table.remove(job.passes, 1)
    end
    return true
end

return Scan
