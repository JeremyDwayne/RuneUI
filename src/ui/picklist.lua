-- The list that opens under one of the options window's select boxes: names under headings, the one in use marked, with
-- what the player can do to each: tick it, drag it to another place by its dots, rename it, copy it or delete it.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local listdrag = require("src/ui/listdrag")
local marks = require("src/ui/marks")
local panel = require("src/ui/panel")
local rowlist = require("src/ui/rowlist")
local textfit = require("src/lib/textfit")

local picklist = {}

local W = draw.WINDOW
local LEFT, RIGHT = ui.AlignMode.TOPLEFT, ui.AlignMode.BOTTOMRIGHT
-- How tall each entry of a list is.
picklist.ROW = 28
local ROW, MARK, ICON, PAD = picklist.ROW, 24, 22, 10
local NOTE_W = 34
-- The space round the entries.
local EDGE = 2
-- How much further in an entry under a heading starts.
local INNER = 12
-- What an entry can have done to it, in the order the marks show, by the key of the entry that does it.
local ACTIONS = { "rename", "copy", "remove" }

-- What an entry's tick or marks take at its right. Each has a place of its own, so those of one kind line up.
local function marksWidth(item)
  if item.tick ~= nil then
    return controls.CHECK + PAD
  end
  for i, action in ipairs(ACTIONS) do
    if item[action] ~= nil then
      return (#ACTIONS - i + 1) * MARK
    end
  end
  return 0
end

-- A box that opens a list, w by h at x, y on parent: a name beside a gold down arrow. onClick() runs on a click.
-- Returns show(name).
function picklist.box(parent, x, y, w, h, onClick)
  local edge = draw.hitArea(draw.rect(parent, W.bronze, x, y, w, h))
  draw.inside(parent, W.border, x, y, w, h)
  local labelW = w - marks.SIZE - 20
  local label = draw.windowText(parent, draw.FONTS.body, LEFT, x + controls.ROW_PAD, y, labelW, h)
  marks.draw(parent, "down", x + w - marks.SIZE - 6, y + (h - marks.SIZE) // 2, W.accent)
  draw.on(edge, "ONCLICK", onClick)
  return function(name)
    draw.set(label, "content", textfit.windowCut(name, labelW, draw.POINTS.body))
  end
end

-- A list on parent, a layer over the window whose size is room, or over the game for nil. closed, optional, runs as it
-- closes. Returns { isOpen, close, open(at, entries, options), show(entries) }: open lists entries under the box at,
-- { x, y, w, h }, and show lists others in the open one.
--
-- An entry is { id, label, note } and, each optional, picture { icon, initials, background }, press() in place of
-- options.pick for one that is no choice, rename(), copy() and remove(), moves, whether it can be dragged, and inner,
-- whether it is under a heading. tick, { get(), set(on) }, puts a check box at its right, which leaves the list open,
-- in place of rename, copy and remove. One with heading has a label alone.
--
-- options: { chosen, the id in use; most, the most rows that show at once, or nil for as many as fit under the box;
-- pick(id); move(id, to), optional, which puts an entry at another place as it is dragged there }.
function picklist.create(parent, room, closed)
  -- What the open list shows, and the src/ui/rowlist that shows it, or nil while it is closed.
  local entries, options, list = nil, nil, nil
  -- Whether any of the entries has a tick.
  local ticks = false
  local box = panel.create(parent, room, function()
    list.destroy()
    list = nil
    if closed ~= nil then
      closed()
    end
  end)
  local p = { isOpen = box.isOpen, close = box.close }

  local function build(row, w)
    row.w = w
    row.bg = draw.hitArea(draw.rect(row.layer, W.panel, 0, 0, w, ROW))
    row.face = draw.inside(row.layer, W.panel, 0, 0, w, ROW)
    row.tile = draw.rect(row.layer, W.panel, PAD, (ROW - ICON) // 2, ICON, ICON)
    row.icon = draw.new(ui.Sprite, row.layer)
    draw.pos(row.icon, PAD, (ROW - ICON) // 2)
    draw.size(row.icon, ICON, ICON)
    row.initials = draw.windowText(row.layer, draw.FONTS.small, ui.AlignMode.CENTRE, PAD, 0, ICON, ROW)
    row.label = draw.windowText(row.layer, draw.FONTS.body, LEFT, PAD, 0, w - 2 * PAD, ROW)
    row.note = draw.windowText(row.layer, draw.FONTS.small, RIGHT, 0, 0, NOTE_W, ROW)
    row.marks = {}
    for i, action in ipairs(ACTIONS) do
      local x = w - PAD // 2 - (#ACTIONS - i + 1) * MARK
      row.marks[action] = marks.button(row.layer, action, x, (ROW - MARK) // 2, MARK, W.text, function()
        p.close()
        row.item[action]()
      end)
    end
    if ticks then
      row.check = controls.check(row.layer, w - PAD - controls.CHECK, (ROW - controls.CHECK) // 2, function(on)
        row.item.tick.set(on)
      end)
    end
    draw.on(row.bg, "ONCLICK", function()
      local item = row.item
      if item == nil or item.heading then
        return
      end
      p.close()
      if item.press ~= nil then
        item.press()
      else
        options.pick(item.id)
      end
    end)
  end

  -- Where an entry's label starts.
  local function labelX(item)
    if item.picture ~= nil then
      return PAD + ICON + 8
    elseif item.inner then
      return PAD + INNER
    end
    return options.move ~= nil and item.press == nil and listdrag.TEXT_X or PAD
  end

  -- What the note, and the tick or marks, of an entry take at its right.
  local function after(item)
    return (item.note and NOTE_W or 0) + marksWidth(item)
  end

  local function fill(row, item)
    local chosen = not item.heading and item.press == nil and item.id == options.chosen
    controls.paintChosen(row.bg, row.face, chosen, W.panel)
    local picture = item.picture
    draw.hideAll({ row.tile, row.icon, row.initials }, picture == nil)
    if picture ~= nil then
      draw.set(row.tile, "rgb", picture.background)
      draw.iconOrInitials(row.icon, row.initials, picture)
    end
    local x = labelX(item)
    draw.pos(row.label, x, 0)
    draw.set(row.label, "content", textfit.windowCut(item.label, row.w - x - after(item) - PAD, draw.POINTS.body))
    draw.set(row.label, "rgb", (item.heading or item.press) and W.accent or W.text)
    for _, action in ipairs(ACTIONS) do
      row.marks[action].hide(item[action] == nil)
    end
    if ticks then
      draw.set(row.check.check, "hidden", item.tick == nil)
      row.check.show(item.tick ~= nil and item.tick.get())
    end
    draw.pos(row.note, row.w - PAD - marksWidth(item) - NOTE_W, 0)
    draw.set(row.note, "content", item.note or "")
  end

  -- The width every entry's label, note, picture and marks need.
  local function width()
    local w = 0
    for _, item in ipairs(entries) do
      w = math.max(w, labelX(item) + textfit.windowWidth(item.label, draw.POINTS.body) + after(item) + 2 * PAD)
    end
    return w
  end

  function p.show(others)
    entries = others
    list.show(entries)
  end

  -- Draws the open list again, if there is one, for a tick that changed elsewhere.
  function p.redraw()
    if list ~= nil then
      list.refill()
    end
  end

  function p.open(at, listed, given)
    p.close()
    entries, options, ticks = listed, given, false
    for _, entry in ipairs(entries) do
      ticks = ticks or entry.tick ~= nil
    end
    local rows = math.min(#entries, options.most or (room.h - at.y - at.h - 2 * EDGE) // ROW)
    local scrolls = #entries > rows
    local w = math.max(at.w, width() + (scrolls and MARK or 0))
    w = room and math.min(room.w, w) or w
    local layer = box.open(nil, w, rows * ROW + 2 * EDGE, at)
    local area = { x = EDGE, y = EDGE, w = w - 2 * EDGE, rows = rows }
    list = rowlist.create(layer, area, ROW, scrolls, build, fill, options.move and {
      can = function(item)
        return item.moves == true
      end,
      move = function(item, to)
        options.move(item.id, to)
      end,
    })
    for i, entry in ipairs(entries) do
      if entry.id == options.chosen and entry.press == nil then
        list.first = i - rows // 2 - 1
      end
    end
    p.show(entries)
  end

  return p
end

return picklist
