-- IcarusVanillaPlus_UpkeepBoard
-- Press a key to show or hide the board: which nearby tames, troughs, crop plots and drills need attention.
-- It only reads game state on this PC. It changes nothing and sends nothing.
-- Settings are in IcarusVanillaPlus_UpkeepBoard_settings.txt in ue4ss\Mods (options.lua). These are the defaults.

local Renamed = require("renamed")
if Renamed.oldCopyIsOn(debug.getinfo(1, "S").source:gsub("^@", ""):match("^(.*)[/\\][Ss]cripts[/\\]") or ".") then
    print("[IcarusVanillaPlus_UpkeepBoard] " .. Renamed.MESSAGE .. "\n")
    return
end

local OPTIONS = {
    { "ENABLED", true, "false turns the whole board off" },
    { "KEY", "F2", "The key that shows and hides the board: F1-F12 or a letter (UE4SS opens its console with F10)" },
    { "RADIUS_M", 100, "Only things within this many metres are checked" },
    { "TAMES", true, "Check tamed animals: food, water, health" },
    { "TROUGHS", true, "Check food and water troughs, pet bowls" },
    { "CROPS", true, "Check crop plots: ready, withered, dry" },
    { "DRILLS", true, "Check deep mining drills, extractors, ice borers" },
    { "EMPTY_PLOTS", false, "Also list crop plots with nothing planted" },
    { "LOW", 35, "A tame shows in amber at or below this percentage of its maximum" },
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

if not cfg.ENABLED then
    log("turned off in the settings")
    return
end

local Scan = require("scan")
local Rules = require("rules")
local Panel = require("panel")
Scan.log, Panel.log, Scan.debug = log, log, cfg.DEBUG

local TICK_MS = 100          -- how often the key is checked
local REFRESH_SECONDS = 1    -- how often the open board re-reads the world

local want = { tame = cfg.TAMES, food = cfg.TROUGHS, water = cfg.TROUGHS, crop = cfg.CROPS, drill = cfg.DRILLS }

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

local pressed = false        -- set by the key bind, handled on the game thread
local open = false
local refreshedAt = nil      -- nil means "read the world now"
local slowest = 0            -- longest read so far, in ms
local lastError = nil

local function tick()
    if not pressed and not open then return end   -- closed: costs nothing
    local pc = localController()
    if not pc then
        -- Loading, or no game yet. An open board comes back in the next world.
        pressed, refreshedAt = false, nil
        Panel.forget()
        return
    end
    local world = pc:GetWorld():GetAddress()
    local now = os.clock()

    if pressed then
        pressed, refreshedAt = false, nil
        open = not open
        log("board " .. (open and "on" or "off"))
    end
    if not open then return Panel.hide(world) end

    local pawn = pc.Pawn
    if not valid(pawn) or pc.bShowMouseCursor == true then   -- dead, loading or in a menu
        refreshedAt = nil
        return Panel.hide(world)
    end
    if refreshedAt and now - refreshedAt < REFRESH_SECONDS then return end
    refreshedAt = now

    local l = pawn:K2_GetActorLocation()
    local things = Scan.nearby(pc, l.X, l.Y, l.Z, cfg.RADIUS_M, want)
    local ms = (os.clock() - now) * 1000
    if cfg.DEBUG and (slowest == 0 or ms > slowest + 5) then
        slowest = math.max(ms, 0.1)
        log(string.format("slowest read so far: %.0f ms, %d things nearby", ms, #things))
    end
    local board = Rules.board(things, cfg)
    Panel.show(pc, world, board, cfg.MAX_ROWS)
end

LoopInGameThreadWithDelay(TICK_MS, function()
    local ok, err = pcall(tick)
    if not ok and tostring(err) ~= lastError then
        lastError = tostring(err)
        log("error: " .. lastError)
    end
end)

if Key[cfg.KEY] then
    RegisterKeyBind(Key[cfg.KEY], function() pressed = true end)
    log("loaded, press " .. cfg.KEY .. " to show or hide the board")
else
    log("unknown KEY in the settings: " .. tostring(cfg.KEY))
end
