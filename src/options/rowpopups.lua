-- What opens from the rows of a src/ui/form: a popup with the rows behind a gear, and the colour popup, which a row of
-- the first can open too.
local colourpicker = require("src/options/colourpicker")
local draw = require("src/ui/draw")
local form = require("src/ui/form")
local panel = require("src/ui/panel")

local rowpopups = {}

local GEAR_W, ROW_H = 290, 32

-- The popups of a window w by h, on parent, which spans it. saved is src/settings/settings, and closed runs as the
-- colour popup closes. Returns the functions below.
function rowpopups.create(parent, w, h, saved, closed)
  local popups = {}
  local function layerOver()
    local layer = draw.new(ui.Layer, parent)
    draw.size(layer, w, h)
    return layer
  end
  -- The form cell whose gear is open, the box it opened from, and the form in the popup.
  local cell, at, rows = nil, nil, nil
  -- Whether the rows behind the gear changed in number or kind, so the popup is to be built again.
  local stale = false
  local gear = panel.create(layerOver(), function()
    rows.close()
    rows = nil
  end)
  local colour = colourpicker.create(layerOver(), w, h, saved, closed)

  local function build()
    local list = form.live(cell.row.gear())
    local layer, x, y = gear.open(cell.row.label, GEAR_W, form.height(list, ROW_H) + 1, at)
    rows = form.create(layer, 1, 0, GEAR_W - 2, ROW_H, list, popups.at(x, y))
    stale = false
  end

  -- What a src/ui/form is given whose parent's top left is at x, y on the window. gear and colour open what is behind
  -- a cell of the form from a box { x, y, w, h } on its parent, and shows says whether a cell's colour is open.
  function popups.at(x, y)
    return {
      shows = colour.shows,
      colour = function(opened, cx, cy, cw, ch)
        colour.open(opened, { x = x + cx, y = y + cy, w = cw, h = ch })
      end,
      gear = function(opened, cx, cy, cw, ch)
        cell, at = opened, { x = x + cx + cw - GEAR_W, y = y + cy, h = ch }
        build()
      end,
    }
  end

  function popups.isOpen()
    return gear.isOpen() or colour.isOpen()
  end

  -- Shows the settings as they are now.
  function popups.redraw()
    colour.redraw()
    if rows ~= nil then
      local list = form.live(cell.row.gear())
      stale = not rows.fits(list)
      if not stale then
        rows.show(list)
      end
    end
  end

  -- Runs every frame while the window is open. The rows are built again here, as the control that was used, which goes
  -- with them, must first be done.
  function popups.follow()
    if stale and rows ~= nil then
      build()
    end
    colour.follow()
  end

  -- Puts back a colour being dragged.
  popups.cancel = colour.cancel

  -- Closes the one on top. Returns whether one was open.
  function popups.closeTop()
    local open = colour.isOpen() and colour or gear.isOpen() and gear
    if open then
      open.close()
    end
    return open ~= false
  end

  function popups.close()
    colour.close()
    gear.close()
  end

  return popups
end

return rowpopups
