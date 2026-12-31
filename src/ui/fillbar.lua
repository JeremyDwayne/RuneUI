-- The part of a bar that fills: lifepoints, prayer, adrenaline, a cast or a stack bar.
local bartexture = require("src/ui/bartexture")
local colour = require("src/lib/colour")
local draw = require("src/ui/draw")
local paint = require("src/ui/paint")

local fillbar = {}

-- Seconds one takes to ease to a new fill, under the 0.6 s between server ticks so each ends before the next.
fillbar.EASE = 0.4
-- How far a gradient's ends go toward white and toward black.
local LIGHTEN, DARKEN = 0.15, 0.35

-- A fill in rgb over a track in trackRgb, width by height at x, y on parent, flat until setShading gives it a gradient
-- of src/settings/style SHADINGS, and with no texture over that until setTexture. Returns the functions below, with
-- parts, its components, for a fade.
--
-- The gradient is drawn once per shading on a canvas, and a cover in the track's colour hides the empty part, so a new
-- fill moves one component. A see-through track covers nothing, so there the gradient is drawn again for each new fill,
-- no further than that.
function fillbar.create(parent, rgb, trackRgb, x, y, width, height)
  x, y, width, height = draw.snap(parent, x, y, width, height)
  local solid = draw.rect(parent, rgb, x, y, width, height)
  local canvas = draw.new(ui.Canvas, parent)
  draw.pos(canvas, x, y)
  draw.size(canvas, width, height)
  local cover = draw.rect(parent, trackRgb, x, y, width, height)
  local over = bartexture.create(parent)
  local shading = "flat"
  -- The src/data/textures one over the fill, nil for none, and its strength in percent.
  local texture, strength = nil, nil
  -- Whether the fill starts at the right end, so the bar empties from the left.
  local reversed = false
  -- The fill drawn, the one it eases from and to, and the seconds left until it gets there.
  local fill = nil
  local from, goal = nil, nil
  local left = 0
  -- The width the gradient is drawn to, nil until it is and once it needs another.
  local painted = nil

  -- Draws the gradient w wide for the shading and colour, unless it is.
  local function paintTo(w)
    if w == painted then
      return
    end
    painted = w
    canvas:Clear()
    if w <= 0 then
      return
    end
    local light, dark = colour.mix(rgb, 0xffffff, LIGHTEN), colour.mix(rgb, 0x000000, DARKEN)
    if shading == "vertical" then
      paint.down(canvas, 0, 0, w, height, draw.rgba(light), draw.rgba(dark))
    else
      local start, stop = draw.rgba(dark), draw.rgba(colour.mix(dark, light, w / width))
      paint.across(canvas, 0, 0, w, height, reversed and stop or start, reversed and start or stop)
    end
  end

  local function redraw()
    local gradient = shading ~= "flat"
    local covers = colour.opacity(trackRgb) == 100
    local filled = fill and (fill >= 1 and width or draw.trim(parent, width * fill))
    draw.set(solid, "hidden", gradient or fill == nil)
    draw.set(canvas, "hidden", not gradient or fill == nil)
    draw.set(cover, "hidden", not gradient or fill == nil or filled == width or not covers)
    over.set(texture, strength, rgb, x, y, width, height)
    if fill == nil then
      over.fill(x, 0)
      return
    end
    local fillX = reversed and x + width - filled or x
    if gradient then
      paintTo(covers and width or filled)
      draw.pos(canvas, covers and x or fillX, y)
      draw.pos(cover, reversed and x or x + filled, y)
      draw.width(cover, width - filled)
    else
      draw.pos(solid, fillX, y)
      draw.width(solid, filled)
    end
    over.fill(fillX, filled)
  end

  local bar = { parts = { solid, canvas, cover, over.canvas } }

  -- Shows a fill from 0 to 1, or hides the bar for nil.
  function bar.setFill(value)
    fill, goal, left = value, value, 0
    redraw()
  end

  -- Moves to a fill over EASE seconds, fast then slowing, or at once from or to nil.
  function bar.easeTo(value)
    if fill == nil or value == nil then
      bar.setFill(value)
    elseif value ~= goal then
      from, goal, left = fill, value, fillbar.EASE
    end
  end

  -- Moves easeTo on by seconds and returns the fill now drawn, or nil, doing nothing, while the bar is still.
  function bar.step(seconds)
    if left <= 0 then
      return nil
    end
    -- Under a millisecond is rounding left over from the steps.
    left = left - seconds > 0.001 and left - seconds or 0
    local rest = left / fillbar.EASE
    fill = goal + (from - goal) * rest * rest
    redraw()
    return fill
  end

  -- Shows the fill with its gradient drawn again.
  local function repaint()
    painted = nil
    redraw()
  end

  function bar.setShading(value)
    if value == shading then
      return
    end
    shading = value
    repaint()
  end

  -- Draws art, a src/data/textures one or nil for none, over the fill at percent.
  function bar.setTexture(art, percent)
    if art ~= texture or percent ~= strength then
      texture, strength = art, percent
      redraw()
    end
  end

  -- What a fill in value looks like on average with the texture over it.
  function bar.tone(value)
    return texture and colour.under(value, texture.rgb, strength) or value
  end

  -- Whether the fill starts at the right end, false until set.
  function bar.setReversed(value)
    if value ~= reversed then
      reversed = value
      repaint()
    end
  end

  function bar.setColour(value)
    if value == rgb then
      return
    end
    rgb = value
    draw.set(solid, "rgb", rgb)
    repaint()
  end

  -- Colours the empty part, where the track behind the bar shows it in the same colour.
  function bar.setTrack(value)
    trackRgb = value
    draw.set(cover, "rgb", value)
    redraw()
  end

  -- Moves and resizes the bar, repainting the gradient at a new size.
  function bar.setBox(newX, newY, w, h)
    newX, newY, w, h = draw.snap(parent, newX, newY, w, h)
    if newX == x and newY == y and w == width and h == height then
      return
    end
    local resized = w ~= width or h ~= height
    x = newX
    y = newY
    width = w
    height = h
    for _, part in ipairs({ solid, canvas, cover }) do
      draw.pos(part, x, y)
      draw.size(part, w, h)
    end
    if resized then
      repaint()
    else
      redraw()
    end
  end

  return bar
end

return fillbar
