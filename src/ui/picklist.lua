-- The list that opens under one of the options window's select boxes: names under headings, the one in use marked, with
-- what the player can do to each: drag it to another place by its grip, rename it, copy it or delete it.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local labels = require("src/settings/labels")
local listdrag = require("src/ui/listdrag")
local marks = require("src/ui/marks")
local panel = require("src/ui/panel")
local rowlist = require("src/ui/rowlist")

local picklist = {}

local W = draw.WINDOW
local LEFT, RIGHT = ui.AlignMode.TOPLEFT, ui.AlignMode.BOTTOMRIGHT
local ROW, MARK, ICON, PAD = 28, 24, 22, 10
local NOTE_W = 34
-- What an entry can have done to it, in the order the marks show, by the key of the entry that does it.
local ACTIONS = { "rename", "copy", "remove" }

-- What an entry's marks take at its right. Each has a place of its own, so those of one kind line up.
local function marksWidth(item)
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
  draw.rect(parent, W.border, x + 1, y + 1, w - 2, h - 2)
  local labelW = w - marks.SIZE - 20
  local label = draw.windowText(parent, draw.FONTS.body, LEFT, x + 8, y, labelW, h)
  marks.draw(parent, "down", x + w - marks.SIZE - 6, y + (h - marks.SIZE) // 2, W.accent)
  draw.on(edge, "ONCLICK", onClick)
  return function(name)
    draw.set(label, "content", labels.windowCut(name, labelW, draw.POINTS.body))
  end
end

-- A list on parent, which spans the window. closed, optional, runs as it closes. Returns { isOpen, close, follow,
-- cancel, open(at, entries, options), show(entries) }: open lists entries under the box at, { x, y, w, h }, and show
-- lists others in the open one.
--
-- An entry is { id, label, note } and, each optional, picture { icon, initials, background }, press() in place of
-- options.pick for one that is no choice, and rename(), copy() and remove(). One with heading has a label alone.
--
-- options: { chosen, the id in use; most, the most rows that show at once; pick(id); move(id, to), optional, which puts
-- a grip on each entry that can move; fixed, optional, how many at the top cannot }.
function picklist.create(parent, closed)
  -- What the open list shows, the src/ui/rowlist and the src/ui/listdrag that show it, or nil while it is closed.
  local entries, options = nil, nil
  local list, grips = nil, nil
  local box = panel.create(parent, function()
    list.destroy()
    list, grips = nil, nil
    if closed ~= nil then
      closed()
    end
  end)
  local p = { isOpen = box.isOpen }

  function p.close()
    p.cancel()
    box.close()
  end

  local function build(row, w)
    row.bg = draw.hitArea(draw.rect(row.layer, W.panel, 0, 0, w, ROW))
    row.face = draw.rect(row.layer, W.panel, 1, 1, w - 2, ROW - 2)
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

  local function fill(row, item)
    local chosen = not item.heading and item.press == nil and item.id == options.chosen
    controls.paintChosen(row.bg, row.face, chosen, W.panel)
    local picture = item.picture
    draw.hideAll({ row.tile, row.icon, row.initials }, picture == nil)
    if picture ~= nil then
      draw.set(row.tile, "rgb", picture.background)
      draw.iconOrInitials(row.icon, row.initials, picture)
    end
    draw.pos(row.label, picture and PAD + ICON + 8 or options.move and not item.press and listdrag.TEXT_X or PAD, 0)
    draw.set(row.label, "content", item.label)
    draw.set(row.label, "rgb", (item.heading or item.press) and W.accent or W.text)
    for _, action in ipairs(ACTIONS) do
      row.marks[action].hide(item[action] == nil)
    end
    draw.pos(row.note, row.w - PAD - marksWidth(item) - NOTE_W, 0)
    draw.set(row.note, "content", item.note or "")
  end

  -- The width every entry's label, note, picture and marks need.
  local function width()
    local w = 0
    for _, item in ipairs(entries) do
      local before = item.picture and ICON + 8 or options.move and listdrag.TEXT_X - PAD or 0
      local after = (item.note and NOTE_W or 0) + marksWidth(item)
      w = math.max(w, labels.windowWidth(item.label, draw.POINTS.body) + before + after + 3 * PAD)
    end
    return w
  end

  function p.show(others)
    entries = others
    list.show(entries)
  end

  function p.open(at, listed, given)
    p.close()
    entries, options = listed, given
    local rows = math.min(#entries, options.most)
    local scrolls = #entries > rows
    local w = math.max(at.w, width() + (scrolls and MARK or 0))
    local layer = box.open(nil, w, rows * ROW + 4, at)
    list = rowlist.create(layer, { x = 2, y = 2, w = w - 4, rows = rows }, ROW, scrolls, function(row, rowW)
      row.w = rowW
      build(row, rowW)
    end, fill)
    for i, entry in ipairs(entries) do
      if entry.id == options.chosen and entry.press == nil then
        list.first = i - rows // 2 - 1
      end
    end
    if options.move ~= nil then
      grips = listdrag.create(list.layer, 0, 0, w - 4, ROW, rows, {
        fixed = options.fixed,
        -- Those with a press, such as "+ New bar", are at the end and stay there.
        last = function()
          local index = #entries
          while index > 0 and entries[index].press ~= nil do
            index = index - 1
          end
          return index
        end,
        first = function()
          return list.first
        end,
        title = function(index)
          return entries[index].label
        end,
        dim = function(row, dimmed)
          draw.set(list.rows[row].label, "alpha", dimmed and 0.4 or 1)
        end,
        move = function(from, to)
          options.move(entries[from].id, to)
        end,
      })
      for _, grip in ipairs(list.wheel and grips.grips or {}) do
        list.wheel(grip)
      end
      list.filled = grips.show
    end
    p.show(entries)
  end

  -- Runs every frame, and reads nothing unless a grip or the scrollbar is held.
  function p.follow()
    if list ~= nil then
      list.follow()
      if grips ~= nil then
        grips.follow()
      end
    end
  end

  -- Lets go of a held grip or scrollbar. Returns whether one was.
  function p.cancel()
    return list ~= nil and (list.cancel() or grips ~= nil and grips.cancel())
  end

  return p
end

return picklist
