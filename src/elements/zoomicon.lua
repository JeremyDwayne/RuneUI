-- An icon at the zoom and nudge of a src/settings/tileicon record, cut off at its tile's edges by a layer of its own.
local draw = require("src/ui/draw")
local tileicon = require("src/settings/tileicon")

local zoomicon = {}

-- Builds the layer and the ui.Sprite in it on parent, and returns both. The caller places and sizes the layer.
function zoomicon.create(parent)
  local clip = draw.new(ui.Layer, parent)
  return clip, draw.new(ui.Sprite, clip)
end

-- Places sprite as art says, or whole for nil, in its layer, side pixels square.
function zoomicon.place(sprite, side, art)
  local x, y, size = tileicon.box(side, art)
  draw.pos(sprite, x, y)
  draw.size(sprite, size, size)
end

return zoomicon
