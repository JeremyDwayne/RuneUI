-- The popup the Cooldown manager opens to change one ability's icon: how it looks large and at the bar's size, its zoom
-- and nudge, a search over every icon in the game, and a button that puts its own icon back. Built on open and
-- destroyed on close, so it holds none of the plugin layer's ids while closed.
local controls = require("src/controls")
local draw = require("src/draw")
local rowlist = require("src/rowlist")
local tileicon = require("src/tileicon")
local util = require("src/util")
local zoomicon = require("src/zoomicon")

local iconeditor = {}

local set = draw.set
local rect = draw.rect
local text = draw.windowText
local FONTS = draw.FONTS
local COLOURS = draw.WINDOW

iconeditor.W = 660
iconeditor.H = 252
local PAD = 14
local TOP = 40
local LARGE = 96
local ROW_STEP = 34
local LEFT_W = 238
local LIST_X = LEFT_W + 22
local LIST_W = iconeditor.W - LIST_X - PAD
local FIELD_H = 24
local ICON_ROW = 36
local ROWS = 4
local BUTTON_H = 28
local ICON = 28
local KIND_W = 56
local NAME_W = LIST_W - rowlist.BAR_SPACE - ICON - KIND_W - 20
-- The width that surely fits one character of a name.
local NAME_CHAR_W = 8
local STEPPERS = {
  { field = "zoom", label = "Zoom %", limits = tileicon.ZOOM },
  { field = "x", label = "Nudge across", limits = tileicon.NUDGE },
  { field = "y", label = "Nudge down", limits = tileicon.NUDGE },
}

