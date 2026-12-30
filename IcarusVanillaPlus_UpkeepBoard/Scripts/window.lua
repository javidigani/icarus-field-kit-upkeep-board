-- The settings window: what the board checks and how far away, built at runtime from
-- plain UMG widgets in the style of the game's own panels. While it is open the mouse belongs to
-- the window, through the same calls the game uses for its own menus (PushUIInput and PopUIInput),
-- so clicks don't reach the game. Every row also has a number key.

local Fonts = require("fonts")

-- get(name) and set(name, value) come from main.lua.
local Window = { log = function(_) end, get = nil, set = nil }

local ROWS = {
    { key = "TAMES",      text = "Tames: food, water and health" },
    { key = "GENERATORS", text = "Generators that burn fuel" },
    { key = "NATURE",     text = "Wind turbines, water wheels and solar panels" },
    { key = "DRILLS",     text = "Drills, extractors and ice borers" },
    { key = "WATER",      text = "Water pumps, reservoirs and tanks" },
    { key = "MACHINES",   text = "Other machines that need power or water" },
    { key = "FUEL",       text = "Fuel level and time until empty" },
    { key = "DAMAGE",     text = function() return "Placed things below " .. Window.get("DURABILITY") .. "% durability" end },
    { key = "BUILDINGS",  text = function() return "Building pieces below " .. Window.get("DURABILITY") .. "% durability" end },
    { key = "DURABILITY", text = "Durability limit", slider = { 5, 100, 5 } },
    { key = "RADIUS_M",   text = "Range", choices = { { 100, "100 m" }, { 500, "500 m" }, { 0, "Full map" } } },
}

