-- Decides what needs attention. Plain Lua on plain tables, no game access.

local Rules = {}

local INFO, WARN, URGENT = 0, 1, 2
Rules.INFO, Rules.WARN, Rules.URGENT = INFO, WARN, URGENT

local function percent(v, max)
    if not v or not max or max <= 0 then return nil end
    return math.max(0, math.min(100, math.floor(v / max * 100 + 0.5)))
end

-- Each check returns known (could it be read?) and calls flag(severity, text).
local checks = {}

function checks.tame(r, cfg, flag)
    local parts, worst, known = {}, nil, false
    for _, m in ipairs({ { "food", r.food, r.maxFood }, { "water", r.water, r.maxWater },
                         { "health", r.health, r.maxHealth } }) do
        local p = percent(m[2], m[3])
        if p then
            known = true
            if p <= cfg.LOW then
                parts[#parts + 1] = m[1] .. " " .. p .. "%"
                worst = math.max(worst or WARN, p <= cfg.CRITICAL and URGENT or WARN)
            end
        end
    end
    if worst then
        local s = table.concat(parts, ", ")
        flag(worst, s:sub(1, 1):upper() .. s:sub(2))
    end
    return known
end

local MISSING = {
    power = { unconnected = "no power cable", none = "no power", low = "not enough power" },
    piped = { unconnected = "no water pipe", none = "no water", low = "not enough water" },
}

local function sentence(s) return s:sub(1, 1):upper() .. s:sub(2) end

-- r.on is false when its switch is off. A machine may also switch itself off when something is
-- missing, so the reasons come first.
local function machine(r, _, flag)
    local why = r.power and MISSING.power[r.power] or r.piped and MISSING.piped[r.piped]
    if r.running == false then
        if r.noFuel then flag(URGENT, "Stopped, no fuel")
        elseif r.full then flag(URGENT, "Stopped, no free slot")
        elseif r.clogged then flag(WARN, "Stopped, clogged")
        elseif why then flag(URGENT, "Stopped, " .. why)
        elseif r.on == false then flag(INFO, "Switched off")
        else flag(WARN, "Stopped") end
    elseif why then flag(r.power ~= "low" and r.piped ~= "low" and URGENT or WARN, sentence(why))
    elseif r.on == false then flag(INFO, "Switched off") end
    return r.running ~= nil or r.on ~= nil or why ~= nil
end
checks.generator, checks.drill = machine, machine

-- What the sun and the wind do can't be helped, so that is only a note in grey.
function checks.nature(r, cfg, flag)
    if r.clogged or r.running ~= false then
        if r.running and r.reduced then flag(INFO, "Reduced output") end
        return machine(r, cfg, flag)
    end
    if r.on == false then flag(INFO, "Switched off")
    elseif r.sun == false then flag(INFO, "No sun")
    elseif r.sheltered then flag(WARN, "Stopped, sheltered from the wind")
    else flag(WARN, "Stopped") end
    return true
end

-- A store of water or electricity that runs low.
local function withStore(r, cfg, flag)
    local p = percent(r.stored, r.storedMax)
    if p and p <= cfg.LOW then
        flag(p <= cfg.CRITICAL and URGENT or WARN, r.stored <= 0 and r.storedWhat .. ": empty" or r.storedWhat .. " " .. p .. "%")
    end
    return machine(r, cfg, flag) or p ~= nil
end
checks.water, checks.powered = withStore, withStore

local function duration(seconds)
    local m = math.floor(seconds / 60 + 0.01)
    if m < 1 then return "less than 1 min" end
    if m < 60 then return "about " .. m .. " min" end
    return "about " .. m // 60 .. " h" .. (m % 60 > 0 and " " .. m % 60 .. " min" or "")
end

-- What is left of the fuel. Shown for everything that burns, so that the time can be planned with.
local SOON, VERY_SOON = 15 * 60, 5 * 60
local function fuel(f, cfg, flag)
    if not f.seconds then return false end
    local sev, amount = INFO, nil
    if f.level then
        local p = percent(f.level, 1)
        amount = "Fuel " .. p .. "%"
        sev = p <= cfg.CRITICAL and URGENT or p <= cfg.LOW and WARN or INFO
    elseif f.count then amount = f.item .. " x" .. f.count
    else amount = "Last fuel" end
    if f.seconds < SOON then sev = math.max(sev, f.seconds < VERY_SOON and URGENT or WARN) end
    flag(sev, f.seconds > 0 and amount .. ", " .. duration(f.seconds) or amount .. " burning", "fuel", f.seconds)
    return true
end

-- cfg.DURABILITY: only what is below this percentage. At 100, everything that isn't like new.
local function damage(d, cfg, flag)
    if d[1] / d[2] * 100 >= cfg.DURABILITY then return end
    local p = math.max(1, math.floor(d[1] / d[2] * 100))       -- never 100
    flag(p <= cfg.CRITICAL and URGENT or p <= cfg.LOW and WARN or INFO, "Durability " .. p .. "%", "damage", p)
end

local LABELS = {
    { "tame", "tame", "tames" }, { "generator", "generator", "generators" },
    { "nature", "wind, water or solar generator", "wind, water and solar generators" }, { "drill", "drill", "drills" },
    { "water", "pump or tank", "pumps and tanks" }, { "powered", "other machine", "other machines" },
}
-- The setting of each kind of thing that scan.lua reads.
Rules.SETTINGS = {
    tame = "TAMES", generator = "GENERATORS", nature = "NATURE", drill = "DRILLS", water = "WATER", powered = "MACHINES",
    fuel = "FUEL", damage = "DAMAGE", buildings = "BUILDINGS",
}

-- records (from scan.lua) -> { rows = {{name, status, sev, cell, dist}}, more = n, checked = "text" }
-- cfg.RADIUS_M is 0 for the whole map. guest: true for a player who joined somebody else's game.
function Rules.board(records, cfg, guest)
    local groups, order, counts, unknown = {}, {}, {}, 0
    for _, r in ipairs(records) do
        -- topic and value: things with the same name in the same map cell share a row, which shows
        -- the one with the lowest value.
        local function flag(sev, status, topic, value)
            local key = r.name .. "|" .. (topic or status) .. "|" .. (r.cell or "")
            local g = groups[key]
            if not g then
                g = { base = r.name, status = status, sev = sev, cell = r.cell or "", dist = r.dist, value = value, n = 0 }
                groups[key] = g
                order[#order + 1] = g
            elseif value and value < g.value then
                g.status, g.value = status, value
            end
            g.n = g.n + 1
            g.sev = math.max(g.sev, sev)
            g.dist = math.min(g.dist, r.dist)
        end
        local known = true
        if r.kind then
            known = checks[r.kind](r, cfg, flag)
            counts[r.kind] = (counts[r.kind] or 0) + 1
        end
        if r.fuel and not fuel(r.fuel, cfg, flag) then known = false end
        if r.damage then damage(r.damage, cfg, flag) end
        if not known then unknown = unknown + 1 end
    end

    -- Most urgent first, then nearest.
    table.sort(order, function(a, b)
        if a.sev ~= b.sev then return a.sev > b.sev end
        if a.dist ~= b.dist then return a.dist < b.dist end
        return a.base .. a.status .. a.cell < b.base .. b.status .. b.cell
    end)
    local rows = {}
    for i = 1, math.min(#order, cfg.MAX_ROWS) do
        local g = order[i]
        rows[i] = { name = g.n > 1 and (g.base .. " x" .. g.n) or g.base,
                    status = g.status, sev = g.sev, cell = g.cell, dist = g.dist .. " m" }
    end

    local parts = {}
    for _, l in ipairs(LABELS) do
        local n = counts[l[1]]
        if n then parts[#parts + 1] = n .. " " .. (n == 1 and l[2] or l[3]) end
    end
    local checked = #parts > 0 and ("Checked " .. table.concat(parts, ", ")) or "Checked everything chosen"
    local everywhere = cfg.RADIUS_M <= 0
    checked = checked .. (everywhere and " on the whole map" or " within " .. cfg.RADIUS_M .. " m")
    local any, placed = false, false
    for kind, setting in pairs(Rules.SETTINGS) do
        if cfg[setting] then any, placed = true, placed or kind ~= "tame" end
    end
    if not any then checked = "Everything is turned off in the settings" end
    if unknown > 0 then checked = checked .. " (" .. unknown .. " could not be read)" end
    if everywhere and guest and placed then
        checked = checked .. "\nPlaced things more than about 500 m away only show for the host"
    end
    return { rows = rows, more = #order - #rows, checked = checked,
             allGood = #order == 0 and #records > unknown }
end

return Rules
