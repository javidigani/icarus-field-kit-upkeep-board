-- Draws the wheel of menu.lua from plain UMG widgets while the game runs. The pictures in the
-- menu folder are white shapes that get their colour here: one wedge for each number of mods,
-- and one for the options of a mod. They point up and are turned into place.

local Fonts = require("fonts")

local Wheel = { log = function(_) end, pictures = "" }

local SIZE = 640                        -- in widget units: the screen is 1080 high
local ICON, ICON_RADIUS = 64, 222       -- how far the icons are from the middle
local FULL = 920                        -- with the second layer around it
local OPTION_ICON, OPTION_RADIUS = 40, 383
local SLIDE_SECONDS, SLIDE_FROM = 0.16, 0.7     -- the options start under the big slices
local Z_IN_VIEWPORT = 60                -- above the panels of the mods
local VIS_VISIBLE, VIS_COLLAPSED, VIS_HIT_TEST_INVISIBLE = 0, 1, 3
local CENTER = 1                        -- ETextJustify

local function linear(v)
    v = v / 255
    return v <= 0.04045 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4
end
local function color(r, g, b, a) return { R = linear(r), G = linear(g), B = linear(b), A = a or 1 } end

local SHADE = color(0, 0, 0, 0.4)
local GREEN, MUTED, AMBER = color(230, 236, 201), color(169, 169, 146), color(252, 184, 38)
local HUB, HUB_EDGE = color(20, 22, 18, 0.95), color(125, 135, 104)
-- fill and edge of a wedge: off or on, and with the mouse over it
local LOOKS = {
    off = { color(20, 22, 18, 0.91), color(125, 135, 104) },
    offHover = { color(75, 83, 64, 0.96), color(238, 245, 207) },
    on = { color(43, 40, 22, 0.94), color(252, 184, 38) },
    onHover = { color(106, 77, 16, 0.96), color(255, 208, 105) },
}

local function valid(o) return o ~= nil and o.IsValid ~= nil and o:IsValid() end

local ui = nil                          -- the widgets of this world; the viewport keeps them alive
Wheel.OPTION_ANGLE = 34                 -- the width of an option, in degrees
function Wheel.forget() ui = nil end
function Wheel.alive() return ui ~= nil and valid(ui.widget) and ui.widget:IsInViewport() end
function Wheel.widget() return ui.widget end

local count = 0
local function construct(class, outer)
    count = count + 1
    local cls = StaticFindObject("/Script/UMG." .. class)
    if not valid(cls) then error("missing UMG class " .. class) end
    return StaticConstructObject(cls, outer, FName("IcarusVanillaPlusMenu_" .. class .. "_" .. count))
end

local function anchors(slot, x1, y1, x2, y2)
    slot:SetAnchors({ Minimum = { X = x1, Y = y1 }, Maximum = { X = x2, Y = y2 } })
end

local MIDDLE = { X = 0.5, Y = 0.5 }
-- Puts a widget with its middle at x, y, counted from the middle of the wheel.
local function place(panel, child, x, y, size)
    local slot = panel:AddChildToCanvas(child)
    anchors(slot, 0.5, 0.5, 0.5, 0.5)
    slot:SetAlignment(MIDDLE)
    slot:SetPosition({ X = x, Y = y })
    if size then slot:SetSize({ X = size, Y = size }) else slot:SetAutoSize(true) end
end

local function show(widget, on)
    if widget then widget:SetVisibility(on and VIS_HIT_TEST_INVISIBLE or VIS_COLLAPSED) end
end

local function texture(world, file)
    local ok, tex = pcall(function()
        return StaticFindObject("/Script/Engine.Default__KismetRenderingLibrary"):ImportFileAsTexture2D(world, file)
    end)
    if ok and valid(tex) then return tex end
    Wheel.log("could not load " .. file)
end

local function image(tree, panel, tex, x, y, size)
    if not tex then return nil end
    local img = construct("Image", tree)
    img:SetBrushFromTexture(tex, false)     -- the widget keeps the picture alive
    img:SetVisibility(VIS_HIT_TEST_INVISIBLE)
    place(panel, img, x, y, size)
    return img
end

local function setColor(tb, c) tb:SetColorAndOpacity({ SpecifiedColor = c, ColorUseRule = 0 }) end

local function label(tree, panel, font, size, c, x, y)
    local tb = construct("TextBlock", tree)
    Fonts.apply(tb, font, size)
    tb:SetJustification(CENTER)
    tb:SetVisibility(VIS_HIT_TEST_INVISIBLE)
    setColor(tb, c)
    place(panel, tb, x, y)
    return tb
end

