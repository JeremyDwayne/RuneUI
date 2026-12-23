-- What the ammo icon and the ammo text share as src/elements/view elements: when they show, the room they keep while
-- they do not, a redraw for a new look, and their stacks as a row of blocks. src/elements/ammoicon and
-- src/elements/ammotext paint them.
local draw = require("src/ui/draw")
local hudparts = require("src/elements/hudparts")

local ammoelement = {}

-- A block's height, and its width in a row as wide as its stacks.
local BLOCKS_H = 6
ammoelement.BLOCKS_H = BLOCKS_H
ammoelement.BLOCK_W = 9

-- The element on layer. update(model, settings, shows, colours) draws model, an ammo.model or nil, by settings, a
-- src/settings/savedammo display's, while shows, its show rule, passes, and colours, src/settings/savedgroups'
-- tileColours or nil for the defaults. Off, it takes no room and edit mode passes it by; with nothing to show it hides
-- in its place. paint(model, settings, look, colours) draws it and returns its w and h and how far a border reaches out
-- of those, nil for none, and room(settings, w, h) gives the size to keep while it hides, from its last one.
function ammoelement.create(layer, paint, room)
  local bounds, origin = { x = 0, y = 0, w = 0, h = 0 }, { x = 0, y = 0 }
  local element = { layer = layer, bounds = bounds, origin = origin, inUse = false }
  local look = hudparts.DEFAULT_LOOK
  -- The model shown, nil while hidden, the settings and colours last given, and how far a border reached out.
  local model, settings, colours, reach = nil, nil, nil, 0
  draw.set(layer, "hidden", true)

  -- A text's place is the point its align setting names on its top edge, so that side stays still as it grows.
  local function resize(w, h, out)
    local x = settings.align == "right" and w or settings.align == "centre" and w // 2 or 0
    reach = out or reach
    draw.size(layer, w + 2 * reach, h + 2 * reach)
    local moved = hudparts.setBounds(element, -x, 0, w, h)
    return hudparts.setOrigin(element, x + reach, reach) or moved
  end

  function element.update(newModel, newSettings, shows, newColours)
    settings, colours = newSettings, newColours
    model = settings.on and shows and newModel or nil
    element.inUse = settings.on
    draw.set(layer, "hidden", model == nil)
    if model ~= nil then
      return resize(paint(model, settings, look, colours))
    end
    if not settings.on then
      return resize(0, 0)
    end
    return resize(room(settings, bounds.w, bounds.h))
  end

  function element.setLook(newLook)
    look = newLook
    return model ~= nil and resize(paint(model, settings, look, colours))
  end

  return element
end

-- A row of blocks on layer. Returns show(model, x, y, w, look), which draws model's stacks across w pixels in its
-- bar's colour, or hides the row for no model. It paints again only for another count, width or colour.
function ammoelement.blocks(layer)
  local canvas = draw.new(ui.Canvas, layer)
  local painted = {}
  return function(model, x, y, w, look)
    draw.set(canvas, "hidden", model == nil)
    if model == nil then
      return
    end
    draw.pos(canvas, x, y)
    draw.size(canvas, w, BLOCKS_H)
    local rgb = look.bars[model.bar].rgb
    if painted.count == model.count and painted.max == model.max and painted.w == w and painted.rgb == rgb then
      return
    end
    painted.count, painted.max, painted.w, painted.rgb = model.count, model.max, w, rgb
    canvas:Clear()
    for i, span in ipairs(hudparts.blockSpans(model.max, w)) do
      local inner = i <= model.count and rgb or draw.COLOURS.emptyBlock
      canvas:AddRectangle(span.x, 0, span.w, BLOCKS_H, draw.opaque(draw.COLOURS.border))
      canvas:AddRectangle(span.x + 1, 1, span.w - 2, BLOCKS_H - 2, draw.rgba(inner))
    end
  end
end

return ammoelement
