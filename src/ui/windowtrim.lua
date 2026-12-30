-- The colour RuneUI lays over the frame of a game window. The game draws each edge of a frame 4 pixels wide: a dark
-- line, a light one, a middle one and a dark one. RuneUI's lines go over the light and the middle one, so the edge
-- keeps its shape, a wash goes over the background, and a bar under the tab that shows. All but the bar are built on
-- the frame's own components, so the game draws them under what the window holds and hides them with the frame.
-- src/game/windowskin places and colours them.
local colour = require("src/lib/colour")
local draw = require("src/ui/draw")
local interfaces = require("src/game/interfaces")
local style = require("src/settings/style")

local windowtrim = {}

local LINES = style.WINDOW_LINES
-- What the two sides of a tab take of its width, which the bar under it leaves free.
windowtrim.TAB_SIDES = 4

-- Adds a filled rectangle on parent to shapes, in share of their colour. Returns it. Every line is one of these.
local function add(shapes, parent, share)
  local c = draw.new(ui.Rectangle, parent)
  draw.set(c, "fill", true)
  shapes[#shapes + 1] = { c = c, share = share }
  return c
end

-- Bars down both sides of parent for l, one of LINES, from top, short pixels less than parent's height.
local function sides(shapes, parent, l, top, short)
  local left = add(shapes, parent, l.share)
  left:SetPos(l.at, top)
  left:SetSize(1, -short, 0, 1)
  local right = add(shapes, parent, l.share)
  right:SetPos(-l.at, top, 1, 0, 1, 0)
  right:SetSize(1, -short, 0, 1)
end

-- A bar across parent for l, one of LINES, on the edge that starts at y.
local function across(shapes, parent, l, y)
  local bar = add(shapes, parent, l.share)
  bar:SetPos(l.at, y + l.at)
  bar:SetSize(-2 * l.at, 1, 1, 0)
end

-- Lines round parent, a frame's border, and across it under its title bar at line, which is 0 without one.
function windowtrim.border(parent, line)
  local shapes = {}
  for _, l in ipairs(LINES) do
    sides(shapes, parent, l, l.at, 2 * l.at)
    across(shapes, parent, l, 0)
    if line > 0 then
      across(shapes, parent, l, line)
    end
    local bottom = add(shapes, parent, l.share)
    bottom:SetPos(l.at, -l.at, 0, 1, 0, 1)
    bottom:SetSize(-2 * l.at, 1, 1, 0)
  end
  return shapes
end

-- Lines down both sides of parent, a frame's tab strip, and across it at line.
function windowtrim.tabs(parent, line)
  local shapes = {}
  for _, l in ipairs(LINES) do
    sides(shapes, parent, l, 0, 0)
    across(shapes, parent, l, line)
  end
  return shapes
end

-- A bar on parent, a window, along the bottom of tab, the background of its tab that shows as { x, y, width, height }.
-- That covers the line across the strip with its last 4 pixels, between its own sides. The game draws what is added to
-- a window over all of it.
function windowtrim.tab(parent, tab)
  local shapes = {}
  local bar = add(shapes, parent, 1)
  bar:SetPos(tab.x + windowtrim.TAB_SIDES // 2, tab.y + tab.height - 3)
  bar:SetSize(tab.width - windowtrim.TAB_SIDES, 2)
  return shapes
end

-- A wash over parent, a frame's background, laid out as layout, an interfaces.layoutOf, or over all of it when nil.
function windowtrim.background(parent, layout)
  local shapes = {}
  local wash = add(shapes, parent, 1)
  if layout ~= nil then
    interfaces.setLayout(wash, layout)
  else
    wash:SetSize(0, 0, 1, 1)
  end
  return shapes
end

-- Draws shapes in rgb, a src/lib/colour, at alpha, writing only what changed. Any the game has destroyed refuses the
-- write.
function windowtrim.paint(shapes, rgb, alpha)
  if rgb ~= shapes.rgb then
    shapes.rgb = rgb
    for _, shape in ipairs(shapes) do
      interfaces.write(shape.c, "rgb", colour.mix(0x000000, rgb, shape.share))
    end
  end
  local shown = alpha * (colour.opacity(rgb) / 100)
  if shown ~= shapes.shown then
    shapes.shown = shown
    for _, shape in ipairs(shapes) do
      interfaces.write(shape.c, "alpha", shown)
    end
  end
end

-- Destroys shapes, but for any the game has destroyed, which refuse it.
function windowtrim.drop(shapes)
  for _, shape in ipairs(shapes) do
    pcall(draw.drop, shape.c)
  end
end

return windowtrim
