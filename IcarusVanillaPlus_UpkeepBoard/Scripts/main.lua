-- IcarusVanillaPlus_UpkeepBoard
-- The menu (F2) shows or hides the board: which tames, machines and placed things need attention.
-- It also opens the settings window (window.lua): what to check, and how far away.
-- It only reads game state on this PC. It changes nothing and sends nothing.
-- Settings are in IcarusVanillaPlus_UpkeepBoard_settings.txt in ue4ss\Mods (options.lua). These are the defaults.

local Renamed = require("renamed")
if Renamed.oldCopyIsOn(debug.getinfo(1, "S").source:gsub("^@", ""):match("^(.*)[/\\][Ss]cripts[/\\]") or ".") then
    print("[IcarusVanillaPlus_UpkeepBoard] " .. Renamed.MESSAGE .. "\n")
    return
end

local OPTIONS = {
    { "ENABLED", true, "false turns the whole board off" },
    { "RADIUS_M", 100, "How far from you things are checked, in metres: 100, 500, or 0 for the whole map" },
    { "TAMES", true, "Check tamed animals: food, water, health" },
    { "GENERATORS", true, "Check generators that burn fuel" },
    { "NATURE", true, "Check wind turbines, windmills, water wheels and solar panels" },
    { "DRILLS", true, "Check deep mining drills, extractors, ice borers" },
    { "WATER", true, "Check water pumps, borers, reservoirs, wells and tanks" },
    { "MACHINES", true, "Check all other machines that need electricity or water" },
    { "FUEL", true, "Show the fuel level and the estimated time until empty of everything that burns fuel" },
    { "DAMAGE", true, "Show placed things below the durability limit" },
    { "BUILDINGS", true, "Show building pieces below the durability limit, as one row for each map cell" },
    { "DURABILITY", 100, "The durability limit in percent, 5 to 100. At 100 everything that has lost any shows" },
    { "LOW", 35, "Food, fuel, durability and so on show in amber at or below this percentage" },
    { "CRITICAL", 15, "And in red at or below this percentage" },
    { "MAX_ROWS", 12, "Longest list shown; the rest is counted as \"+N more\"" },
    { "DEBUG", true, "Log the raw values of the first object of each class to UE4SS.log" },
}

local Options = require("options")
local function log(msg) print("[IcarusVanillaPlus_UpkeepBoard] " .. msg .. "\n") end
Options.log = log

local source = debug.getinfo(1, "S").source:gsub("^@", "")
local folder = source:match("^(.*)[/\\][Ss]cripts[/\\]") or "."

-- Earlier versions had the settings in Scripts\config.lua. Take them over once, then rename that
-- file, because changing it does nothing any more.
local oldConfig = folder .. "/Scripts/config.lua"
local found, old = pcall(dofile, oldConfig)
local cfg, saved = Options.load(folder, OPTIONS, found and type(old) == "table" and old or nil)
if found and saved and os.rename(oldConfig, folder .. "/Scripts/config-old.lua") then log("settings taken over from config.lua") end

cfg.DURABILITY = math.max(5, math.min(100, cfg.DURABILITY))

if not cfg.ENABLED then
    log("turned off in the settings")
    return
end

local Scan = require("scan")
local Rules = require("rules")
local Panel = require("panel")
local Window = require("window")
local Bar = require("bar")
local Menu = require("menu")
Scan.log, Panel.log, Window.log, Scan.debug = log, log, log, cfg.DEBUG

local TICK_MS = 100          -- how often to check what to do
local REFRESH_SECONDS = 1    -- how often the open board re-reads the world
local WHOLE_MAP_SECONDS = 5  -- the same, for the whole map
local SLOW_SECONDS = 5       -- the same, when only the slow way of reading works (scan.lua)
local BUILDINGS_SECONDS = 60 -- how often building pieces are read, because there can be thousands
local STEP_SECONDS = 0.004   -- longest time in one frame to spend on reading

local function valid(o) return o ~= nil and o.IsValid ~= nil and o:IsValid() end

-- The engine object lives as long as the game, so it is safe to keep. Everything else
-- is looked up fresh, because the game frees objects on map changes.
local engine = nil
local function localController()
    if not valid(engine) then engine = FindFirstOf("GameEngine") end
    local ok, pc = pcall(function() return engine.GameViewport.GameInstance.LocalPlayers[1].PlayerController end)
    if ok and valid(pc) then return pc end
    return nil
end

local pressed = false        -- set by the menu, handled in the next tick
local open = false
local refreshedAt = nil      -- nil means "read the world now"
local job = nil              -- the read that is going on (scan.lua)
local buildings, buildingsAt = {}, nil   -- the damaged building pieces found last, and when
local slowest = 0            -- longest step of a read so far, in ms
local lastError = nil

