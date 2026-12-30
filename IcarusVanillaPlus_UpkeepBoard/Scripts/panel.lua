-- The on-screen board, built at runtime from plain UMG widgets in the style of the
-- game's own windows. Fonts are borrowed from the game, so none ship with the mod.
-- It sits on the right edge and never takes mouse clicks.

local Panel = { log = function(_) end }

local RIGHT_FRAC = 0.015    -- gap from the right edge, fraction of screen width
local CENTER_FRAC = 0.42    -- height of the panel's middle, fraction of screen height
local TITLE_SIZE, BODY_SIZE, SMALL_SIZE = 13, 11, 9

-- Screen (sRGB 0-255) colours, converted to the linear values UMG wants.
local function srgb(r, g, b, a)
    local function lin(v)
        v = v / 255
        return v <= 0.04045 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4
    end
    return { R = lin(r), G = lin(g), B = lin(b), A = a or 1 }
end
local AMBER, INK, CREAM = srgb(252, 184, 38), srgb(20, 18, 14), srgb(222, 224, 190)
local MUTED, RED = srgb(150, 150, 130), srgb(238, 84, 58)
local BG, OUTLINE = srgb(20, 20, 20, 0.92), srgb(64, 64, 62, 0.95)
local SEVERITY = { [0] = MUTED, [1] = AMBER, [2] = RED }

local TITLE_FONTS = { "carbonregular", "carbonbold", "carbon" }
local BODY_FONTS = { "industry_font/book", "font_industry/book", "industry/book", "industry" }

local VIS_COLLAPSED, VIS_HIT_TEST_INVISIBLE = 1, 3

local ui = nil              -- widgets for the current world
local counter = 0

local function valid(o) return o ~= nil and o.IsValid ~= nil and o:IsValid() end
local function newName(base)
    counter = counter + 1
    return FName(string.format("IcarusUpkeep_%s_%d", base, counter))
end
local function umg(name)
    local c = StaticFindObject("/Script/UMG." .. name)
    if not valid(c) then error("missing UMG class " .. name) end
    return c
end
local function pad(l, t, r, b) return { Left = l, Top = t, Right = r, Bottom = b } end

