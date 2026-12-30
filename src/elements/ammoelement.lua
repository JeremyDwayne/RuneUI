-- What the ammo icon and the ammo text share as src/elements/view elements: when they show, the room they keep while
-- they do not, a redraw for a new look, and their stacks as a row of blocks. src/elements/ammoicon and
-- src/elements/ammotext paint them.
local draw = require("src/ui/draw")
local hudparts = require("src/elements/hudparts")
local paint = require("src/ui/paint")

local ammoelement = {}

-- A block's height, and its width in a row as wide as its stacks.
local BLOCKS_H = 6
ammoelement.BLOCKS_H = BLOCKS_H
ammoelement.BLOCK_W = 9

-- The element on layer. update(model, settings, on, shows) draws model, an ammo.model or nil, by settings, a
-- src/settings/savedammo display's, while it is on and shows, its show rule passing. Off, it takes no room and edit
-- mode passes it by; with nothing to show it hides in its place. show(model, settings, look) draws it and returns its
-- w and h and how far a border reaches out of those, nil for none, and room(settings, w, h) gives the size to keep
-- while it hides, from its last one.
function ammoelement.create(layer, show, room)
  local bounds, origin = { x = 0, y = 0, w = 0, h = 0 }, { x = 0, y = 0 }
  local element = { layer = layer, bounds = bounds, origin = origin, inUse = false }
  local look = hudparts.DEFAULT_LOOK
  -- The model shown, nil while hidden, the settings last given, and how far a border reached out.
  local model, settings, reach = nil, nil, 0
  draw.set(layer, "hidden", true)

  -- A text's place is the point its align setting names on its top edge, so that side stays still as it grows.
  local function resize(w, h, out)
    local x = settings.align == "right" and w or settings.align == "centre" and w // 2 or 0
    reach = out or reach
    draw.size(layer, w + 2 * reach, h + 2 * reach)
    local moved = hudparts.setBounds(element, -x, 0, w, h)
    return hudparts.setOrigin(element, x + reach, reach) or moved
  end

  -- Draws by what the last update gave, nothing before it. Returns whether the bounds or origin changed.
  function element.redraw()
    if model ~= nil then
      return resize(show(model, settings, look))
    elseif settings == nil then
      return false
    elseif not element.inUse then
      return resize(0, 0)
    end
    return resize(room(settings, bounds.w, bounds.h))
  end

  function element.update(newModel, newSettings, on, shows)
    settings = newSettings
    model = on and shows and newModel or nil
    element.inUse = on
    draw.set(layer, "hidden", model == nil)
    return element.redraw()
  end

  function element.setLook(newLook)
    look = newLook
    return model ~= nil and element.redraw()
  end

  return element
end

-- A row of blocks on layer. Returns show(model, x, y, w, look), which draws model's stacks across w pixels in its
-- bar's colour, or hides the row for no model. It paints again only for another count, width or colour.
function ammoelement.blocks(layer)
  local canvas = draw.new(ui.Canvas, layer)
  return function(model, x, y, w, look)
    draw.set(canvas, "hidden", model == nil)
    if model == nil then
      return
    end
    draw.pos(canvas, x, y)
    draw.size(canvas, w, BLOCKS_H)
    local rgb = look.bars[model.bar].rgb
    if not draw.stale(canvas, model.count, model.max, w, rgb) then
      return
    end
    canvas:Clear()
    for i, span in ipairs(hudparts.blockSpans(canvas, model.max, w)) do
      local inner = i <= model.count and rgb or draw.COLOURS.emptyBlock
      paint.box(canvas, span.x, 0, span.w, BLOCKS_H, draw.opaque(draw.COLOURS.border), draw.rgba(inner))
    end
  end
end

return ammoelement
