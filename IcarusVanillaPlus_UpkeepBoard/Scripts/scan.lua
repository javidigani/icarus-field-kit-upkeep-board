-- Reads nearby tames, generators and drills into plain Lua tables.
-- Read-only: it only looks at values the game has already sent to this PC.
-- A value that can't be read stays nil ("unknown"), so it never causes a false alarm.

local Scan = { log = function(_) end }

-- Class name prefix -> what it is. The first match wins.
local KINDS = {
    { "^BP_Generator_",             "generator", "Generator" },
    { "^BP_Portable_Generator",     "generator", "Portable generator" },
    { "^BP_Crude_Oil_Power_Gen",    "generator", "Oil generator" },
    { "^BP_Uranium_Generator",      "generator", "Uranium generator" },
    { "^BP_WaterWheel_Generator",   "generator", "Water wheel" },
    { "^BP_Deep_Mining_Drill",      "drill", "Deep mining drill" },
    { "^BP_Deep_Mining_Ice_Borer",  "drill", "Ice borer" },
    { "^BP_Extractor",              "drill", "Extractor" },
    { "^BP_Exotic_Harvester",       "drill", "Exotic harvester" },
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
local TAMES, DEPLOYABLES = "IcarusMountCharacter", "Deployable"
local function engineObject(path)
    local o = StaticFindObject(path)
    if not valid(o) then error("missing " .. path) end
    return o
end

-- The game's own list of the living actors of a class in the current world.
local function ask(context, classPath)
    local out, actors = {}, {}
    engineObject("/Script/Engine.Default__GameplayStatics"):GetAllActorsOfClass(context, engineObject(classPath), out)
    for i, elem in ipairs(out) do actors[i] = elem:get() end
    return actors
end

-- nil until tried. True when that list can't be used and every object has to be looked through
-- instead. That is slow, so the board is then read less often.
Scan.slow = nil

-- Tries the list with a class that always has an actor: the player's own controller.
local function try(context)
    local ok, err = pcall(function()
        for _, a in ipairs(ask(context, "/Script/Engine.PlayerController")) do
            if a:GetAddress() == context:GetAddress() then return end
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
    if Scan.slow then return FindAllOf(class) or {} end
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

local logged = {}
local function debugOnce(cls, rec)
    local key = cls .. (rec.running == false and " stopped" or "")
    if not Scan.debug or logged[key] then return end
    logged[key] = true
    local parts = {}
    for k, v in pairs(rec) do
        if type(v) == "table" then v = "{" .. table.concat(v, " ") .. "}" end
        parts[#parts + 1] = k .. "=" .. tostring(v)
    end
    table.sort(parts)
    Scan.log("first " .. key .. ": " .. table.concat(parts, ", "))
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

------------------------------------------------------------------------------
-- One reader per kind. Each fills in the record it is given.
------------------------------------------------------------------------------
local readers = {}

-- Whether the switch of a machine is on.
local function switchedOn(a)
    local ok, comp = pcall(function() return a:GetComponentByClass(engineObject("/Script/Icarus.ResourceComponent")) end)
    if ok and valid(comp) then return bool(comp, "bDeviceTurnedOn") end
    return nil
end

-- True or false when the fuel slots could be read. nil for machines without them.
local function outOfFuel(a)
    local fuel = object(a, "FuelInventory")
    local used = fuel and slotUse(fuel)
    if used then return used == 0 end
    return nil
end

function readers.generator(a, r)
    r.running = bool(a, "bIsDeviceRunning")
    if r.running ~= false then return end
    r.on = switchedOn(a)
    r.noFuel = outOfFuel(a)
    if r.name == "Water wheel" then
        pcall(function() r.clogged = a:IsClogged() == true end)
    end
end

function readers.drill(a, r)
    r.running = bool(a, "IsActive")
    if r.running ~= false then return end
    r.on = switchedOn(a)
    if bool(a, "IsEnergyDrill") ~= true then r.noFuel = outOfFuel(a) end
    local ore = object(a, "OreInventory")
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

local function collect(context, key, class, px, py, pz, radiusCm, list, fill)
    for _, a in ipairs(living(context, class)) do
        local ok, err = pcall(function()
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

-- context: the player's controller. want: { tame=bool, generator=bool, drill=bool }
function Scan.nearby(context, px, py, pz, radiusM, want)
    local list, radiusCm = {}, radiusM * 100
    if want.tame then
        collect(context, "tames", TAMES, px, py, pz, radiusCm, list, function(a, cls, r)
            r.kind = "tame"
            return readTame(a, cls, r)
        end)
    end
    if want.generator or want.drill then
        collect(context, "things", DEPLOYABLES, px, py, pz, radiusCm, list, function(a, cls, r)
            r.kind, r.name = Scan.classify(cls)
            if not r.kind or not want[r.kind] then return false end
            readers[r.kind](a, r)
        end)
    end
    return list
end

return Scan
