-- Edit mode: an outline over each HUD element's shown bounds that drags it with everything anchored to it, an Anchor
-- button on each outline that picks a target and a side from a diagram menu, or clears its anchor, snapping with guides
-- over a grid, a Shift click that locks onto an element for H, J, K and L to nudge, and a toolbar with a snap toggle,
-- Reset positions, Done and a one line hint under it.
local anchormenu = require("src/anchormenu")
local bardefs = require("src/bardefs")
local controls = require("src/controls")
local draw = require("src/draw")
local layout = require("src/layout")
local showrules = require("src/showrules")
local stackpanel = require("src/stackpanel")
local util = require("src/util")

local editmode = {}

local set = draw.set
local rect = draw.rect
local text = draw.text
local hitArea = draw.hitArea
local on = draw.on
local button = controls.button
local cursor = draw.cursor
local hideAll = draw.hideAll
local FONTS = draw.FONTS
local COLOURS = draw.COLOURS

-- HUD elements in stacking order, later ones on top, with the cooldown bars in use between BELOW and ABOVE and the
-- custom buff groups last. A cooldown bar or buff group takes its label from deps.label.
local BELOW = {
  { name = "player", label = "Player" },
  { name = "target", label = "Target" },
}
for _, def in ipairs(bardefs.BARS) do
  if def.name == bardefs.STACKS[1] then
    BELOW[#BELOW + 1] = { name = bardefs.GROUP, label = "Stack bars" }
  end
  BELOW[#BELOW + 1] = { name = def.name, label = def.label }
end
local ABOVE = {
  { name = "targetDebuffs", label = "Target debuffs" },
  { name = "playerDebuffs", label = "Player debuffs" },
  { name = "upkeepBuffs", label = "Upkeep buffs" },
  { name = "combatBuffs", label = "Combat buffs" },
  { name = "party", label = "Party" },
  { name = "meter", label = "Damage meter" },
  { name = "ammoIcon", label = "Ammo icon" },
  { name = "ammoText", label = "Ammo text" },
  { name = "sidebar", label = "Group sidebar" },
}
local LABELS = {}
for _, list in ipairs({ BELOW, ABOVE }) do
  for _, entry in ipairs(list) do
    LABELS[entry.name] = entry.label
  end
end

-- Rough width of a small-font character, for sizing tags to their text.
local CHAR_W = 6
local TAG_H = 16
-- Elements shorter than this, or narrower than their tag and button, show both above their outline, and only
-- from hovering them until another element is hovered.
local HEADER_INSIDE_H = 40
-- The side of the handle in the corner of an element that can be resized.
local HANDLE = 10
local TOOLBAR_W = 660
local TOOLBAR_H = 44
local HINT_H = 22
local HINT = "Drag to move. Shift click to nudge with H J K L or edit the stack bars. Ctrl Shift click lists overlaps."
-- UI units a Shift press may wander on each axis and still count as a click, which locks onto the element.
local CLICK_SLOP = 3
local WHITE = draw.opaque(COLOURS.highlight)
-- Hidden displays' outlines, faint so the ones still shown stand out.
local HIDDEN_RGBA = (COLOURS.highlight << 8) | 0x99
-- Pixels within which a drag snaps, and the grid it falls back to, drawn with brighter lines every 64 px and a
-- teal line up the window's center. Canvas colours are 0xRRGGBBAA.
local SNAP_RANGE = 6
local GRID = 16
-- The overlap panel: its width, row height and most rows, and how near in px two displays count as neighbours.
local PANEL_W = 220
local PANEL_ROW = 26
local PANEL_ROWS = 14
local NEAR = 8

-- The names in rects, a list of { name, x, y, w, h } in list order, that touch or sit within gap px of name's rect
-- or of one already gathered, in list order.
function editmode.cluster(rects, name, gap)
  local function near(a, b)
    local dx = math.max(a.x - (b.x + b.w), b.x - (a.x + a.w), 0)
    local dy = math.max(a.y - (b.y + b.h), b.y - (a.y + a.h), 0)
    return dx <= gap and dy <= gap
  end
  local inside = { [name] = true }
  local grew = true
  while grew do
    grew = false
    for _, r in ipairs(rects) do
      if not inside[r.name] then
        for _, other in ipairs(rects) do
          if inside[other.name] and near(r, other) then
            inside[r.name], grew = true, true
            break
          end
        end
      end
    end
  end
  local names = {}
  for _, r in ipairs(rects) do
    if inside[r.name] then
      names[#names + 1] = r.name
    end
  end
  return names
end
local GRID_MAJOR = 64
local GRID_RGBA = 0xFFFFFF12
local GRID_MAJOR_RGBA = 0xFFFFFF24
local GRID_CENTER_RGBA = (COLOURS.accent << 8) | 0x73

-- deps: { saved = src/settings, elements = src/view elements by name, view = src/view, label = function returning a
-- cooldown group's title by element name, reset = function asking to reset positions, done = function run by the
-- toolbar's Done, changed = function run as edit mode opens or closes, typed = optional function above 0 while typed
-- keys may be going into a text field, when the nudge keys do nothing, style = the combat style in hand, stackAway =
-- src/resourcebars' away, refresh = function redrawing the HUD }. Returns { open, editing, stale, escape, placeAll,
-- stackStyle, destroy }; escape handles Esc while editing. An element whose inUse is false, such as a bar whose rule is
-- never, gets no overlay while editing. An element with a resize, { start, by(dx, dy), finish, cancel } as src/meter
-- gives, gets a handle in its overlay's corner that drags its size, saved on release and put back by leaving edit mode
-- mid drag. src/options builds edit mode as it opens, since the plugin layer's dynamic ids are shared by every plugin,
-- and leaving destroys it.
function editmode.create(root, deps)
  local saved = deps.saved
  local elements = deps.elements

  local function labelOf(name)
    if name == bardefs.GROUP then
      local style = saved.stacksPerStyle() and showrules.STYLE_LABELS[saved.stackStyle()]
      return (style and style .. " bars" or LABELS[name]) .. (elements[name].empty and ", empty" or "")
    end
    return LABELS[name] or deps.label(name) or name
  end

  -- Whether name is the stack bars group or one of its bars out of it.
  local function isStack(name)
    return name == bardefs.GROUP or util.indexOf(bardefs.STACKS, name) ~= nil
  end

  -- The resource bars name stands for: itself, those in the stack bars group, or nil for any other element.
  local function barsOf(name)
    return name == bardefs.GROUP and saved.groupedStacks() or bardefs.BY_NAME[name] and { name } or nil
  end

  -- Whether every bar name stands for matches its anchored parent's width, or nil with no bar or no parent above or
  -- below it.
  local function matching(name)
    local bars, anchor = barsOf(name), saved.anchors()[name]
    if bars == nil or #bars == 0 or anchor == nil or anchor.side == "left" or anchor.side == "right" then
      return nil
    end
    for _, bar in ipairs(bars) do
      if saved.bars()[bar].match ~= "parent" then
        return false
      end
    end
    return true
  end

  -- The text on an anchored element's button, such as "Rotation, right, bottom  x", the x saying a click clears it.
  local function anchorText(anchor)
    return labelOf(anchor.target) .. ", " .. anchor.side .. ", " .. anchor.align .. "  x"
  end

  -- Every element's position resolved through its anchor, and the rect each anchored one was placed against, set by
  -- mode.placeAll as edit mode opens.
  local resolved = saved.positions()
  local against = {}
  local overlays = {}
  -- Overlay names in build order, and the ones hidden from the overlap panel until it closes.
  local order = {}
  local hiddenNames = {}
  -- The name of the overlap panel row under the cursor, whose display outlines white.
  local panelHover = nil
  -- move: the element being dragged, with whether Shift was held at the press and the cursor has strayed past
  -- CLICK_SLOP; pick: { name, hover, target } while choosing what name anchors to.
  local move = nil
  local pick = nil
  -- The element whose tag and button the shared header shows while it floats: the locked one, or else the last
  -- one hovered.
  local floatOwner = nil
  -- sizing: { name, startX, startY } while name's resize handle is dragged, with the cursor as the press began.
  local sizing = nil
  -- The overlay a Shift click locked onto, or nil. Its header shows over it until it is unlocked.
  local locked = nil
  -- Shift and Ctrl as their key events report them; Keyboard.IsShiftDown reads false inside Event.Logic.
  local shiftHeld = false
  local ctrlHeld = false
  local refreshOverlays, pressOverlay, releaseOverlay, pressButton, hoverOverlay, dragTo, pressHandle, releaseHandle
  local lock, openPanel, placeHidden, openStackPanel, closeStackPanel, pressFit
  local stackPanel = nil
  -- The window's size in UI units, read on entering edit mode.
  local screenW = 0
  local screenH = 0

  -- The grid, drawn on entering edit mode with snapping on, and redrawn only when the window size changed.
  local grid = draw.new(ui.Canvas, root)
  set(grid, "hidden", true)
  local gridW = nil
  local gridH = nil

  local function drawGrid()
    if gridW == screenW and gridH == screenH then
      return
    end
    gridW = screenW
    gridH = screenH
    grid:SetPos(0, 0)
    grid:SetSize(screenW, screenH)
    grid:Clear()
    local cx = screenW // 2
    for dx = GRID, cx, GRID do
      local rgba = dx % GRID_MAJOR == 0 and GRID_MAJOR_RGBA or GRID_RGBA
      grid:AddRectangle(cx - dx, 0, 1, screenH, rgba)
      grid:AddRectangle(cx + dx, 0, 1, screenH, rgba)
    end
    for dy = GRID, screenH, GRID do
      grid:AddRectangle(0, screenH - dy, screenW, 1, dy % GRID_MAJOR == 0 and GRID_MAJOR_RGBA or GRID_RGBA)
    end
    grid:AddRectangle(cx, 0, 1, screenH, GRID_CENTER_RGBA)
  end

  -- The outlines of hidden displays, built under every overlay so they never cross a tag or a shown display.
  local hiddenOutlines = draw.new(ui.Canvas, root)
  set(hiddenOutlines, "hidden", true)

  -- A clear hit area over the window, under the dim and every overlay, shown while an element is locked so a click
  -- on empty space unlocks it.
  local blank = hitArea(rect(root, COLOURS.accent, 0, 0, 0, 0))
  set(blank, "alpha", 0)
  set(blank, "hidden", true)
  on(blank, "ONCLICK", function()
    lock(nil)
  end)

  -- Dims the HUD under the overlays while picking.
  local dim = hitArea(rect(root, COLOURS.border, 0, 0, 0, 0))
  set(dim, "alpha", 0.5)
  set(dim, "hidden", true)

  -- Sizes o's tag to its element's current label, which says when it is locked, and moves its button beside it.
  local function showLabel(o)
    o.title = labelOf(o.name)
    o.label = o.title .. (o == locked and " locked" or "")
    o.tagW = #o.label * CHAR_W + 10
    set(o.tag, "content", o.label)
    draw.size(o.tagBg, o.tagW, TAG_H)
    draw.size(o.tag, o.tagW - 5, TAG_H)
    draw.pos(o.button, 2 + o.tagW, 2)
    draw.pos(o.buttonText, 8 + o.tagW, 2)
  end

  local function overlay(name, element)
    local o = { name = name, element = element }
    -- The clear hit area under the overlay, which takes its hover and its press. While pressed it covers the
    -- window, since the client releases a press as soon as the cursor leaves the pressed component.
    o.grab = hitArea(rect(root, COLOURS.accent, 0, 0, 0, 0))
    set(o.grab, "alpha", 0)
    set(o.grab, "hidden", true)
    o.layer = draw.new(ui.Layer, root)
    o.tint = rect(o.layer, COLOURS.accent, 0, 0, 0, 0)
    o.edge = draw.outline(o.layer, COLOURS.accent, 2)
    o.tagBg = rect(o.layer, COLOURS.accent, 2, 2, 0, TAG_H)
    o.tag = text(o.layer, FONTS.small, ui.AlignMode.TOPLEFT, 7, 2, 0, TAG_H)
    set(o.tag, "rgb", COLOURS.accentText)
    set(o.tag, "isShadowed", false)
    o.button = hitArea(rect(o.layer, COLOURS.panel, 0, 2, 0, TAG_H))
    o.buttonText = text(o.layer, FONTS.small, ui.AlignMode.TOPLEFT, 0, 2, 200, TAG_H)
    -- The tag and button, and the header's width with the button's current text.
    o.header = { o.tagBg, o.tag, o.button, o.buttonText }
    o.buttonW = #"Anchor" * CHAR_W + 12
    showLabel(o)
    on(o.grab, "ONCLICK", function(_, x)
      pressOverlay(o, x)
    end)
    on(o.grab, "ONRELEASE", function()
      releaseOverlay(o)
    end)
    on(o.grab, "ONMOUSEOVER", function()
      hoverOverlay(o, true)
    end)
    on(o.grab, "ONMOUSELEAVE", function()
      hoverOverlay(o, false)
    end)
    on(o.button, "ONCLICK", function()
      pressButton(o)
    end)
    -- An element with a resize gets a handle in its bottom right corner: a mark on the overlay, and a clear hit
    -- area over it on root, built after the overlay's own so it takes the press.
    if element.resize ~= nil then
      o.handleMark = rect(o.layer, COLOURS.highlight, 0, 0, HANDLE, HANDLE)
      o.handle = hitArea(rect(root, COLOURS.accent, 0, 0, HANDLE, HANDLE))
      set(o.handle, "alpha", 0)
      set(o.handle, "hidden", true)
      on(o.handle, "ONCLICK", function(_, x)
        pressHandle(o, x)
      end)
      on(o.handle, "ONRELEASE", function()
        releaseHandle(o)
      end)
    end
    set(o.layer, "hidden", true)
    return o
  end

  local function addOverlay(name)
    if elements[name] ~= nil then
      overlays[name] = overlay(name, elements[name])
      order[#order + 1] = name
    end
  end
  for _, entry in ipairs(BELOW) do
    addOverlay(entry.name)
  end
  for _, name in ipairs(saved.groupNames()) do
    addOverlay(name)
  end
  for _, entry in ipairs(ABOVE) do
    addOverlay(entry.name)
  end
  for _, name in ipairs(saved.buffGroupNames()) do
    addOverlay(name)
  end

  -- Fills a header button and colours its text to read on that fill: light text on the dark panel, dark text
  -- on the light chip and picking fills.
  local function paintButton(bg, label, fill)
    local plain = fill == COLOURS.panel
    set(bg, "rgb", fill)
    set(label, "rgb", plain and COLOURS.text or COLOURS.accentText)
    set(label, "isShadowed", plain)
  end

  -- The locked element's white outline, built after every overlay so no other covers it.
  local front = draw.new(ui.Layer, root)
  local frontEdge = draw.outline(front, COLOURS.highlight, 2)
  set(front, "hidden", true)

  -- One header for small and locked elements, built after every overlay so it draws above them all and its button
  -- takes the click. It sits above floatOwner.
  local float = draw.new(ui.Layer, root)
  local floatTagBg = rect(float, COLOURS.accent, 0, 0, 0, TAG_H)
  local floatTag = text(float, FONTS.small, ui.AlignMode.TOPLEFT, 5, 0, 200, TAG_H)
  set(floatTag, "rgb", COLOURS.accentText)
  set(floatTag, "isShadowed", false)
  local floatButton = hitArea(rect(float, COLOURS.panel, 0, 0, 0, TAG_H))
  local floatButtonText = text(float, FONTS.small, ui.AlignMode.TOPLEFT, 0, 0, 200, TAG_H)
  on(floatButton, "ONCLICK", function()
    pressButton(floatOwner)
  end)
  -- A resource bar's Match parent button, teal with a tick while on.
  local fitButton = hitArea(rect(float, COLOURS.panel, 0, 0, 0, TAG_H))
  local fitText = text(float, FONTS.small, ui.AlignMode.TOPLEFT, 0, 0, 200, TAG_H)
  set(fitText, "content", "Match parent")
  local fitTick = draw.new(ui.Canvas, float)
  draw.size(fitTick, 12, 10)
  draw.tick(fitTick, COLOURS.accentText)
  on(fitButton, "ONCLICK", function()
    pressFit(floatOwner)
  end)
  set(float, "hidden", true)

  -- Whether o's tag and button show in the shared header, built over every overlay, in place of its own: when it
  -- is too small for its own, a resource bar, or locked, so no overlapping element covers its button.
  local function floats(o)
    return o.small or o == locked
  end

  -- Shows the shared header above floatOwner when it floats and is placed, with its tag and button text, and the
  -- front outline over it when it is locked, unless its own dashed pick outline shows.
  local function placeFloat()
    local o = floatOwner
    local shown = o ~= nil and floats(o) and o.at ~= nil
    set(float, "hidden", not shown)
    set(front, "hidden", not shown or o ~= locked or (pick ~= nil and pick.name == o.name))
    if not shown then
      return
    end
    local b = o.element.bounds
    draw.place(front, o.at.x + b.x, o.at.y + b.y, o.at.anchorX, o.at.anchorY)
    draw.size(front, b.w, b.h)
    draw.placeOutline(frontEdge, 2, 2, math.max(0, b.w - 4), math.max(0, b.h - 4))
    draw.place(float, o.at.x + b.x, o.at.y + b.y - TAG_H - 2, o.at.anchorX, o.at.anchorY)
    local match = matching(o.name)
    local fits = match ~= nil and pick == nil
    local fitW = #"Match parent" * CHAR_W + (match and 28 or 12)
    draw.size(float, o.tagW + o.buttonW + (fits and fitW or 0), TAG_H)
    draw.size(floatTagBg, o.tagW, TAG_H)
    set(floatTag, "content", o.label)
    draw.pos(floatButton, o.tagW, 0)
    draw.size(floatButton, o.buttonW, TAG_H)
    paintButton(floatButton, floatButtonText, o.buttonFill or COLOURS.panel)
    draw.pos(floatButtonText, o.tagW + 6, 0)
    set(floatButtonText, "content", o.buttonContent or "Anchor")
    hideAll({ fitButton, fitText }, not fits)
    set(fitTick, "hidden", not (fits and match))
    if fits then
      local x = o.tagW + o.buttonW
      draw.pos(fitButton, x, 0)
      draw.size(fitButton, fitW, TAG_H)
      paintButton(fitButton, fitText, match and COLOURS.accent or COLOURS.panel)
      draw.pos(fitTick, x + 6, (TAG_H - 10) // 2)
      draw.pos(fitText, x + (match and 22 or 6), 0)
    end
  end

  -- Dashed outlines over the picking element and where the chosen spot would put it, and a guide line across
  -- the window on each axis a drag snapped.
  local pickOutline = draw.new(ui.Canvas, root)
  local landing = draw.new(ui.Canvas, root)
  local guideX = rect(root, COLOURS.accent, 0, 0, 1, 0)
  local guideY = rect(root, COLOURS.accent, 0, 0, 0, 1)
  hideAll({ pickOutline, landing, guideX, guideY }, true)

  -- Shows the guides at x and y from the window's bottom center, hiding each that is nil.
  local function showGuides(x, y)
    set(guideX, "hidden", x == nil)
    set(guideY, "hidden", y == nil)
    if x ~= nil then
      draw.place(guideX, x, -screenH, 0.5, 1)
      draw.size(guideX, 1, screenH)
    end
    if y ~= nil then
      draw.place(guideY, -screenW // 2, y, 0.5, 1)
      draw.size(guideY, screenW, 1)
    end
  end

  -- Places o over its element at pos, sized to the element's shown bounds. The layer clips what it holds, so
  -- an element too small for its tag and button hides them and uses the shared header above it.
  local function placeOverlay(o, pos)
    local b = o.element.bounds
    o.at = pos
    o.small = b.h < HEADER_INSIDE_H or b.w < o.tagW + o.buttonW + 4 or barsOf(o.name) ~= nil
    draw.place(o.layer, pos.x + b.x, pos.y + b.y, pos.anchorX, pos.anchorY)
    draw.size(o.layer, b.w, b.h)
    draw.size(o.tint, b.w, b.h)
    if move == nil or move.name ~= o.name then
      draw.place(o.grab, pos.x + b.x, pos.y + b.y, pos.anchorX, pos.anchorY)
      draw.size(o.grab, b.w, b.h)
    end
    draw.placeOutline(o.edge, 2, 2, math.max(0, b.w - 4), math.max(0, b.h - 4))
    if o.handle ~= nil then
      local hx, hy = b.w - HANDLE - 2, b.h - HANDLE - 2
      draw.pos(o.handleMark, hx, hy)
      if sizing == nil or sizing.name ~= o.name then
        draw.place(o.handle, pos.x + b.x + hx, pos.y + b.y + hy, pos.anchorX, pos.anchorY)
        draw.size(o.handle, HANDLE, HANDLE)
      end
    end
    hideAll(o.header, floats(o))
    if o == floatOwner then
      placeFloat()
    end
  end

  -- Places every element and overlay at r, positions by name.
  local function placeAt(r)
    for name, o in pairs(overlays) do
      deps.view.place(elements[name], r[name])
      placeOverlay(o, r[name])
    end
  end

  -- Draws a dashed box of w by h on canvas at x, y from the window's bottom center.
  local function dashedAt(canvas, x, y, w, h)
    draw.place(canvas, x, y, 0.5, 1)
    draw.size(canvas, w, h)
    draw.dashedBox(canvas, w, h, 2, WHITE)
    set(canvas, "hidden", false)
  end

  local function rectOf(name)
    return layout.rect(resolved[name], elements[name].bounds)
  end

  -- Draws a thin dashed outline where each hidden display sits.
  function placeHidden()
    set(hiddenOutlines, "hidden", next(hiddenNames) == nil)
    if next(hiddenNames) == nil then
      return
    end
    draw.size(hiddenOutlines, screenW, screenH)
    hiddenOutlines:Clear()
    for name in pairs(hiddenNames) do
      if resolved[name] ~= nil then
        local r = rectOf(name)
        draw.dashedBoxAt(hiddenOutlines, screenW // 2 + r.x, screenH + r.y, r.w, r.h, 1, HIDDEN_RGBA)
      end
    end
  end

  -- The stack bars hidden with their group.
  local hiddenBars = {}

  -- Hides name's display, for the stack bars group its bars, or lets it show.
  local function conceal(name, hidden)
    draw.conceal(overlays[name].element.layer, hidden)
    if name == bardefs.GROUP then
      hiddenBars = hidden and { table.unpack(saved.groupedStacks()) } or hiddenBars
      for _, bar in ipairs(hiddenBars) do
        draw.conceal(elements[bar].layer, hidden)
      end
    end
  end

  -- Hides name's display until the overlap panel closes, with its overlay and the hit areas over it, or shows it
  -- again. placeHidden then redraws the outlines.
  local function setShown(name, shown)
    local o = overlays[name]
    hiddenNames[name] = not shown or nil
    conceal(name, not shown)
    set(o.layer, "hidden", not shown)
    set(o.grab, "hidden", not shown)
    if o.handle ~= nil then
      set(o.handle, "hidden", not shown)
    end
    if not shown and locked == o then
      lock(nil)
    end
    if not shown and floatOwner == o then
      floatOwner = nil
      placeFloat()
    end
  end

  -- Shows every display the overlap panel hid.
  local function showEvery()
    for name in pairs(hiddenNames) do
      setShown(name, true)
    end
    placeHidden()
  end

  -- The overlap panel, built on the first Ctrl and Shift click and docked under the toolbar's right end: the
  -- displays at the click, each with a Shown tick, and Show all. Hovering a row outlines its display in white.
  local panel = nil
  local function buildPanel()
    local layer = draw.new(ui.Layer, root)
    draw.place(layer, TOOLBAR_W // 2 - PANEL_W, 14 + TOOLBAR_H + HINT_H + 6, 0.5, 0)
    local p = { layer = layer, rows = {}, names = {} }
    p.edge = rect(layer, COLOURS.border, 0, 0, PANEL_W, 0)
    p.bg = hitArea(rect(layer, COLOURS.panel, 1, 1, PANEL_W - 2, 0))
    local heading = text(layer, FONTS.body, ui.AlignMode.TOPLEFT, 10, 4, PANEL_W - 20, 22)
    set(heading, "content", "Displays at the click")
    set(heading, "rgb", COLOURS.highlight)
    p.showAll = button(layer, "Show all", 10, 0, PANEL_W - 20, 28, false, function()
      showEvery()
      p.show()
    end)
    p.note = text(layer, FONTS.small, ui.AlignMode.TOPLEFT, 10, 0, PANEL_W - 20, 16)
    set(p.note, "content", "Esc closes and shows all again.")
    set(p.note, "rgb", COLOURS.dimText)

    local function row(i)
      if p.rows[i] ~= nil then
        return p.rows[i]
      end
      local y = 30 + (i - 1) * PANEL_ROW
      local r = { hit = hitArea(rect(layer, COLOURS.panel, 1, y, PANEL_W - 2, PANEL_ROW)) }
      r.label = text(layer, FONTS.small, ui.AlignMode.TOPLEFT, 10, y + 5, PANEL_W - 50, PANEL_ROW - 6)
      r.check = controls.check(layer, PANEL_W - 30, y + 3, 20, function(ticked)
        setShown(r.name, ticked)
        placeHidden()
        p.show()
      end)
      on(r.hit, "ONMOUSEOVER", function()
        panelHover = r.name
        refreshOverlays()
      end)
      on(r.hit, "ONMOUSELEAVE", function()
        if panelHover == r.name then
          panelHover = nil
          refreshOverlays()
        end
      end)
      p.rows[i] = r
      return r
    end

    -- Shows the rows for p.names, each reading its display's name, and ", hidden" while it is.
    function p.show()
      local n = #p.names
      for i, name in ipairs(p.names) do
        local r = row(i)
        r.name = name
        local hidden = hiddenNames[name] ~= nil
        set(r.label, "content", labelOf(name) .. (hidden and ", hidden" or ""))
        set(r.label, "rgb", hidden and COLOURS.dimText or COLOURS.text)
        r.check.show(not hidden)
        hideAll({ r.hit, r.label, r.check.check }, false)
      end
      for i = n + 1, #p.rows do
        hideAll({ p.rows[i].hit, p.rows[i].label, p.rows[i].check.check }, true)
      end
      local y = 30 + n * PANEL_ROW + 6
      p.showAll.group.place(10, y)
      draw.pos(p.note, 10, y + 34)
      draw.size(layer, PANEL_W, y + 56)
      draw.size(p.edge, PANEL_W, y + 56)
      draw.size(p.bg, PANEL_W - 2, y + 54)
      p.closed = false
      set(layer, "hidden", false)
    end

    function p.close()
      p.closed = true
      showEvery()
      panelHover = nil
      set(layer, "hidden", true)
      refreshOverlays()
    end
    return p
  end

  -- Lists in the overlap panel name's display first, then those in use that touch or sit near it, or near one
  -- already listed, up to PANEL_ROWS.
  function openPanel(name)
    local rects = {}
    for _, n in ipairs(order) do
      if resolved[n] ~= nil and elements[n].inUse ~= false then
        local r = rectOf(n)
        rects[#rects + 1] = { name = n, x = r.x, y = r.y, w = r.w, h = r.h }
      end
    end
    if stackPanel ~= nil and stackPanel.isOpen() then
      lock(nil)
    end
    panel = panel or buildPanel()
    local names = editmode.cluster(rects, name, NEAR)
    table.remove(names, util.indexOf(names, name))
    table.insert(names, 1, name)
    panel.names = { table.unpack(names, 1, PANEL_ROWS) }
    panel.show()
  end

  -- Shows the overlay of each element in use that the overlap panel does not hide, and lets go of one gone out of use,
  -- such as a stack bar after a weapon swap.
  local function showOverlays()
    for name, o in pairs(overlays) do
      local gone = o.element.inUse == false
      set(o.layer, "hidden", gone or hiddenNames[name] ~= nil)
      set(o.grab, "hidden", gone or hiddenNames[name] ~= nil)
      if o.handle ~= nil then
        set(o.handle, "hidden", gone or hiddenNames[name] ~= nil)
      end
      if gone and move ~= nil and move.name == name then
        move = nil
        showGuides(nil, nil)
      end
      if gone and locked == o then
        local group = overlays[bardefs.GROUP]
        lock(isStack(name) and o ~= group and group.element.inUse ~= false and group or nil)
      end
      if gone and floatOwner == o then
        floatOwner = nil
        placeFloat()
      end
    end
  end

  local mode = {}

  -- Opens the stack bars panel, built the first time the group or a bar out of it is locked and docked where the
  -- overlap panel is, which closes for it.
  function openStackPanel()
    if panel ~= nil and not panel.closed then
      panel.close()
    end
    stackPanel = stackPanel
      or stackpanel.create(root, TOOLBAR_W // 2 - stackpanel.WIDTH, 14 + TOOLBAR_H + HINT_H + 6, {
        saved = saved,
        style = deps.style,
        away = deps.stackAway,
        changed = function()
          deps.refresh()
          mode.placeAll()
        end,
      })
    stackPanel.open()
  end
  function closeStackPanel()
    if stackPanel ~= nil then
      stackPanel.close()
    end
  end

  -- Places every element and its overlay from the saved positions and anchors, keeping a drag under way at the
  -- cursor. main.lua calls it on a tick where a cooldown row's bounds changed.
  function mode.placeAll()
    showOverlays()
    resolved, against = deps.view.arrange(elements, saved.positions(), saved.anchors(), saved.homes())
    for name, o in pairs(overlays) do
      placeOverlay(o, resolved[name])
    end
    if move ~= nil and move.to ~= nil then
      dragTo(move.cursorX, move.cursorY)
    end
    if pick ~= nil then
      local r = rectOf(pick.name)
      dashedAt(pickOutline, r.x, r.y, r.w, r.h)
    end
    placeHidden()
    local group = overlays[bardefs.GROUP]
    if group ~= nil and group.title ~= labelOf(bardefs.GROUP) then
      refreshOverlays()
    end
    if stackPanel ~= nil then
      stackPanel.show()
    end
  end

  -- The combat style whose stack bars show, while the stack bars panel is open.
  function mode.stackStyle()
    return stackPanel ~= nil and stackPanel.style() or nil
  end

  -- Toolbar: Edit mode with Reset positions and Done over a strip with the hint, or the pick prompt with Cancel.
  local toolbar = draw.new(ui.Layer, root)
  toolbar:SetSize(TOOLBAR_W, TOOLBAR_H + HINT_H)
  toolbar:SetPos(-TOOLBAR_W // 2, 14, 0.5, 0)
  rect(toolbar, COLOURS.border, 0, 0, TOOLBAR_W, TOOLBAR_H)
  hitArea(rect(toolbar, COLOURS.panel, 1, 1, TOOLBAR_W - 2, TOOLBAR_H - 2))
  local hintEdge = rect(toolbar, COLOURS.border, 0, TOOLBAR_H - 1, TOOLBAR_W, HINT_H + 1)
  local hintBg = hitArea(rect(toolbar, COLOURS.panel, 1, TOOLBAR_H, TOOLBAR_W - 2, HINT_H - 1))
  local hint = text(toolbar, FONTS.small, ui.AlignMode.CENTRE, 1, TOOLBAR_H, TOOLBAR_W - 2, HINT_H - 1)
  set(hint, "content", HINT)
  set(hint, "rgb", COLOURS.dimText)
  local title = text(toolbar, FONTS.body, ui.AlignMode.TOPLEFT, 14, 1, 80, TOOLBAR_H - 2)
  set(title, "content", "Edit mode")
  local snapToggle = hitArea(rect(toolbar, COLOURS.button, 98, 7, 86, 30))
  local snapLabel = text(toolbar, FONTS.body, ui.AlignMode.CENTRE, 98, 7, 86, 30)
  local shiftHint = text(toolbar, FONTS.small, ui.AlignMode.TOPLEFT, 196, 1, 190, TOOLBAR_H - 2)
  set(shiftHint, "content", "Hold Shift to move freely")
  set(shiftHint, "rgb", COLOURS.dimText)
  local prompt = text(toolbar, FONTS.body, ui.AlignMode.TOPLEFT, 14, 1, 380, TOOLBAR_H - 2)
  local escHint = text(toolbar, FONTS.small, ui.AlignMode.TOPLEFT, 400, 1, 100, TOOLBAR_H - 2)
  set(escHint, "content", "Esc cancels")
  set(escHint, "rgb", COLOURS.dimText)
  set(toolbar, "hidden", true)

  local editing = false
  local setEditing, cancelPick
  local reset = button(toolbar, "Reset positions", TOOLBAR_W - 206, 7, 120, 30, false, deps.reset)
  local done = button(toolbar, "Done", TOOLBAR_W - 79, 7, 72, 30, "accent", function()
    setEditing(false)
    deps.done()
  end)
  local cancel = button(toolbar, "Cancel", TOOLBAR_W - 91, 7, 84, 30, false, function()
    cancelPick()
  end)

  local function showToolbar()
    local picking = pick ~= nil
    hideAll(
      { title, snapToggle, snapLabel, shiftHint, reset.bg, reset.label, done.bg, done.label, hintEdge, hintBg, hint },
      picking
    )
    hideAll({ prompt, escHint, cancel.bg, cancel.label }, not picking)
  end

  -- The snap toggle reads Snap on in light chip colours or Snap off as a plain button, and the grid shows only
  -- while snapping is on.
  local function showSnap()
    local snap = saved.snap()
    set(snapToggle, "rgb", snap and COLOURS.chip or COLOURS.button)
    set(snapLabel, "content", snap and "Snap on" or "Snap off")
    set(snapLabel, "rgb", snap and COLOURS.accentText or COLOURS.text)
    set(snapLabel, "isShadowed", not snap)
    if snap and editing then
      drawGrid()
    end
    set(grid, "hidden", not (snap and editing))
  end

  on(snapToggle, "ONCLICK", function()
    saved.setSnap(not saved.snap())
    showSnap()
  end)

  -- The anchor menu, opened once the picking element has a target. Hovering a spot shows a dashed landing
  -- outline where the element would sit; clicking one saves the anchor.
  local menu = anchormenu.create(root, {
    hover = function(spot)
      set(landing, "hidden", spot == nil)
      if spot == nil or pick == nil or pick.target == nil then
        return
      end
      local b = elements[pick.name].bounds
      local anchor = { side = spot.side, align = spot.align, gap = 0, offset = 0 }
      local x, y = layout.place(anchor, rectOf(pick.target), b.w, b.h)
      dashedAt(landing, x, y, b.w, b.h)
    end,
    choose = function(spot)
      if pick == nil or pick.target == nil then
        return
      end
      local anchor = { target = pick.target, side = spot.side, align = spot.align, gap = 0, offset = 0 }
      anchor.follow = pick.target == bardefs.GROUP
      saved.setAnchor(pick.name, anchor)
      cancelPick()
      mode.placeAll()
    end,
  })

  local function closeMenu()
    menu.close()
    set(landing, "hidden", true)
    if pick ~= nil then
      pick.target = nil
    end
  end

  local function openMenu(target)
    pick.target = target
    menu.open("Anchor " .. labelOf(pick.name) .. " to " .. labelOf(target), labelOf(target))
  end

  -- Overlay looks: a teal tint and outline, white and dashed while picking, white when hovered as a target or
  -- locked. Each button reads Anchor, Picking, or the anchor it holds.
  function refreshOverlays()
    local anchors = saved.anchors()
    for name, o in pairs(overlays) do
      local isPicking = pick ~= nil and pick.name == name
      local hovered = pick ~= nil and pick.hover == name
      local white = hovered or o == locked or name == panelHover
      set(o.tint, "rgb", (isPicking or white) and COLOURS.highlight or COLOURS.accent)
      set(o.tint, "alpha", isPicking and 0.08 or white and 0.14 or 0.15)
      hideAll(o.edge, isPicking)
      for _, side in ipairs(o.edge) do
        set(side, "rgb", white and COLOURS.highlight or COLOURS.accent)
      end
      local content = "Anchor"
      local fill = COLOURS.panel
      if isPicking then
        content = "Picking"
        fill = COLOURS.highlight
      elseif anchors[name] ~= nil then
        content = anchorText(anchors[name])
        fill = COLOURS.chip
      end
      showLabel(o)
      set(o.buttonText, "content", content)
      paintButton(o.button, o.buttonText, fill)
      o.buttonContent = content
      o.buttonFill = fill
      o.buttonW = #content * CHAR_W + 12
      draw.size(o.button, o.buttonW, TAG_H)
      if resolved[name] ~= nil then
        placeOverlay(o, resolved[name])
      end
    end
  end

  local function startPick(o)
    pick = { name = o.name }
    set(prompt, "content", "Click the element to anchor " .. labelOf(o.name) .. " to")
    draw.size(dim, tonumber(root.width) or 0, tonumber(root.height) or 0)
    set(dim, "hidden", false)
    local r = rectOf(o.name)
    dashedAt(pickOutline, r.x, r.y, r.w, r.h)
    showToolbar()
    refreshOverlays()
  end

  function cancelPick()
    if pick == nil then
      return
    end
    closeMenu()
    pick = nil
    hideAll({ dim, pickOutline }, true)
    showToolbar()
    refreshOverlays()
  end

  -- Opens the menu for target o, or says why the picking element cannot anchor to it.
  local function choose(o)
    if not layout.canAnchor(saved.anchors(), pick.name, o.name) then
      closeMenu()
      local reason = o.name == pick.name and (labelOf(o.name) .. " cannot anchor to itself")
        or (labelOf(o.name) .. " is anchored to " .. labelOf(pick.name))
      set(prompt, "content", reason)
      return
    end
    openMenu(o.name)
  end

  -- Has the bars o stands for match their anchored parent's width, or go back to what each starts with, which for
  -- adrenaline, matching its parent from the start, is its own width.
  function pressFit(o)
    local match = matching(o.name)
    for _, bar in ipairs(barsOf(o.name)) do
      local own = bardefs.defaults(bar).match
      saved.setBar(bar, "match", not match and "parent" or own ~= "parent" and own)
    end
    deps.refresh()
    mode.placeAll()
  end

  function pressButton(o)
    if pick ~= nil then
      if pick.name == o.name then
        cancelPick()
      else
        choose(o)
      end
    elseif saved.anchors()[o.name] ~= nil then
      -- A bar that matched the parent it had keeps the width it has.
      for _, bar in ipairs(matching(o.name) and barsOf(o.name) or {}) do
        saved.setBar(bar, "width", elements[bar].width())
      end
      saved.setPosition(o.name, resolved[o.name])
      saved.setAnchor(o.name, nil)
      deps.refresh()
      mode.placeAll()
      refreshOverlays()
    else
      startPick(o)
    end
  end

  -- Locks onto o, or unlocks with nil. The shared header stays on a locked element while others are hovered.
  function lock(o)
    locked = o
    set(blank, "hidden", o == nil)
    if o ~= nil then
      floatOwner = o
      draw.size(blank, screenW, screenH)
    end
    if o ~= nil and isStack(o.name) then
      openStackPanel()
    else
      closeStackPanel()
    end
    refreshOverlays()
  end

  function hoverOverlay(o, hovered)
    if hovered and floatOwner ~= o and locked == nil then
      floatOwner = o
      placeFloat()
    end
    if pick == nil or pick.name == o.name then
      return
    end
    if hovered then
      pick.hover = o.name
    elseif pick.hover == o.name then
      pick.hover = nil
    end
    refreshOverlays()
  end

  -- A press starts dragging o's element with everything anchored to it; the drag re-resolves anchors with o's
  -- own anchor set aside, so o follows the cursor.
  function pressOverlay(o, x)
    if pick ~= nil then
      choose(o)
      return
    end
    draw.pressAt(o.grab, x)
    local mx, my = cursor()
    if mx == nil then
      return
    end
    local positions = {}
    local free = {}
    local bounds = {}
    for name, pos in pairs(resolved) do
      positions[name] = pos
    end
    for name, anchor in pairs(saved.anchors()) do
      if name ~= o.name then
        free[name] = anchor
      end
    end
    local rects = {}
    for name, element in pairs(elements) do
      bounds[name] = element.bounds
      if element.inUse ~= false then
        rects[name] = rectOf(name)
      end
    end
    -- The window snaps like an element, so its edges and center lines win over the grid.
    local targets = layout.snapTargets(rects, saved.anchors(), o.name)
    targets[#targets + 1] = { x = -screenW // 2, y = -screenH, w = screenW, h = screenH }
    move = {
      name = o.name,
      shift = shiftHeld,
      ctrl = ctrlHeld,
      startX = mx,
      startY = my,
      from = resolved[o.name],
      positions = positions,
      free = free,
      bounds = bounds,
      targets = targets,
    }
    draw.place(o.grab, 0, 0, 0, 0)
    draw.size(o.grab, screenW, screenH)
  end

  -- A press on o's handle starts resizing its element, which a release saves. While pressed the handle covers
  -- the window, as a dragged overlay's hit area does.
  function pressHandle(o, x)
    if pick ~= nil then
      choose(o)
      return
    end
    draw.pressAt(o.handle, x)
    local mx, my = cursor()
    if mx == nil then
      return
    end
    sizing = { name = o.name, startX = mx, startY = my }
    o.element.resize.start()
    draw.place(o.handle, 0, 0, 0, 0)
    draw.size(o.handle, screenW, screenH)
  end

  function releaseHandle(o)
    if sizing == nil or sizing.name ~= o.name then
      return
    end
    sizing = nil
    o.element.resize.finish()
    mode.placeAll()
  end

  -- Ends a resize without saving, putting the element's size back.
  local function cancelSize()
    if sizing == nil then
      return
    end
    local o = overlays[sizing.name]
    sizing = nil
    o.element.resize.cancel()
    mode.placeAll()
  end

  -- Ends a move without saving, putting everything back where it was.
  local function cancelMove()
    if move == nil then
      return
    end
    move = nil
    showGuides(nil, nil)
    mode.placeAll()
  end

  -- Saves o's element at position to, or its new gap and offset when it is anchored, captured against the rect it
  -- was placed against, as a target with no size or none built places it against its own target's edge, and places
  -- everything again.
  local function drop(o, to)
    local anchor = saved.anchors()[o.name]
    if anchor ~= nil then
      local captured = layout.capture(
        layout.rect(to, o.element.bounds),
        against[o.name] or rectOf(anchor.target),
        anchor.side,
        anchor.align
      )
      captured.target, captured.follow = anchor.target, anchor.follow
      saved.setAnchor(o.name, captured)
    else
      saved.setPosition(o.name, to)
    end
    mode.placeAll()
  end

  -- Dropping saves the dragged element as drop does. A Shift press whose cursor never strayed past CLICK_SLOP is a
  -- click instead: it puts the element back and locks onto it, or unlocks it when it is locked.
  function releaseOverlay(o)
    if move == nil or move.name ~= o.name then
      return
    end
    local m = move
    move = nil
    showGuides(nil, nil)
    if m.shift and not m.strayed and m.ctrl then
      mode.placeAll()
      openPanel(o.name)
    elseif m.shift and not m.strayed then
      mode.placeAll()
      lock(locked ~= o and o or nil)
    elseif m.to == nil then
      placeOverlay(o, o.at)
    else
      drop(o, m.to)
    end
  end

  -- Enters edit mode, or leaves it, which destroys edit mode.
  function setEditing(enabled)
    if not enabled then
      cancelPick()
      cancelMove()
      cancelSize()
      mode.destroy()
      deps.changed()
      return
    end
    editing = true
    floatOwner = nil
    placeFloat()
    set(toolbar, "hidden", false)
    screenW = tonumber(root.width) or 0
    screenH = tonumber(root.height) or 0
    mode.placeAll()
    showToolbar()
    refreshOverlays()
    showSnap()
    deps.changed()
  end

  function mode.open()
    setEditing(true)
  end
  function mode.editing()
    return editing
  end

  -- Whether the bars and buff groups in use are no longer the ones outlined, so edit mode has to be built again.
  function mode.stale()
    for name, o in pairs(overlays) do
      if elements[name] ~= o.element then
        return true
      end
    end
    for _, list in ipairs({ saved.groupNames(), saved.buffGroupNames() }) do
      for _, name in ipairs(list) do
        if elements[name] ~= nil and overlays[name] == nil then
          return true
        end
      end
    end
    return false
  end

  -- Esc puts back a row held in the stack bars panel, then cancels a pick, then closes the overlap panel and shows what
  -- it hid, then unlocks a locked element, or leaves edit mode, which puts back a move under way.
  function mode.escape()
    if stackPanel ~= nil and stackPanel.cancel() then
      return
    elseif pick ~= nil then
      cancelPick()
    elseif panel ~= nil and not panel.closed then
      panel.close()
    elseif locked ~= nil and move == nil and sizing == nil then
      lock(nil)
    else
      setEditing(false)
    end
  end

  -- Moves the locked element by dx, dy and saves it as a drop does, unless a move, resize or pick is under way.
  local function nudge(dx, dy)
    if locked == nil or move ~= nil or sizing ~= nil or pick ~= nil then
      return
    end
    local from = resolved[locked.name]
    drop(locked, { x = from.x + dx, y = from.y + dy, anchorX = from.anchorX, anchorY = from.anchorY })
  end

  -- The UI units each of H, J, K and L moves a locked element by, left, down, up and right, on every press and key
  -- repeat.
  local nudges = {
    [GameKey.H] = { -1, 0 },
    [GameKey.J] = { 0, 1 },
    [GameKey.K] = { 0, -1 },
    [GameKey.L] = { 1, 0 },
  }
  -- Shift held, tracked for a drag, and H, J, K and L, which nudge the locked element unless they are being typed
  -- into chat.
  Event.KeyDown.Subscribe("runeuiEditModeKeys", function(e)
    if e.gameKey == GameKey.SHIFT then
      shiftHeld = true
    elseif e.gameKey == GameKey.CONTROL then
      ctrlHeld = true
    end
    local step = nudges[e.gameKey]
    if step ~= nil and not (deps.typed ~= nil and deps.typed() > 0) then
      nudge(step[1], step[2])
    end
  end)
  Event.KeyUp.Subscribe("runeuiEditModeKeys", function(e)
    if e.gameKey == GameKey.SHIFT then
      shiftHeld = false
    elseif e.gameKey == GameKey.CONTROL then
      ctrlHeld = false
    end
  end)
  -- A modifier's release goes to another window once this one loses focus, so losing it counts as a release.
  Event.WindowFocusChanged.Subscribe("runeuiEditModeKeys", function(e)
    if not e.hasFocus then
      shiftHeld = false
      ctrlHeld = false
    end
  end)

  -- Places the dragged element for the cursor at mx, my in whole UI units with its chain, snapping unless
  -- snapping is off or Shift is held.
  function dragTo(mx, my)
    move.cursorX = mx
    move.cursorY = my
    move.strayed = move.strayed or math.abs(mx - move.startX) > CLICK_SLOP or math.abs(my - move.startY) > CLICK_SLOP
    local from = move.from
    local x = math.floor(from.x + mx - move.startX + 0.5)
    local y = math.floor(from.y + my - move.startY + 0.5)
    local lineX = nil
    local lineY = nil
    if saved.snap() and not shiftHeld then
      local b = move.bounds[move.name]
      local snapped = layout.snap({ x = x + b.x, y = y + b.y, w = b.w, h = b.h }, move.targets, SNAP_RANGE, GRID)
      x = snapped.x - b.x
      y = snapped.y - b.y
      lineX = snapped.guideX
      lineY = snapped.guideY
    end
    showGuides(lineX, lineY)
    move.to = { x = x, y = y, anchorX = from.anchorX, anchorY = from.anchorY }
    move.positions[move.name] = move.to
    placeAt(deps.view.resolve(elements, move.positions, move.free, saved.homes(), move.bounds))
  end

  -- Moves the drag with the cursor on every rendered frame. It returns before reading the mouse unless a move
  -- or a resize is under way, and before drawing unless the cursor moved.
  local lastX = nil
  local lastY = nil
  Event.Draw.Subscribe("runeuiEditMode", function()
    if stackPanel ~= nil then
      stackPanel.follow()
    end
    if move == nil and sizing == nil then
      return
    end
    local mx, my = cursor()
    if mx == nil or (mx == lastX and my == lastY) then
      return
    end
    lastX = mx
    lastY = my
    if move ~= nil then
      dragTo(mx, my)
    elseif overlays[sizing.name].element.resize.by(mx - sizing.startX, my - sizing.startY) then
      mode.placeAll()
    end
  end)

  -- Destroys every component edit mode built and drops its handlers, once. Leaving edit mode runs it.
  local destroyed = false
  function mode.destroy()
    if destroyed then
      return
    end
    destroyed = true
    editing = false
    if sizing ~= nil then
      overlays[sizing.name].element.resize.cancel()
      sizing = nil
    end
    for name in pairs(hiddenNames) do
      conceal(name, false)
    end
    for _, c in ipairs({
      toolbar,
      blank,
      dim,
      pickOutline,
      grid,
      guideX,
      guideY,
      landing,
      float,
      front,
      hiddenOutlines,
    }) do
      c:Destroy()
    end
    if panel ~= nil then
      panel.layer:Destroy()
    end
    if stackPanel ~= nil then
      stackPanel.destroy()
      stackPanel = nil
    end
    menu.destroy()
    for _, o in pairs(overlays) do
      o.layer:Destroy()
      o.grab:Destroy()
      if o.handle ~= nil then
        o.handle:Destroy()
      end
    end
    Event.Draw.Unsubscribe("runeuiEditMode")
    Event.KeyDown.Unsubscribe("runeuiEditModeKeys")
    Event.KeyUp.Unsubscribe("runeuiEditModeKeys")
    Event.WindowFocusChanged.Unsubscribe("runeuiEditModeKeys")
  end

  return mode
end

return editmode
