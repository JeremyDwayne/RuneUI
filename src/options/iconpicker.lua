-- The popup the Cooldown manager opens to choose the picture an icon shows: a search over every icon in the game, and
-- a button that puts its own back. Built on open and destroyed on close, so it holds none of the plugin layer's ids
-- while closed.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local rowlist = require("src/ui/rowlist")
local tileicon = require("src/settings/tileicon")
local util = require("src/lib/util")

local iconpicker = {}

local set = draw.set
local rect = draw.rect
local text = draw.windowText
local FONTS = draw.FONTS
local COLOURS = draw.WINDOW

local PAD = 14
local TOP = 40
local FIELD_H = 24
local ICON_ROW = 36
local ROWS = 4
local BUTTON_H = 28
local ICON = 28
local KIND_W = 56
-- The width that surely fits one character of a name.
local NAME_CHAR_W = 8
iconpicker.H = TOP + FIELD_H + 6 + ROWS * ICON_ROW + 8 + BUTTON_H + 10

-- The popup w wide at x, y on parent. deps: { shown() returning the sprite the icon shows now and whether it is one
-- the player chose, pick(sprite) choosing one, nil for its own, find(query) returning src/options/iconsearch rows and
-- whether the game's items are still being read, reading() saying whether they still are }. Returns { open(name),
-- close, isOpen, redraw, follow }: name is the ability's, and redraw shows its icon as it is now.
function iconpicker.create(parent, x, y, w, deps)
  local p = {}
  local layer, list, none, own = nil, nil, nil, nil
  local query = ""
  local reading = false
  local listW = w - 2 * PAD
  local nameW = listW - rowlist.BAR_SPACE - ICON - KIND_W - 20

  -- Lists the icons the query finds, from the top, or from where the list is scrolled to when keep is true.
  local function fill(keep)
    local rows
    rows, reading = deps.find(query)
    if keep then
      list.items = rows
      list.refill()
    else
      list.show(rows)
    end
    set(none, "hidden", #rows > 0)
    set(none, "content", reading and "Still reading the game's items" or "No icon has that name")
  end

  local function buildRow(row)
    local rowW = listW - rowlist.BAR_SPACE
    row.bg = draw.hitArea(rect(row.layer, COLOURS.rowAlt, 0, 0, rowW, ICON_ROW - 2))
    row.face = rect(row.layer, COLOURS.rowAlt, 1, 1, rowW - 2, ICON_ROW - 4)
    rect(row.layer, COLOURS.border, 3, 3, ICON, ICON)
    rect(row.layer, tileicon.BACKGROUND, 4, 4, ICON - 2, ICON - 2)
    row.icon = draw.new(ui.Sprite, row.layer)
    draw.pos(row.icon, 4, 4)
    draw.size(row.icon, ICON - 2, ICON - 2)
    row.name = text(row.layer, FONTS.body, ui.AlignMode.TOPLEFT, ICON + 12, 8, nameW, 18)
    row.kind = text(row.layer, FONTS.small, ui.AlignMode.BOTTOMRIGHT, rowW - KIND_W - 8, 0, KIND_W, ICON_ROW - 2)
    draw.on(row.bg, "ONCLICK", function(_, _, cy)
      if row.item ~= nil and list.shows(row, cy) then
        deps.pick(row.item.sprite)
      end
    end)
  end

  local function fillRow(row, item)
    draw.icon(row.icon, item.sprite)
    set(row.name, "content", util.cut(item.name, nameW // NAME_CHAR_W))
    set(row.kind, "content", item.kind)
    controls.paintChosen(row.bg, row.face, item.sprite == deps.shown(), COLOURS.rowAlt)
  end

  local function build(name)
    layer = draw.new(ui.Layer, parent)
    draw.pos(layer, x, y)
    draw.size(layer, w, iconpicker.H)
    draw.hitArea(rect(layer, COLOURS.accent, 0, 0, w, iconpicker.H))
    rect(layer, COLOURS.popup, 1, 1, w - 2, iconpicker.H - 2)
    local title = text(layer, FONTS.body, ui.AlignMode.TOPLEFT, PAD, 12, w - 80, 20)
    set(title, "content", "Icon for " .. name)
    controls.closeButton(layer, w - controls.CLOSE_SIZE - 10, 9, p.close)

    local field = controls.inputField(layer, PAD, TOP, listW, FIELD_H, 30, true)
    set(field, "emptyText", "Find an icon")
    -- The field may report after the popup has closed.
    controls.onEdit(field, function(_, _, contents)
      local typed = (contents or ""):lower():match("^%s*(.-)%s*$")
      if layer ~= nil and typed ~= query then
        query = typed
        fill()
      end
    end)
    local listY = TOP + FIELD_H + 6
    list = rowlist.create(layer, PAD, listY, listW, ROWS * ICON_ROW, ICON_ROW, COLOURS.popup, buildRow, fillRow)
    none = text(layer, FONTS.body, ui.AlignMode.CENTRE, PAD, listY, listW, 60)
    own = controls.button(
      layer,
      "Use its own icon",
      PAD,
      iconpicker.H - BUTTON_H - 10,
      150,
      BUTTON_H,
      "dark",
      function()
        deps.pick(nil)
      end
    )
    list.bar.grip(layer, list.barX, list.barY)
  end

  function p.open(name)
    p.close()
    query = ""
    build(name)
    fill()
    p.redraw()
  end

  function p.close()
    if layer ~= nil then
      list.bar.destroy()
      draw.destroy(layer)
      layer = nil
    end
  end

  function p.isOpen()
    return layer ~= nil
  end

  function p.redraw()
    if layer ~= nil then
      own.group.set("hidden", not select(2, deps.shown()))
      list.refill()
    end
  end

  -- Runs every frame, to move a held scrollbar thumb, and to search again once every item is read.
  function p.follow()
    if layer == nil then
      return
    end
    list.bar.follow()
    if reading and not deps.reading() then
      fill(true)
    end
  end

  return p
end

return iconpicker
