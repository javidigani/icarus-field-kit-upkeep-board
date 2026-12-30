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

-- r.on is false when its switch is off. A machine may also switch itself off when something is
-- missing, so the reasons come first.
local function machine(r, _, flag)
    if r.running == false then
        if r.noFuel then flag(URGENT, "Stopped, no fuel")
        elseif r.full then flag(URGENT, "Stopped, no free slot")
        elseif r.clogged then flag(WARN, "Stopped, clogged")
        elseif r.on == false then flag(INFO, "Switched off")
        else flag(WARN, "Stopped") end
    end
    return r.running ~= nil
end
checks.generator, checks.drill = machine, machine

local LABELS = {
    { "tame", "tame", "tames" }, { "generator", "generator", "generators" }, { "drill", "drill", "drills" },
}

-- records (from scan.lua) -> { rows = {{name, status, sev, cell, dist}}, more = n, checked = "text" }
-- cfg.RADIUS_M is 0 for the whole map. guest: true for a player who joined somebody else's game.
function Rules.board(records, cfg, guest)
    local groups, order, counts, unknown = {}, {}, {}, 0
    for _, r in ipairs(records) do
        local known = checks[r.kind](r, cfg, function(sev, status)
            local name = r.name
            local key = name .. "|" .. status .. "|" .. (r.cell or "")   -- one row for each map cell
            local g = groups[key]
            if not g then
                g = { base = name, status = status, sev = sev, cell = r.cell or "", dist = r.dist, n = 0 }
                groups[key] = g
                order[#order + 1] = g
            end
            g.n = g.n + 1
            g.dist = math.min(g.dist, r.dist)
        end)
        if not known then unknown = unknown + 1 end
        counts[r.kind] = (counts[r.kind] or 0) + 1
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
    local checked = #parts > 0 and ("Checked " .. table.concat(parts, ", ")) or "Nothing to look after"
    local everywhere = cfg.RADIUS_M <= 0
    checked = checked .. (everywhere and " on the whole map" or " within " .. cfg.RADIUS_M .. " m")
    if not (cfg.TAMES or cfg.GENERATORS or cfg.DRILLS) then checked = "Everything is turned off in the settings" end
    if unknown > 0 then checked = checked .. " (" .. unknown .. " could not be read)" end
    if everywhere and guest and (cfg.GENERATORS or cfg.DRILLS) then
        checked = checked .. "\nMachines more than about 500 m away only show for the host"
    end
    return { rows = rows, more = #order - #rows, checked = checked,
             allGood = #order == 0 and #records > unknown }
end

return Rules
