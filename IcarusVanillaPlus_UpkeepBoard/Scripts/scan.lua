-- Reads nearby tames, troughs, crop plots and drills into plain Lua tables.
-- Read-only: it only looks at values the game has already sent to this PC.
-- A value that can't be read stays nil ("unknown"), so it never causes a false alarm.

local Scan = { log = function(_) end }

-- Class name prefix -> what it is. The first match wins.
local KINDS = {
    { "^BP_Pet_Bowl_Food",     "food",  "Pet food bowl" },
    { "^BP_%a+Bowl_Food",      "food",  "Pet food bowl" },
    { "^BP_Pet_Bowl_Water",    "water", "Pet water bowl" },
    { "^BP_%a+Bowl_Water",     "water", "Pet water bowl" },
    { "^BP_Food_Trough",       "food",  "Food trough" },
    { "^BP_Water_Trough",      "water", "Water trough" },
    { "^BP_Crop_Plot",         "crop",  "Crop plot" },
    { "^BP_PlanterBox",        "crop",  "Planter box" },
    { "^BP_Deep_Mining_Drill", "drill", "Deep mining drill" },
    { "^BP_Deep_Mining_Ice",   "drill", "Ice borer" },
    { "^BP_Extractor",         "drill", "Extractor" },
    { "^BP_Exotic_Harvester",  "drill", "Exotic harvester" },
    { "^BP_Exotic_Uranium_Collector", "drill", "Uranium collector" },
}

function Scan.classify(cls)
    for _, k in ipairs(KINDS) do
        if cls:find(k[1]) then return k[2], k[3] end
    end
    return nil
end

local function valid(o) return o ~= nil and o.IsValid ~= nil and o:IsValid() end

-- These belong to the game's own code, so they exist as long as the game runs.
local TAMES, DEPLOYABLES = "/Script/Icarus.IcarusMountCharacter", "/Script/Icarus.Deployable"
local function engineObject(path)
    local o = StaticFindObject(path)
    if not valid(o) then error("missing " .. path) end
    return o
end

-- The game's own list of the living actors of a class in the current world. Asked for again on
-- every read and never kept: looking up an object the game has deleted by its old name freezes
-- the game for about 50 ms each time, and a kept reference could point to freed memory.
local function living(context, classPath)
    local out = {}
    engineObject("/Script/Engine.Default__GameplayStatics"):GetAllActorsOfClass(context, engineObject(classPath), out)
    return out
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

local logged = {}
local function debugOnce(cls, rec)
    if not Scan.debug or logged[cls] then return end
    logged[cls] = true
    local parts = {}
    for k, v in pairs(rec) do
        if type(v) == "table" then v = "{" .. table.concat(v, " ") .. "}" end
        parts[#parts + 1] = k .. "=" .. tostring(v)
    end
    table.sort(parts)
    Scan.log("first " .. cls .. ": " .. table.concat(parts, ", "))
end

------------------------------------------------------------------------------
-- Inventories
------------------------------------------------------------------------------

-- Used and total slots. nil when the slots have not been sent to this PC.
local function slotUse(inv)
    local used, total = 0, 0
    local ok = pcall(function()
        inv.Slots.Slots:ForEach(function(_, elem)
            total = total + 1
            local item = elem:get().ItemData.ItemStaticData.RowName:ToString()
            if item ~= "None" and item ~= "" then used = used + 1 end
        end)
    end)
    if ok and total > 0 then return used, total end
    return nil
end

-- Used and total slots over every inventory of an object.
local function allSlotUse(a)
    local comp = object(a, "InventoryComponent")
    if not comp then return nil end
    local used, total = nil, nil
    pcall(function()
        comp.OwnedBehaviours:ForEach(function(_, elem)
            local inv = elem:get()
            if not valid(inv) then return end
            local u, t = slotUse(inv)
            if u then used, total = (used or 0) + u, (total or 0) + t end
        end)
    end)
    return used, total
end

------------------------------------------------------------------------------
-- One reader per kind. Each fills in the record it is given.
------------------------------------------------------------------------------
local readers = {}

function readers.food(a, r)
    r.filled = bool(a, "TroughContainsFood")
    if r.filled == nil then
        -- The powered trough has no "contains food" flag, so look at its slots.
        r.powered = bool(a, "HasEnergy")
        local used = allSlotUse(a)
        if used then r.filled = used > 0 end
    end
end

function readers.water(a, r)
    r.filled = bool(a, "TroughContainsWater")
    r.rawFill = num(a, "Fill%")   -- logged only, until its scale is confirmed in game
end

function readers.crop(a, r)
    r.wet = bool(a, "SoilWet")
    r.states = {}
    local function add(c)
        if not valid(c) then return end
        local s = num(c, "CurrentGrowthState")
        if not s then return end
        r.states[#r.states + 1] = s
        r.crop = r.crop or text(function() return c.CurrentSeed.RowName end)
    end
    pcall(function() a.Cultivations:ForEach(function(key) add(key:get()) end) end)
end

function readers.drill(a, r)
    r.running = bool(a, "IsActive")
    if r.running ~= false then return end
    local fuel, ore = object(a, "FuelInventory"), object(a, "OreInventory")
    if fuel and bool(a, "IsEnergyDrill") ~= true then
        local used = slotUse(fuel)
        if used then r.noFuel = used == 0 end
    end
    if ore then
        local used, total = slotUse(ore)
        if used then r.full = used == total end
    end
end

local function speciesName(cls)
    local n = cls:gsub("_C$", ""):gsub("^BP_", ""):gsub("^Mount_", ""):gsub("^Tamed?_", "")
    return (n:gsub("_", " "))
end

local function readTame(a, cls, r)
    if cls:find("SpeederBike", 1, true) then return false end   -- a mount to the game, but it needs no care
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

local function collect(context, key, classPath, px, py, pz, radiusCm, list, fill)
    for _, elem in ipairs(living(context, classPath)) do
        local ok, err = pcall(function()
            local a = elem:get()
            if not valid(a) then return end
            local l = a:K2_GetActorLocation()
            local dx, dy, dz = l.X - px, l.Y - py, l.Z - pz
            local d2 = dx * dx + dy * dy + dz * dz
            if d2 > radiusCm * radiusCm then return end
            local cls = a:GetClass():GetFName():ToString()
            local r = { dist = math.floor(math.sqrt(d2) / 100 + 0.5) }
            if fill(a, cls, r) == false then return end
            debugOnce(cls, r)
            list[#list + 1] = r
        end)
        if not ok and not logged["!" .. key] then
            logged["!" .. key] = true
            Scan.log("could not read one of the " .. key .. ": " .. tostring(err))
        end
    end
end

-- context: any object in the current world. want: { tame=bool, food=bool, water=bool, crop=bool, drill=bool }
function Scan.nearby(context, px, py, pz, radiusM, want)
    local list, radiusCm = {}, radiusM * 100
    if want.tame then
        collect(context, "tames", TAMES, px, py, pz, radiusCm, list, function(a, cls, r)
            r.kind = "tame"
            return readTame(a, cls, r)
        end)
    end
    if want.food or want.water or want.crop or want.drill then
        collect(context, "things", DEPLOYABLES, px, py, pz, radiusCm, list, function(a, cls, r)
            r.kind, r.name = Scan.classify(cls)
            if not r.kind or not want[r.kind] then return false end
            readers[r.kind](a, r)
        end)
    end
    return list
end

return Scan
