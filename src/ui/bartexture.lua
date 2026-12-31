-- A picture of the game's over the filled part of a bar, in the bar's own hue. It is painted once, for the whole
-- bar, on a canvas. The layer that holds it is as wide as the fill and clips the rest, so a new fill only resizes that.
local draw = require("src/ui/draw")
local paint = require("src/ui/paint")

local bartexture = {}

-- A texture on parent over what that holds so far, none until set. canvas is what draws it, for a fade.
function bartexture.create(parent)
  local clip = draw.new(ui.Layer, parent)
  local canvas = draw.new(ui.Canvas, clip)
  local over = { canvas = canvas }
  local art, x, y, h = nil, 0, 0, 0

  -- Takes newArt, a src/data/textures one or nil for none, at strength percent on a bar of rgb, width by height at
  -- newX, newY. The next fill shows it.
  function over.set(newArt, strength, rgb, newX, newY, width, height)
    art, x, y, h = newArt, newX, newY, height
    if art ~= nil and draw.stale(canvas, art, strength, rgb, width, height) then
      draw.size(canvas, width, height)
      paint.texture(canvas, width, height, art, rgb, strength)
    end
  end

  -- Shows it on the part of the bar filled units wide from left on.
  function over.fill(left, filled)
    local shown = art ~= nil and filled > 0
    draw.set(canvas, "hidden", not shown)
    if shown then
      local clipX, clipY, w, tall = draw.snap(clip, left, y, filled, h)
      draw.pos(clip, clipX, clipY)
      draw.size(clip, w, tall)
      draw.pos(canvas, x - clipX, 0)
    end
  end

  return over
end

return bartexture
