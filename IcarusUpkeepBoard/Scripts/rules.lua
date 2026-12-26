-- Decides what needs attention. Plain Lua on plain tables, no game access.

local Rules = {}

local INFO, WARN, URGENT = 0, 1, 2
Rules.INFO, Rules.WARN, Rules.URGENT = INFO, WARN, URGENT

local MATURE, DECAYED = 5, 6   -- the game's EPlantGrowthStates; 0 is unseeded

local function percent(v, max)
    if not v or not max or max <= 0 then return nil end
    return math.max(0, math.min(100, math.floor(v / max * 100 + 0.5)))
end

-- Each check returns known (could it be read?) and calls flag(severity, text, name).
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

function checks.food(r, _, flag)
    if r.filled == false then flag(URGENT, "Empty")
    elseif r.powered == false then flag(WARN, "No power") end
    return r.filled ~= nil
end

function checks.water(r, _, flag)
    if r.filled == false then flag(URGENT, "Empty") end
    return r.filled ~= nil
end

function checks.crop(r, cfg, flag)
    if #r.states == 0 then return false end
    local ready, dead, growing = false, false, false
    for _, s in ipairs(r.states) do
        if s == MATURE then ready = true
        elseif s == DECAYED then dead = true
        elseif s > 0 then growing = true end
    end
    local name = r.crop and (r.name .. ": " .. r.crop:gsub("_", " ")) or r.name
    if ready then flag(WARN, "Ready to harvest", name) end
    if dead then flag(WARN, "Withered", name) end
    if growing and r.wet == false then flag(WARN, "Dry soil", name) end
    if not (ready or dead or growing) and cfg.EMPTY_PLOTS then flag(INFO, "Nothing planted") end
    return true
end

function checks.drill(r, _, flag)
    if r.running == false then
        if r.noFuel then flag(URGENT, "Stopped, no fuel")
        elseif r.full then flag(URGENT, "Stopped, no free slot")
        else flag(WARN, "Stopped") end
    end
    return r.running ~= nil
end

local LABELS = {
    { "tame", "tame", "tames" }, { "trough", "trough", "troughs" },
    { "crop", "crop plot", "crop plots" }, { "drill", "drill", "drills" },
}

-- records (from scan.lua) -> { rows = {{name, status, sev, dist}}, more = n, checked = "text" }
function Rules.board(records, cfg)
    local groups, order, counts, unknown = {}, {}, {}, 0
    for _, r in ipairs(records) do
        local known = checks[r.kind](r, cfg, function(sev, status, name)
            name = name or r.name
            local key = name .. "|" .. status
            local g = groups[key]
            if not g then
                g = { base = name, status = status, sev = sev, dist = r.dist, n = 0 }
                groups[key] = g
                order[#order + 1] = g
            end
            g.n = g.n + 1
            g.dist = math.min(g.dist, r.dist)
        end)
        if not known then unknown = unknown + 1 end
        local c = (r.kind == "food" or r.kind == "water") and "trough" or r.kind
        counts[c] = (counts[c] or 0) + 1
    end

    -- Most urgent first, then nearest.
    table.sort(order, function(a, b)
        if a.sev ~= b.sev then return a.sev > b.sev end
        if a.dist ~= b.dist then return a.dist < b.dist end
        return a.base .. a.status < b.base .. b.status
    end)
    local rows = {}
    for i = 1, math.min(#order, cfg.MAX_ROWS) do
        local g = order[i]
        rows[i] = { name = g.n > 1 and (g.base .. " x" .. g.n) or g.base,
                    status = g.status, sev = g.sev, dist = g.dist .. " m" }
    end

    local parts = {}
    for _, l in ipairs(LABELS) do
        local n = counts[l[1]]
        if n then parts[#parts + 1] = n .. " " .. (n == 1 and l[2] or l[3]) end
    end
    local checked = #parts > 0 and ("Checked " .. table.concat(parts, ", ")) or "Nothing to look after"
    checked = checked .. " within " .. cfg.RADIUS_M .. " m"
    if unknown > 0 then checked = checked .. " (" .. unknown .. " could not be read)" end
    return { rows = rows, more = #order - #rows, checked = checked,
             allGood = #order == 0 and #records > unknown }
end

return Rules
