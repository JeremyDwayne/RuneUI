-- Edit mode's overlap panel, opened beside a Ctrl and Shift click: Select all and Deselect all, then the displays at
-- the click, each with a tick that shows or hides it. Hovering a row outlines its display in white. A hidden display
-- keeps a faint dashed outline, and shows again as the panel closes.
local bardefs = require("src/settings/bardefs")
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local paint = require("src/ui/paint")
local util = require("src/lib/util")

local overlappanel = {}

local set = draw.set
local rect = draw.rect
local text = draw.text
local hitArea = draw.hitArea
local on = draw.on
local hideAll = draw.hideAll
local FONTS = draw.FONTS
local COLOURS = draw.COLOURS

local W = 220
local ROW_H = 26
-- The two buttons' top, height and width, and the first row's top.
local BUTTONS_Y = 30
local BUTTON_H = 28
local BUTTON_W = 97
local LIST_Y = BUTTONS_Y + BUTTON_H + 6
-- The most displays listed, and how near in px two count as neighbours.
local ROWS = 14
local NEAR = 8
-- The outlines of hidden displays, faint so the ones still shown stand out.
local HIDDEN_RGBA = (COLOURS.highlight << 8) | 0x99

-- The names in rects, a list of { name, x, y, w, h } in list order, that touch or sit within gap px of name's rect
-- or of one already gathered, in list order.
function overlappanel.cluster(rects, name, gap)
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