-- The popup at x, y on parent. deps: { art(key) returning the ability's src/tileicon record or nil, set(key, field,
-- value) and reset(key) changing it, find(query) returning src/iconsearch rows and whether the game's items are still
-- being read, reading() saying whether they still are, closed() running after it closes }. Returns { open(view), close,
-- isOpen, shows(key), redraw, follow, destroy }: view is { key, name, icon, size, rgb }, the ability's own icon or nil,
-- the bar's icon size and the icon's background. redraw shows the ability's record as it is now.
function iconeditor.create(parent, x, y, deps)
  local p = {}
  local layer, view, list, none, reset = nil, nil, nil, nil, nil
  local previews, steppers = {}, {}
  local query = ""
  local reading = false

  local function shownIcon()
    local art = deps.art(view.key)
    return art and art.icon or view.icon, art
  end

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

  -- A tile side pixels square at tx, ty that shows the icon as a bar does.
  local function preview(tx, ty, side)
    rect(layer, COLOURS.border, tx, ty, side, side)
    local back = rect(layer, view.rgb, tx + 1, ty + 1, side - 2, side - 2)
    set(back, "rgb", view.rgb)
    local clip, sprite = zoomicon.create(layer)
    draw.pos(clip, tx + 1, ty + 1)
    draw.size(clip, side - 2, side - 2)
    return { sprite = sprite, side = side - 2 }
  end

  local function buildRow(row)
    local w = LIST_W - rowlist.BAR_SPACE
    row.bg = draw.hitArea(rect(row.layer, COLOURS.rowAlt, 0, 0, w, ICON_ROW - 2))
    rect(row.layer, COLOURS.border, 3, 3, ICON, ICON)
    rect(row.layer, tileicon.BACKGROUND, 4, 4, ICON - 2, ICON - 2)
    row.icon = draw.new(ui.Sprite, row.layer)
    draw.pos(row.icon, 4, 4)
    draw.size(row.icon, ICON - 2, ICON - 2)
    row.name = text(row.layer, FONTS.body, ui.AlignMode.TOPLEFT, ICON + 12, 8, NAME_W, 18)
    row.kind = text(row.layer, FONTS.small, ui.AlignMode.BOTTOMRIGHT, w - KIND_W - 8, 0, KIND_W, ICON_ROW - 2)
    draw.on(row.bg, "ONCLICK", function(_, _, cy)
      if row.item ~= nil and list.shows(row, cy) then
        deps.set(view.key, "icon", row.item.sprite)
      end
    end)
  end

  local function fillRow(row, item)
    local chosen = item.sprite == shownIcon()
    draw.icon(row.icon, item.sprite)
    set(row.name, "content", util.cut(item.name, NAME_W // NAME_CHAR_W))
    set(row.kind, "content", item.kind)
    set(row.bg, "rgb", chosen and COLOURS.accent or COLOURS.rowAlt)
    for _, label in ipairs({ row.name, row.kind }) do
      set(label, "rgb", chosen and COLOURS.accentText or COLOURS.text)
      set(label, "isShadowed", not chosen)
    end
  end

  local function build()
    layer = draw.new(ui.Layer, parent)
    draw.pos(layer, x, y)
    draw.size(layer, iconeditor.W, iconeditor.H)
    draw.hitArea(rect(layer, COLOURS.accent, 0, 0, iconeditor.W, iconeditor.H))
    rect(layer, COLOURS.popup, 1, 1, iconeditor.W - 2, iconeditor.H - 2)
    local title = text(layer, FONTS.body, ui.AlignMode.TOPLEFT, PAD, 12, iconeditor.W - 80, 20)
    set(title, "content", "Icon for " .. view.name)
    controls.closeButton(layer, iconeditor.W - controls.CLOSE_SIZE - 10, 9, p.close)

    previews = { preview(PAD, TOP, LARGE), preview(PAD + LARGE + 12, TOP, math.min(view.size, LARGE)) }
    local note = text(
      layer,
      FONTS.small,
      ui.AlignMode.TOPLEFT,
      PAD + LARGE + 12,
      TOP + math.min(view.size, LARGE - 18) + 4,
      LEFT_W - LARGE - 12,
      14
    )
    set(note, "content", "On the bar")
    for i, def in ipairs(STEPPERS) do
      local rowY = TOP + LARGE + 10 + (i - 1) * ROW_STEP
      local label = text(layer, FONTS.body, ui.AlignMode.TOPLEFT, PAD, rowY + 5, LEFT_W - controls.STEPPER_W, 20)
      set(label, "content", def.label)
      local left = PAD + LEFT_W - controls.STEPPER_W
      steppers[i] = controls.stepper(layer, left, rowY, def.limits.min, def.limits.max, def.limits.step, function(n)
        deps.set(view.key, def.field, n)
      end)
    end

    local field = controls.inputField(layer, LIST_X, TOP, LIST_W, FIELD_H, 30, true)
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
    list = rowlist.create(layer, LIST_X, listY, LIST_W, ROWS * ICON_ROW, ICON_ROW, COLOURS.popup, buildRow, fillRow)
    none = text(layer, FONTS.body, ui.AlignMode.CENTRE, LIST_X, listY, LIST_W, 60)
    reset = controls.button(
      layer,
      "Use its own icon",
      LIST_X,
      iconeditor.H - BUTTON_H - 8,
      150,
      BUTTON_H,
      "dark",
      function()
        deps.reset(view.key)
      end
    )
    list.bar.grip(layer, list.barX, list.barY)
  end

  local function drop()
    if layer ~= nil then
      list.bar.destroy()
      draw.destroy(layer)
      layer = nil
    end
  end

  function p.open(newView)
    p.close()
    view = newView
    query = ""
    build()
    fill()
    p.redraw()
  end

  function p.close()
    if layer ~= nil then
      drop()
      deps.closed()
    end
  end

  -- Frees the popup, as the options window is destroyed.
  p.destroy = drop

  function p.isOpen()
    return layer ~= nil
  end

  function p.shows(key)
    return layer ~= nil and view.key == key
  end

  function p.redraw()
    if layer == nil then
      return
    end
    local icon, art = shownIcon()
    for _, tile in ipairs(previews) do
      set(tile.sprite, "hidden", icon == nil)
      if icon ~= nil then
        draw.icon(tile.sprite, icon)
      end
      zoomicon.place(tile.sprite, tile.side, art)
    end
    for i, def in ipairs(STEPPERS) do
      steppers[i].show(art and art[def.field] or def.field == "zoom" and 100 or 0)
    end
    reset.group.set("hidden", art == nil or art.icon == nil and not tileicon.clips(art))
    list.refill()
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

return iconeditor
