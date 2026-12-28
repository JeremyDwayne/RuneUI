-- What every resource bar has round what it draws: a layer it hides and shows, the room it keeps while hidden, its
-- look and its width, which src/elements/barfit may set in place of its look's.
local bardefs = require("src/settings/bardefs")
local draw = require("src/ui/draw")
local hudparts = require("src/elements/hudparts")

local barshell = {}

-- The src/settings/bardefs bar called name on layer, hidden, in the default look. restyle(own, look, w, margin) runs
-- for each new look or width, own being the bar's part of the look and margin how far into the layer the bar sits, a
-- hudparts.margin, and returns inset, how much further down it sits, or nil for 0. reveal(blank) shows the bar, its
-- layer still hidden with blank as it has nothing to draw, conceal(keeps) hides it, keeping its room when keeps is
-- true, and fit(width) sets its width. These and setLook(look) return whether the bounds or origin changed, or for a
-- look that sizes it another way, so the caller places the HUD again, which fits it.
function barshell.create(layer, name, restyle)
  local def = bardefs.BY_NAME[name]
  local bar = { layer = layer, bounds = { x = 0, y = 0, w = 0, h = 0 }, hidden = true, inset = 0 }
  bar.origin = { x = 0, y = 0 }
  local look, width = hudparts.DEFAULT_LOOK, nil
  -- A stack bar that waits for an item or starts off begins with no room.
  local room = def.kind ~= "stacks" or def.absent == nil and not def.off
  draw.set(layer, "hidden", true)

  -- With no room it is a point in its middle, so what hangs from it moves up and not sideways.
  local function resize()
    local w = bar.width()
    if bar.hidden and not room then
      return hudparts.setBounds(bar, w // 2, bar.inset, 0, 0)
    end
    return hudparts.setBounds(bar, 0, bar.inset, w, look.bars[name].height)
  end

  local function redraw()
    local own = look.bars[name]
    local margin = hudparts.margin(layer, own.labels or {})
    bar.inset = restyle(own, look, bar.width(), margin) or 0
    local moved = hudparts.setOrigin(bar, margin, margin)
    return resize() or moved
  end

  function bar.width()
    return width or look.bars[name].width
  end

  function bar.look()
    return look
  end

  function bar.setLook(new)
    if new == look then
      return false
    end
    local old, own = look.bars[name], new.bars[name]
    look = new
    return redraw() or old.width ~= own.width or old.match ~= own.match
  end

  function bar.fit(to)
    if to == bar.width() then
      return false
    end
    width = to
    return redraw()
  end

  function bar.reveal(blank)
    bar.hidden = false
    draw.set(layer, "hidden", blank == true)
    return resize()
  end

  function bar.conceal(keeps)
    bar.hidden, room = true, keeps
    draw.set(layer, "hidden", true)
    return resize()
  end

  redraw()
  return bar
end

return barshell