-- edit is what src/editmode/editmode shares with its parts. This is built before the overlays, so the outlines of
-- hidden displays cross no tag or shown display, while the panel itself is built the first time it opens. hidden
-- holds the names of the displays hidden, and hover that of the row under the mouse. It is a src/editmode/popups popup.
function overlappanel.create(edit)
  local panel = { hidden = {}, hover = nil, layer = nil, w = W, h = 0 }
  local outlines = draw.new(ui.Canvas, edit.root)
  set(outlines, "hidden", true)
  -- The stack bars hidden with their group.
  local hiddenBars = {}

  -- Draws a thin dashed outline where each hidden display sits.
  function panel.outline()
    set(outlines, "hidden", next(panel.hidden) == nil)
    if next(panel.hidden) == nil then
      return
    end
    draw.size(outlines, edit.w, edit.h)
    outlines:Clear()
    for name in pairs(panel.hidden) do
      if edit.resolved[name] ~= nil then
        local r = edit.rectOf(name)
        paint.dashedBox(outlines, edit.w // 2 + r.x, edit.h + r.y, r.w, r.h, 1, HIDDEN_RGBA)
      end
    end
  end

  -- Hides name's display, for the stack bars group its bars, or lets it show.
  local function conceal(name, hidden)
    local element = edit.overlays.byName[name].element
    draw.conceal(element.layer, hidden)
    -- The damage meter's hit areas are beside its layer.
    for _, area in ipairs(element.areas or {}) do
      draw.conceal(area, hidden)
    end
    if name == bardefs.GROUP then
      hiddenBars = hidden and { table.unpack(edit.saved.groupedStacks()) } or hiddenBars
      for _, bar in ipairs(hiddenBars) do
        draw.conceal(edit.elements[bar].layer, hidden)
      end
    end
  end

  -- Hides name's display and its overlay until the panel closes, or shows them again, for panel.outline to draw
  -- after.
  local function setShown(name, shown)
    local o = edit.overlays.byName[name]
    panel.hidden[name] = not shown or nil
    conceal(name, not shown)
    if not shown and edit.locked == o then
      edit.lock(nil)
    end
    edit.pick.place()
    edit.overlays.show(o, shown)
  end

  local function showEvery()
    for name in pairs(panel.hidden) do
      setShown(name, true)
    end
    panel.outline()
  end

  -- The panel's parts, once built: its layer, edge, bg and note, and a row for each display listed so far.
  local parts = nil
  local names = {}
  local show

  local function build()
    local layer = draw.new(ui.Layer, edit.root)
    panel.layer = layer
    parts = { layer = layer, rows = {} }
    parts.edge = rect(layer, COLOURS.border, 0, 0, W, 0)
    parts.bg = hitArea(rect(layer, COLOURS.panel, 1, 1, W - 2, 0))
    local heading = text(layer, FONTS.body, ui.AlignMode.TOPLEFT, 10, 4, W - 20, 22)
    set(heading, "content", "Displays at the click")
    set(heading, "rgb", COLOURS.highlight)
    controls.button(layer, "Select all", 10, BUTTONS_Y, BUTTON_W, BUTTON_H, false, function()
      showEvery()
      show()
    end)
    controls.button(layer, "Deselect all", W - 10 - BUTTON_W, BUTTONS_Y, BUTTON_W, BUTTON_H, false, function()
      for _, name in ipairs(names) do
        setShown(name, false)
      end
      panel.outline()
      show()
    end)
    parts.note = text(layer, FONTS.small, ui.AlignMode.TOPLEFT, 10, 0, W - 20, 16)
    set(parts.note, "content", "Esc closes and shows all again.")
    set(parts.note, "rgb", COLOURS.dimText)
  end

  -- The i-th row, built the first time the panel lists that many.
  local function row(i)
    if parts.rows[i] ~= nil then
      return parts.rows[i]
    end
    local y = LIST_Y + (i - 1) * ROW_H
    local r = { hit = hitArea(rect(parts.layer, COLOURS.panel, 1, y, W - 2, ROW_H)) }
    r.label = text(parts.layer, FONTS.small, ui.AlignMode.TOPLEFT, 10, y, W - 50, ROW_H)
    local checkY = y + (ROW_H - controls.CHECK) // 2
    r.check = controls.check(parts.layer, W - 10 - controls.CHECK, checkY, function(ticked)
      setShown(r.name, ticked)
      panel.outline()
      show()
    end)
    on(r.hit, "ONMOUSEOVER", function()
      panel.hover = r.name
      edit.overlays.refresh()
    end)
    on(r.hit, "ONMOUSELEAVE", function()
      if panel.hover == r.name then
        panel.hover = nil
        edit.overlays.refresh()
      end
    end)
    parts.rows[i] = r
    return r
  end

  -- Shows a row for each of names, reading its display's name, and ", hidden" while it is.
  function show()
    for i, name in ipairs(names) do
      local r = row(i)
      r.name = name
      local hidden = panel.hidden[name] ~= nil
      set(r.label, "content", edit.label(name) .. (hidden and ", hidden" or ""))
      set(r.label, "rgb", hidden and COLOURS.dimText or COLOURS.text)
      r.check.show(not hidden)
    end
    for i, r in ipairs(parts.rows) do
      hideAll({ r.hit, r.label, r.check.check }, i > #names)
    end
    local y = LIST_Y + #names * ROW_H + 6
    draw.pos(parts.note, 10, y)
    panel.h = y + 22
    draw.size(parts.layer, W, panel.h)
    draw.size(parts.edge, W, panel.h)
    draw.size(parts.bg, W - 2, panel.h - 2)
    set(parts.layer, "hidden", false)
  end

  -- Lists name's display first, then those in use that touch or sit near it, or near one already listed.
  function panel.open(name)
    local rects = {}
    for _, other in ipairs(edit.overlays.names) do
      if edit.resolved[other] ~= nil and edit.elements[other].inUse ~= false then
        local r = edit.rectOf(other)
        r.name = other
        rects[#rects + 1] = r
      end
    end
    if parts == nil then
      build()
    end
    names = overlappanel.cluster(rects, name, NEAR)
    table.remove(names, util.indexOf(names, name))
    table.insert(names, 1, name)
    names = { table.unpack(names, 1, ROWS) }
    show()
    edit.popups.close(panel)
    edit.popups.open(panel, name)
    panel.isOpen = true
  end

  -- Closes the panel and shows what it hid. Returns whether it was open.
  function panel.close()
    if not panel.isOpen then
      return false
    end
    panel.isOpen = false
    edit.popups.close(panel)
    showEvery()
    panel.hover = nil
    set(parts.layer, "hidden", true)
    edit.overlays.refresh()
    return true
  end

  function panel.destroy()
    for name in pairs(panel.hidden) do
      conceal(name, false)
    end
    outlines:Destroy()
    if parts ~= nil then
      parts.layer:Destroy()
    end
  end

  return panel
end

return overlappanel