-- Finds the game's fonts on its own text widgets. Only used while building.
local function findFonts()
    local list, seen = {}, {}
    for _, tb in ipairs(FindAllOf("TextBlock") or {}) do
        pcall(function()
            local info = tb.Font
            local obj, face = info.FontObject, info.TypefaceFontName:ToString()
            if not valid(obj) then return end
            local key = (obj:GetFName():ToString() .. "/" .. face):lower()
            if not seen[key] then
                seen[key] = true
                list[#list + 1] = { obj = obj, face = face, key = key }
            end
        end)
    end
    local function pick(hints)
        for _, h in ipairs(hints) do
            for _, f in ipairs(list) do
                if f.key:find(h, 1, true) then return f end
            end
        end
    end
    local body = pick(BODY_FONTS) or list[1]
    return { body = body, title = pick(TITLE_FONTS) or body }
end

local function setColor(tb, color) tb:SetColorAndOpacity({ SpecifiedColor = color, ColorUseRule = 0 }) end

local function build(pc, maxRows)
    local Border, VBox, HBox = umg("Border"), umg("VerticalBox"), umg("HorizontalBox")
    local TextBlock, Canvas = umg("TextBlock"), umg("CanvasPanel")
    local fonts = findFonts()
    local outer = FindFirstOf("GameInstance")
    if not valid(outer) then outer = pc end

    local widget = StaticConstructObject(umg("UserWidget"), outer, newName("Widget"))
    local tree = StaticConstructObject(umg("WidgetTree"), widget, newName("Tree"))
    widget.WidgetTree = tree
    local root = StaticConstructObject(Canvas, tree, newName("Root"))
    tree.RootWidget = root

    local function text(role, size, color)
        local tb = StaticConstructObject(TextBlock, tree, newName("Text"))
        setColor(tb, color)
        pcall(function()
            local f, pick = tb.Font, fonts[role]
            if pick then
                f.FontObject = pick.obj
                if pick.face ~= "" then f.TypefaceFontName = FName(pick.face) end
            end
            f.Size = size
            tb:SetFont(f)
        end)
        return tb
    end
    local function border(color, padding)
        local b = StaticConstructObject(Border, tree, newName("Border"))
        b:SetBrushColor(color)
        b:SetPadding(padding)
        return b
    end

    local outline = border(OUTLINE, pad(1, 1, 1, 1))
    local slot = root:AddChildToCanvas(outline)
    slot:SetAnchors({ Minimum = { X = 1, Y = 0 }, Maximum = { X = 1, Y = 0 } })
    slot:SetAlignment({ X = 1, Y = 0.5 })
    slot:SetAutoSize(true)
    local box = border(BG, pad(0, 0, 0, 0))
    outline:SetContent(box)
    local vbox = StaticConstructObject(VBox, tree, newName("VBox"))
    box:SetContent(vbox)

    local bar = border(AMBER, pad(10, 3, 10, 3))
    local title = text("title", TITLE_SIZE, INK)
    title:SetText(FText("NEARBY UPKEEP"))
    bar:SetContent(title)
    vbox:AddChildToVerticalBox(bar)

    local rows = {}
    for i = 1, maxRows do
        local h = StaticConstructObject(HBox, tree, newName("Row"))
        vbox:AddChildToVerticalBox(h):SetPadding(pad(12, i == 1 and 7 or 1, 12, 1))
        local name, status = text("body", BODY_SIZE, CREAM), text("body", BODY_SIZE, AMBER)
        local cell, dist = text("body", BODY_SIZE, CREAM), text("body", BODY_SIZE, MUTED)
        h:AddChildToHorizontalBox(name):SetSize({ SizeRule = 1, Value = 1 })   -- fill
        h:AddChildToHorizontalBox(status):SetPadding(pad(18, 0, 0, 0))
        h:AddChildToHorizontalBox(cell):SetPadding(pad(14, 0, 0, 0))
        cell:SetMinDesiredWidth(28)
        cell:SetJustification(2)
        h:AddChildToHorizontalBox(dist):SetPadding(pad(14, 0, 0, 0))
        dist:SetMinDesiredWidth(44)
        dist:SetJustification(2)      -- right-aligned
        h:SetVisibility(VIS_COLLAPSED)
        rows[i] = { box = h, name = name, status = status, cell = cell, dist = dist }
    end
    local note = text("body", BODY_SIZE, CREAM)
    vbox:AddChildToVerticalBox(note):SetPadding(pad(12, 6, 12, 0))
    local foot = text("body", SMALL_SIZE, MUTED)
    vbox:AddChildToVerticalBox(foot):SetPadding(pad(12, 6, 12, 7))

    widget:SetVisibility(VIS_COLLAPSED)
    widget:AddToViewport(6)
    return { widget = widget, slot = slot, rows = rows, note = note, foot = foot, shown = false }
end

local function layout(pc)
    local lib = umg("Default__WidgetLayoutLibrary")
    local px, scale = lib:GetViewportSize(pc), lib:GetViewportScale(pc)
    if not px or not scale or scale <= 0 or px.X <= 0 then return end
    ui.slot:SetPosition({ X = -math.floor(px.X / scale * RIGHT_FRAC), Y = math.floor(px.Y / scale * CENTER_FRAC) })
end

-- A new world frees the old widgets, so forget them without touching them.
local function forgetStale(world)
    if ui and ui.world ~= world then ui = nil end
    if ui and (not valid(ui.widget) or not ui.widget:IsInViewport()) then ui = nil end
end

local function setShown(show)
    if ui.shown ~= show then
        ui.shown = show
        ui.widget:SetVisibility(show and VIS_HIT_TEST_INVISIBLE or VIS_COLLAPSED)
    end
end

function Panel.show(pc, world, board, maxRows)
    forgetStale(world)
    if not ui then
        ui = build(pc, maxRows)
        ui.world = world
    end
    for i, r in ipairs(ui.rows) do
        local d = board.rows[i]
        if d then
            r.name:SetText(FText(d.name))
            r.status:SetText(FText(d.status))
            r.cell:SetText(FText(d.cell))
            r.dist:SetText(FText(d.dist))
            setColor(r.status, SEVERITY[d.sev])
        end
        r.box:SetVisibility(d and VIS_HIT_TEST_INVISIBLE or VIS_COLLAPSED)
    end
    local note = board.more > 0 and ("+" .. board.more .. " more")
        or board.allGood and "Everything looks fine" or nil
    if note then ui.note:SetText(FText(note)) end
    ui.note:SetVisibility(note and VIS_HIT_TEST_INVISIBLE or VIS_COLLAPSED)
    ui.foot:SetText(FText(board.checked))
    layout(pc)
    setShown(true)
end

function Panel.hide(world)
    forgetStale(world)
    if ui then setShown(false) end
end

-- The world is loading or closing: drop everything.
function Panel.forget() ui = nil end

return Panel