-- The whole screen is one see-through checkbox, so every click counts, wherever the mouse is.
local STYLE_IMAGES = {
    "UncheckedImage", "UncheckedHoveredImage", "UncheckedPressedImage",
    "CheckedImage", "CheckedHoveredImage", "CheckedPressedImage",
}
local function clickCatcher(tree, root)
    local cb = construct("CheckBox", tree)
    cb.IsFocusable = false                  -- keeps the keyboard focus on the menu
    cb.WidgetStyle.CheckBoxType = 1         -- toggle button: all of it can be clicked
    for _, name in ipairs(STYLE_IMAGES) do cb.WidgetStyle[name].DrawAs = 0 end
    local shade = construct("Border", tree)
    shade:SetBrushColor(SHADE)
    cb:AddChild(shade)
    local slot = root:AddChildToCanvas(cb)
    anchors(slot, 0, 0, 1, 1)
    slot:SetOffsets({ Left = 0, Top = 0, Right = 0, Bottom = 0 })
    return cb
end

local function direction(degrees, radius)
    local a = math.rad(degrees)
    return radius * math.sin(a), -radius * math.cos(a)
end

local function wedge(tree, panel, fill, edge, size, degrees)
    local w = { fill = image(tree, panel, fill, 0, 0, size), edge = image(tree, panel, edge, 0, 0, size) }
    if w.fill then w.fill:SetRenderTransformAngle(degrees) end
    if w.edge then w.edge:SetRenderTransformAngle(degrees) end
    return w
end

-- A name on two lines, when it is longer than fits.
local function split(name, most)
    if #name <= most then return name, false end
    local text, found = name:gsub(" (%S+)$", "\n%1")
    return text, found > 0
end

local function icons(w, tree, panel, world, e, x, y, size)
    w.icon = image(tree, panel, texture(world, e.icon), x, y, size)
    if e.lit ~= "" then w.lit = image(tree, panel, texture(world, e.lit), x, y, size) end
end

-- The second layer of one slice, in a panel of its own that is hidden at first.
local function layer(tree, parent, world, s, turn, fill, edge)
    local l = { panel = construct("CanvasPanel", tree), wedges = {} }
    l.panel:SetVisibility(VIS_COLLAPSED)
    place(parent, l.panel, 0, 0, FULL)
    local n = #s.options
    for i, o in ipairs(s.options) do
        local degrees = turn + (i - (n + 1) / 2) * Wheel.OPTION_ANGLE
        local x, y = direction(degrees, OPTION_RADIUS)
        local w = wedge(tree, l.panel, fill, edge, FULL, degrees)
        local text, two = split(o.label or "", 10)
        icons(w, tree, l.panel, world, o, x, y - (two and 22 or 14), OPTION_ICON)
        w.name = label(tree, l.panel, "body", 13, GREEN, x, y + (two and 22 or 20))
        if o.label then w.name:SetText(FText(text)) else w.says = true end
        l.wedges[i] = w
    end
    return l
end

local function build(pc, slices, key)
    local outer = FindFirstOf("GameInstance")
    if not valid(outer) then outer = pc end
    local widget = construct("UserWidget", outer)
    local tree = construct("WidgetTree", widget)
    widget.WidgetTree = tree
    widget.bIsFocusable = true
    local root = construct("CanvasPanel", tree)
    tree.RootWidget = root
    local u = { widget = widget, wedges = {}, checked = false }
    u.catcher = clickCatcher(tree, root)
    local panel = construct("CanvasPanel", tree)
    place(root, panel, 0, 0, FULL)

    local world, n = pc:GetWorld(), #slices
    local fill = texture(world, Wheel.pictures .. "wedge-" .. n .. ".png")
    local edge = texture(world, Wheel.pictures .. "wedge-" .. n .. "-edge.png")
    -- The options are added first, so they lie under the big slices.
    u.layers = {}
    local optionFill, optionEdge
    for i, s in ipairs(slices) do
        if #s.options > 1 then
            optionFill = optionFill or texture(world, Wheel.pictures .. "option.png")
            optionEdge = optionEdge or texture(world, Wheel.pictures .. "option-edge.png")
            u.layers[i] = layer(tree, panel, world, s, (i - 1) / n * 360, optionFill, optionEdge)
        end
    end
    for i, s in ipairs(slices) do
        local degrees = (i - 1) / n * 360
        local x, y = direction(degrees, ICON_RADIUS)
        local text, two = split(s.name, 13)
        local w = wedge(tree, panel, fill, edge, SIZE, degrees)
        icons(w, tree, panel, world, s, x, y - (two and 30 or 20), ICON)
        label(tree, panel, "body", 14, GREEN, x, y + (two and 26 or 28)):SetText(FText(text))
        if s.toggles then w.state = label(tree, panel, "title", 10, MUTED, x, y + (two and 58 or 51)) end
        u.wedges[i] = w
    end

    local hub = image(tree, panel, texture(world, Wheel.pictures .. "hub.png"), 0, 0, SIZE)
    if hub then hub:SetColorAndOpacity(HUB) end
    local hubEdge = image(tree, panel, texture(world, Wheel.pictures .. "hub-edge.png"), 0, 0, SIZE)
    if hubEdge then hubEdge:SetColorAndOpacity(HUB_EDGE) end
    u.action = label(tree, panel, "title", 18, AMBER, 0, -16)
    u.name = label(tree, panel, "body", 13, GREEN, 0, 16)
    label(tree, panel, "title", 9, MUTED, 0, 58):SetText(FText(key .. " CLOSES"))

    widget:SetVisibility(VIS_COLLAPSED)
    widget:AddToViewport(Z_IN_VIEWPORT)
    return u