local function tick()
    if not pressed and not open then return end   -- closed: costs nothing
    local pc = localController()
    if not pc then
        -- Loading, or no game yet. An open board comes back in the next world.
        pressed, refreshedAt, job, buildingsAt = false, nil, nil, nil
        Panel.forget()
        return
    end
    local world = pc:GetWorld():GetAddress()
    local now = os.clock()

    if pressed then
        pressed, refreshedAt, job, buildingsAt = false, nil, nil, nil
        open = not open
        log("board " .. (open and "on" or "off"))
    end
    if not open then return Panel.hide(world) end

    local pawn = pc.Pawn
    if not valid(pawn) or (pc.bShowMouseCursor == true and not Menu.isOpen() and not Window.isOpen()) then   -- dead, loading or in a menu
        refreshedAt, job = nil, nil
        return Panel.hide(world)
    end
    local every = Scan.slow and SLOW_SECONDS or cfg.RADIUS_M <= 0 and WHOLE_MAP_SECONDS or REFRESH_SECONDS
    if job and job.world ~= world then job, buildingsAt = nil, nil end
    if not job then
        if refreshedAt and now - refreshedAt < every then return end
        refreshedAt = now
        local want = {}
        for kind, setting in pairs(Rules.SETTINGS) do want[kind] = cfg[setting] end
        want.buildings = want.buildings and not (buildingsAt and now - buildingsAt < BUILDINGS_SECONDS)
        local l = pawn:K2_GetActorLocation()
        job = Scan.start({ x = l.X, y = l.Y, z = l.Z, map = pc:GetWorld():GetFName():ToString(),
            radius = cfg.RADIUS_M > 0 and cfg.RADIUS_M * 100 or nil }, want)
        job.world = world
    end

    -- Who plays alone or hosts has the real world on this PC. Others get a part of it.
    local okHost, host = pcall(function() return pc:HasAuthority() end)
    local done = Scan.step(pc, job, not okHost or host ~= false, STEP_SECONDS)
    local ms = (os.clock() - now) * 1000
    if cfg.DEBUG and (slowest == 0 or ms > slowest + 5) then
        slowest = math.max(ms, 0.1)
        log(string.format("slowest step so far: %.0f ms, %d things", ms, #job.list))
    end
    if not done then return end

    if job.want.buildings then
        buildings, buildingsAt = {}, now
        for i = #job.list, 1, -1 do
            if job.list[i].building then buildings[#buildings + 1] = table.remove(job.list, i) end
        end
    end
    local things = job.list
    job = nil
    if cfg.BUILDINGS then for _, b in ipairs(buildings) do things[#things + 1] = b end end
    local board = Rules.board(things, cfg, okHost and host == false)
    Panel.show(pc, world, board, cfg.MAX_ROWS)
end

LoopInGameThreadWithDelay(TICK_MS, function()
    local ok, err = pcall(tick)
    if not ok and tostring(err) ~= lastError then
        lastError = tostring(err)
        log("error: " .. lastError)
    end
end)

-- The settings window. While it is closed and nobody asks for it, this does almost nothing.
Window.get = function(name) return cfg[name] end
Window.set = function(name, value)
    cfg[name] = value
    refreshedAt = nil        -- show the difference at once
    -- A new durability limit only hides or shows what has been read already.
    if name ~= "DURABILITY" then job, buildingsAt = nil, nil end
    log(name .. " = " .. tostring(cfg[name]))
    Options.save(name, cfg[name])
end
local windowError = nil
local function windowTick()
    if Window.busy() then
        local ok, err = pcall(function()
            local pc = localController()
            Window.update(pc, pc and pc:GetWorld():GetAddress(), pc ~= nil and valid(pc.Pawn))
        end)
        if not ok and tostring(err) ~= windowError then
            windowError = tostring(err)
            log("settings window error: " .. windowError)
        end
    end
    Menu.setWindow(Window.isOpen())
end
if EngineTickAvailable then
    LoopInGameThreadAfterFrames(1, windowTick)
else
    LoopInGameThreadWithDelay(16, windowTick)
end
-- These only do something while the window is open.
pcall(RegisterKeyBind, Key.ESCAPE, Window.requestClose)
for n, name in pairs({ [0] = "ZERO", "ONE", "TWO", "THREE", "FOUR", "FIVE", "SIX", "SEVEN", "EIGHT", "NINE" }) do
    pcall(RegisterKeyBind, Key[name], function() Window.requestNumber(n) end)
end

Bar.start()
Menu.start({ mod = "UpkeepBoard", name = "Nearby upkeep", icon = "upkeep-board", folder = folder, log = log,
    onKey = function()
        if not Window.isOpen() then return false end
        Window.requestClose()
        return true
    end,
    entries = {
        { id = "board", name = "Nearby upkeep", icon = "upkeep-board",
            showing = function() return open end, choose = function() pressed = true end },
        { id = "settings", name = "Upkeep settings", label = "Settings", icon = "settings", choose = Window.requestOpen },
    } })
log("loaded, press " .. Menu.key .. " to show or hide the board")