-- The rows with a number key. A slider only works with the mouse.
local NUMBERED = {}
for _, row in ipairs(ROWS) do if not row.slider then NUMBERED[#NUMBERED + 1] = row end end

local FONT_SIZE, TITLE_SIZE, SMALL_SIZE = 14, 16, 11
local BOX_SIZE = 20             -- the square of a checkbox, in widget units
local SLIDER_WIDTH, VALUE_WIDTH = 190, 44
local Z_IN_VIEWPORT = 50
local LOCK_NONE = 0             -- EMouseLockMode::DoNotLock

-- Screen (sRGB 0-255) colours, converted to the linear values UMG wants.
local function color(r, g, b)
    local function lin(v)
        v = v / 255
        return v <= 0.04045 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4
    end
    return { R = lin(r), G = lin(g), B = lin(b), A = 1 }
end
-- The amber, near-black and cream of the game's own panels.
local AMBER, INK = color(252, 184, 38), color(20, 18, 14)
local BACK, ROW, ROW_HOVER = color(20, 20, 20), color(48, 48, 46), color(74, 74, 68)
local CREAM, MUTED = color(222, 224, 190), color(150, 150, 130)

local VIS_VISIBLE, VIS_HIDDEN, VIS_HIT_TEST_INVISIBLE = 0, 2, 3
local CENTER = 2                -- EVerticalAlignment and EHorizontalAlignment
local FILL = { Value = 1, SizeRule = 1 }

local function valid(o) return o ~= nil and o.IsValid ~= nil and o:IsValid() end

-- The open window's widgets, or nil while closed. The viewport keeps them alive, and they
-- are forgotten without being touched when the world changes.
local ui = nil

-- Set by the key binds, which run outside the game thread, and handled in update().
local wantOpen, wantClose, pressedNumbers = nil, false, {}
-- From the menu, which may need a moment to give the mouse back.
local WAIT_SECONDS = 1
function Window.requestOpen() wantOpen = os.clock() + WAIT_SECONDS end
-- For Esc. The game can react to the same key press and open its own menu, so the window
-- makes room for that menu instead of staying open behind it.
function Window.requestClose() if ui then wantClose = true end end
function Window.requestNumber(n) if ui then pressedNumbers[#pressedNumbers + 1] = n end end
function Window.isOpen() return ui ~= nil end
-- True when update() has something to do.
function Window.busy() return ui ~= nil or wantOpen ~= nil end

local count = 0
local function construct(class, outer)
    count = count + 1
    local cls = StaticFindObject("/Script/UMG." .. class)
    if not valid(cls) then error("missing UMG class " .. class) end
    return StaticConstructObject(cls, outer, FName("IcarusUpkeepSettings_" .. class .. "_" .. count))
end

local function pad(l, t, r, b) return { Left = l, Top = t, Right = r, Bottom = b } end

local function setColor(tb, c) tb:SetColorAndOpacity({ SpecifiedColor = c, ColorUseRule = 0 }) end

local function label(tree, str, use, size, c)
    local tb = construct("TextBlock", tree)
    Fonts.apply(tb, use, size)
    setColor(tb, c)
    tb:SetText(FText(str))
    return tb
end

-- A box of one colour around some content.
local function block(tree, c, padding, content)
    local b = construct("Border", tree)
    b:SetBrushColor(c)
    b:SetPadding(padding)
    if content then b:AddChild(content) end
    return b
end

-- Adds a widget to a horizontal box, centred on the line. fill: take the free space.
local function addTo(line, child, padding, fill)
    local slot = line:AddChildToHorizontalBox(child)
    slot:SetVerticalAlignment(CENTER)
    if padding then slot:SetPadding(padding) end
    if fill then slot:SetSize(FILL) end
end

-- Hides the engine's own checkbox pictures and lets the content fill the whole checkbox,
-- so all of it can be clicked.
local STYLE_IMAGES = {
    "UncheckedImage", "UncheckedHoveredImage", "UncheckedPressedImage",
    "CheckedImage", "CheckedHoveredImage", "CheckedPressedImage",
}
local function clearStyle(cb)
    local ok, err = pcall(function()
        cb.WidgetStyle.CheckBoxType = 1                                         -- toggle button
        for _, name in ipairs(STYLE_IMAGES) do cb.WidgetStyle[name].DrawAs = 0 end  -- draw nothing
        if cb.WidgetStyle.CheckBoxType ~= 1 or cb.WidgetStyle.CheckedImage.DrawAs ~= 0 then
            error("the change didn't stick")
        end
    end)
    if not ok then Window.log("could not restyle a checkbox: " .. tostring(err)) end
end

-- A checkbox drawn in the game's style: a dark row with a square that fills with amber.
-- keyHint: the number key, shown at the right end.
local function checkbox(tree, str, keyHint)
    local mark = construct("Image", tree)
    mark:SetColorAndOpacity(AMBER)
    local square = construct("SizeBox", tree)
    square:SetWidthOverride(BOX_SIZE)
    square:SetHeightOverride(BOX_SIZE)
    square:AddChild(block(tree, MUTED, pad(2, 2, 2, 2), block(tree, INK, pad(3, 3, 3, 3), mark)))
    -- A text with a number that can change is a function.
    local words = type(str) == "function" and str or nil
    local shown = words and words() or str
    local text = label(tree, shown, "body", FONT_SIZE, CREAM)

    local line = construct("HorizontalBox", tree)
    addTo(line, square)
    addTo(line, text, pad(12, 0, 24, 0), true)
    if keyHint then addTo(line, label(tree, keyHint, "body", FONT_SIZE, MUTED)) end
    local row = block(tree, ROW, pad(12, 7, 14, 7), line)

    local cb = construct("CheckBox", tree)
    cb.IsFocusable = false   -- keeps the keyboard focus on the window
    clearStyle(cb)
    cb:AddChild(row)
    return { cb = cb, mark = mark, text = text, row = row, words = words, said = shown }
end

-- Shows the state of a checkbox: the mark, the colours and the mouse being over it.
local function paint(b)
    if b.painted ~= b.shown then
        b.painted = b.shown
        b.mark:SetVisibility(b.shown and VIS_HIT_TEST_INVISIBLE or VIS_HIDDEN)
        setColor(b.text, b.shown and CREAM or MUTED)
    end
    local said = b.words and b.words()
    if said and said ~= b.said then
        b.said = said
        b.text:SetText(FText(said))
    end
    local hovered = b.cb:IsHovered()
    if b.hovered ~= hovered then
        b.hovered = hovered
        b.row:SetBrushColor(hovered and ROW_HOVER or ROW)
    end
end

-- A slider in a dark row, with its value at the right end.
local function slider(tree, row)
    local low, high, step = row.slider[1], row.slider[2], row.slider[3]
    local sl = construct("Slider", tree)
    sl.IsFocusable = false
    sl:SetSliderBarColor(MUTED)
    sl:SetSliderHandleColor(AMBER)
    local number = label(tree, "", "body", FONT_SIZE, CREAM)
    number:SetJustification(2)      -- right-aligned
    number:SetMinDesiredWidth(VALUE_WIDTH)
    local width = construct("SizeBox", tree)
    width:SetWidthOverride(SLIDER_WIDTH)
    width:AddChild(sl)
    local line = construct("HorizontalBox", tree)
    addTo(line, label(tree, row.text, "body", FONT_SIZE, CREAM), pad(0, 0, 16, 0), true)
    addTo(line, width)
    addTo(line, number)

    local s = {}       -- at: what the slider stands for. value: the setting, as shown.
    -- The slider goes from 0 to 1 and stands for the nearest whole step.
    local function read()
        return low + math.floor(sl:GetValue() * (high - low) / step + 0.5) * step
    end
    function s.update()
        local at = read()
        if s.at and at ~= s.at then
            s.at = at
            Window.set(row.key, at)
        end
        local value = Window.get(row.key)
        if value ~= s.value then
            s.value = value
            number:SetText(FText(value .. "%"))
            if value ~= at then sl:SetValue((value - low) / (high - low)) end
            s.at = read()
        end
    end
    s.update()
    return s, block(tree, ROW, pad(12, 7, 14, 7), line)
end

local function build(pc)
    local outer = FindFirstOf("GameInstance")
    if not valid(outer) then outer = pc end
    local widget = construct("UserWidget", outer)
    local tree = construct("WidgetTree", widget)
    widget.WidgetTree = tree
    widget.bIsFocusable = true
    local root = construct("CanvasPanel", tree)
    tree.RootWidget = root

    local u = { widget = widget, boxes = {} }
    local list = construct("VerticalBox", tree)
    -- wanted: whether it should be checked. click: what a click does.
    local function addBox(b, wanted, click)
        b.wanted, b.click, b.shown = wanted, click, wanted()
        b.cb:SetIsChecked(b.shown)
        paint(b)
        u.boxes[#u.boxes + 1] = b
        return b.cb
    end
    local number = 0
    for _, row in ipairs(ROWS) do
        local line
        if not row.slider then number = number + 1 end
        if row.slider then
            u.slider, line = slider(tree, row)
        elseif row.choices then
            line = construct("HorizontalBox", tree)
            addTo(line, label(tree, row.text, "body", FONT_SIZE, CREAM), pad(12, 0, 16, 0), true)
            for _, choice in ipairs(row.choices) do
                addTo(line, addBox(checkbox(tree, choice[2]), function() return Window.get(row.key) == choice[1] end,
                    function() Window.set(row.key, choice[1]) end), pad(5, 0, 0, 0))
            end
            addTo(line, label(tree, tostring(number % 10), "body", FONT_SIZE, MUTED), pad(14, 0, 14, 0))
        else
            line = addBox(checkbox(tree, row.text, tostring(number % 10)), function() return Window.get(row.key) end,
                function() Window.set(row.key, not Window.get(row.key)) end)
        end
        list:AddChildToVerticalBox(line):SetPadding(pad(0, 0, 0, 5))
    end

    local hint = "Click a row or press its number. Drag the slider."
    list:AddChildToVerticalBox(label(tree, hint, "body", SMALL_SIZE, MUTED)):SetPadding(pad(12, 7, 0, 0))

    local title = construct("HorizontalBox", tree)
    addTo(title, label(tree, "UPKEEP SETTINGS", "title", TITLE_SIZE, INK), pad(0, 0, 40, 0), true)
    addTo(title, label(tree, "ESC CLOSES", "title", SMALL_SIZE, INK))

    local window = construct("VerticalBox", tree)
    window:AddChildToVerticalBox(block(tree, AMBER, pad(14, 7, 14, 7), title))
    window:AddChildToVerticalBox(block(tree, BACK, pad(14, 14, 14, 14), list))
    local slot = root:AddChildToCanvas(window)
    slot:SetAnchors({ Minimum = { X = 0.5, Y = 0.5 }, Maximum = { X = 0.5, Y = 0.5 } })
    slot:SetAlignment({ X = 0.5, Y = 0.5 })
    slot:SetAutoSize(true)

    widget:SetVisibility(VIS_VISIBLE)
    widget:AddToViewport(Z_IN_VIEWPORT)
    return u
end

local function takeMouse(pc, u)
    local ok, err = pcall(function() pc:PushUIInput(u.widget, false, true) end)
    if ok then u.pushed = true; return end
    Window.log("PushUIInput failed (" .. tostring(err) .. "), taking the mouse directly")
    StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary")
        :SetInputMode_UIOnlyEx(pc, u.widget, LOCK_NONE)
    pc.bShowMouseCursor = true
end

local function giveMouseBack(pc, u)
    if u.pushed then
        pc:PopUIInput()
    else
        StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary"):SetInputMode_GameOnly(pc)
        pc.bShowMouseCursor = false
    end
end

local function close(pc, why)
    local u = ui
    ui = nil
    pcall(function() u.widget:RemoveFromParent() end)
    local ok, err = pcall(giveMouseBack, pc, u)
    if not ok then Window.log("could not give the mouse back: " .. tostring(err)) end
    Window.log("settings window closed (" .. why .. "), mouse cursor " .. (pc.bShowMouseCursor and "still showing" or "hidden"))
end

local function open(pc, world)
    -- Not on top of the game's own menus.
    if pc.bShowMouseCursor then return Window.log("settings window not opened: another menu is open") end
    ui = build(pc)
    ui.world, ui.pc = world, pc:GetAddress()
    takeMouse(pc, ui)
    Window.log("settings window open, mouse cursor " .. (pc.bShowMouseCursor and "showing" or "NOT showing"))
end

local function applyInput()
    if not ui.widget:IsInViewport() then error("the game removed it") end
    for _, n in ipairs(pressedNumbers) do
        local row = NUMBERED[n == 0 and 10 or n]
        if row.choices then      -- the next one
            local at = 0
            for i, choice in ipairs(row.choices) do if choice[1] == Window.get(row.key) then at = i end end
            Window.set(row.key, row.choices[at % #row.choices + 1][1])
        else
            Window.set(row.key, not Window.get(row.key))
        end
    end
    for _, b in ipairs(ui.boxes) do
        local now = b.cb:IsChecked()
        if now ~= b.shown then
            b.shown = now
            if not ui.clicked then ui.clicked = true; Window.log("mouse click received") end
            b.click()
        end
    end
    ui.slider.update()
    -- Show the result of clicks and keys. A click on the current range checks it again.
    for _, b in ipairs(ui.boxes) do
        local wanted = b.wanted()
        if b.shown ~= wanted then b.shown = wanted; b.cb:SetIsChecked(wanted) end
        paint(b)
    end
end

-- Call every frame while busy. pc: the local player controller, world: the address of its world,
-- playing: true while the player has a character.
function Window.update(pc, world, playing)
    local shut = wantClose
    wantClose = false
    if ui and (not pc or ui.world ~= world or ui.pc ~= pc:GetAddress()) then ui = nil end
    if pc then
        if ui and (shut or not playing) then
            close(pc, shut and "key" or "no character")
        elseif ui then
            local ok, err = pcall(applyInput)
            if not ok then
                Window.log("settings window failed: " .. tostring(err))
                close(pc, "error")
            end
        elseif wantOpen and playing and not (pc.bShowMouseCursor and os.clock() < wantOpen) then
            wantOpen = nil
            local ok, err = pcall(open, pc, world)
            if not ok then
                Window.log("could not open the settings window: " .. tostring(err))
                if ui then close(pc, "error") end
            end
        end
    end
    pressedNumbers = {}
    -- Asked for, but there is no character to open it for.
    if wantOpen and os.clock() >= wantOpen then wantOpen = nil end
end

return Window
