-- IcarusUpkeepBoard
-- Press a key to show or hide the board: which nearby tames, troughs, crop plots and drills need attention.
-- It only reads game state on this PC. It changes nothing and sends nothing.
-- Settings are in config.lua.

local cfg = require("config")
local function log(msg) print("[IcarusUpkeepBoard] " .. msg .. "\n") end

if not cfg.ENABLED then
    log("turned off in config.lua")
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
local seededWorld = nil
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

    if seededWorld ~= world then
        seededWorld = world
        Scan.seed()
    end
    local l = pawn:K2_GetActorLocation()
    local board = Rules.board(Scan.nearby(l.X, l.Y, l.Z, cfg.RADIUS_M, want), cfg)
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
    log("unknown KEY in config.lua: " .. tostring(cfg.KEY))
end