end

-- Colours a slice or an option, and says whether it is on.
local function paint(w, on, hover)
    local look = (on and "on" or "off") .. (hover and "Hover" or "")
    if w.look ~= look then
        w.look = look
        if w.fill then w.fill:SetColorAndOpacity(LOOKS[look][1]) end
        if w.edge then w.edge:SetColorAndOpacity(LOOKS[look][2]) end
    end
    if w.on == on then return end
    w.on = on
    show(w.icon, not (on and w.lit))
    show(w.lit, on)
    if w.says then w.name:SetText(FText(on and "Hide" or "Show")) end
    if w.state then
        w.state:SetText(FText(on and "ON" or "OFF"))
        setColor(w.state, on and AMBER or MUTED)
    end
end

-- Lets the options of one slice slide out, and hides those of the slice before.
local function slide(at)
    if ui.out ~= at then
        local old = ui.layers[ui.out]
        if old then old.panel:SetVisibility(VIS_COLLAPSED) end
        ui.out, ui.since, ui.still = at, os.clock(), false
    end
    local new = ui.layers[at]
    if not new or ui.still then return end
    local t = math.min(1, (os.clock() - ui.since) / SLIDE_SECONDS)
    ui.still = t == 1
    local eased = 1 - (1 - t) ^ 3
    local scale = SLIDE_FROM + (1 - SLIDE_FROM) * eased
    new.panel:SetRenderScale({ X = scale, Y = scale })
    new.panel:SetRenderOpacity(eased)
    new.panel:SetVisibility(VIS_HIT_TEST_INVISIBLE)
end

-- Shows the wheel, or brings the open one up to date. at and option: what the mouse points at.
-- target: the option that a click would choose.
function Wheel.show(pc, world, slices, key, at, option, target)
    local which = { world }
    for _, s in ipairs(slices) do
        which[#which + 1] = s.mod .. ":" .. s.name
        for _, o in ipairs(s.options) do which[#which + 1] = o.id .. "=" .. (o.label or "") end
    end
    which = table.concat(which, " ")
    if ui and ui.which ~= which and ui.world == world and Wheel.alive() then ui.widget:RemoveFromParent() end
    if not ui or ui.which ~= which or not Wheel.alive() then
        ui = build(pc, slices, key)
        ui.which, ui.world = which, world
    end

    for i, s in ipairs(slices) do
        paint(ui.wedges[i], s.on, at == i)
        if ui.layers[i] then
            for j, o in ipairs(s.options) do paint(ui.layers[i].wedges[j], o.on, at == i and option == j) end
        end
    end
    slide(at or 0)
    local action = not target and "" or target.opens and "OPEN" or target.on and "HIDE" or "SHOW"
    local name = target and target.name or "Point at a mod"
    if ui.told ~= action .. name then
        ui.told = action .. name
        ui.action:SetText(FText(action))
        ui.name:SetText(FText(name))
    end
    if not ui.shown then
        ui.shown = true
        ui.checked = ui.catcher:IsChecked()     -- a click from last time doesn't count
        ui.widget:SetVisibility(VIS_VISIBLE)
    end
end

function Wheel.hide()
    if not ui then return end
    ui.shown = false
    if Wheel.alive() then ui.widget:SetVisibility(VIS_COLLAPSED) end
end

-- True once for each click.
function Wheel.clicked()
    local now = ui.catcher:IsChecked()
    local clicked = now ~= ui.checked
    ui.checked = now
    return clicked
end

-- Where the mouse is, in widget units from the middle of the screen, or nil.
function Wheel.pointer(pc)
    local lib = StaticFindObject("/Script/UMG.Default__WidgetLayoutLibrary")
    local px, scale, at = lib:GetViewportSize(pc), lib:GetViewportScale(pc), lib:GetMousePositionOnViewport(pc)
    if not px or not at or not scale or scale <= 0 or px.X <= 0 then return nil end
    return at.X - px.X / scale / 2, at.Y - px.Y / scale / 2
end

return Wheel
