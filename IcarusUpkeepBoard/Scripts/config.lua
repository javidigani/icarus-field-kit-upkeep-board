-- Settings for the upkeep board. Edit, save, then restart the game.
return {
    ENABLED = true,         -- false turns the whole board off

    KEY = "F2",             -- key that shows and hides the board: F1-F12 or a letter (UE4SS opens its console with F10)

    RADIUS_M = 100,         -- only things within this many metres are checked

    -- What to check.
    TAMES   = true,         -- tamed animals: food, water, health
    TROUGHS = true,         -- food and water troughs, pet bowls
    CROPS   = true,         -- crop plots: ready, withered, dry
    DRILLS  = true,         -- deep mining drills, extractors, ice borers
    EMPTY_PLOTS = false,    -- also list crop plots with nothing planted

    -- When a tame shows up, in percent of its maximum.
    LOW = 35,               -- amber at or below this
    CRITICAL = 15,          -- red at or below this

    MAX_ROWS = 12,          -- longest list shown; the rest is counted as "+N more"
    DEBUG = true,           -- log the raw values of the first object of each class to UE4SS.log
}
