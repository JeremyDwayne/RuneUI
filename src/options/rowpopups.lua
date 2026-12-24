-- What opens from the rows of a src/ui/form: a popup with the rows behind a gear, and the colour popup, which a row of
-- the first can open too.
local colourpicker = require("src/options/colourpicker")
local draw = require("src/ui/draw")
local form = require("src/ui/form")
local grid = require("src/options/grid")
local panel = require("src/ui/panel")

local rowpopups = {}

-- The popups of a window w by h, on parent, which spans it. saved is src/settings/settings, and toggled runs as the
-- colour popup opens or closes. Returns the functions below.
function rowpopups.create(parent, w, h, saved, toggled)
  local popups = {}
  local function layerOver()
    local layer = draw.new(ui.Layer, parent)
    draw.size(layer, w, h)
    return layer
  end
  -- The form cell whose gear is open, and the box the popup opened from.
  local cell, anchor = nil, nil
  -- The src/ui/form in the popup of a gear, nil while closed.
  local gearForm = nil
  -- Whether the rows behind the gear changed in number or kind, so the popup is to be built again.
  local stale = false
  local gear = panel.create(layerOver(), function()
    gearForm.close()
    gearForm = nil
  end)
  local colour = colourpicker.create(layerOver(), w, h, saved, toggled)

  local function build()
    local list, rowW, pad = form.live(cell.row.gear()), grid.COLUMN_W, panel.PAD
    local layer, x, y = gear.open(cell.row.label, rowW + 2 * pad, form.height(list) + 2 * pad, anchor)
    gearForm = form.create(layer, pad, pad, rowW, list, popups.forFormAt(x, y))
    stale = false
  end

  -- What a src/ui/form is given whose parent's top left is at x, y on the window. gear opens what is behind a cell of
  -- the form under its row, whose box starts at cx, cy on the parent and is ch tall, with rows in line with the form's.
  -- colour opens a cell's colour beside its box, and shows says whether that is open.
  function popups.forFormAt(x, y)
    return {
      shows = colour.shows,
      colour = function(opened, cx, cy, cw, ch)
        colour.open(opened, { x = x + cx, y = y + cy, w = cw, h = ch })
      end,
      gear = function(opened, cx, cy, ch)
        cell, anchor = opened, { x = x + cx - panel.PAD, y = y + cy, h = ch }
        build()
      end,
    }
  end

  -- Shows the settings as they are now.
  function popups.redraw()
    colour.redraw()
    if gearForm ~= nil then
      local list = form.live(cell.row.gear())
      stale = not gearForm.fits(list)
      if not stale then
        gearForm.show(list)
      end
    end
  end

  -- Runs every frame while the window is open. The rows are built again here, as the control that was used, which goes
  -- with them, must first be done.
  function popups.follow()
    if stale and gearForm ~= nil then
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
