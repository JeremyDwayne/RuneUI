-- The global cooldown's clock wipe over a cooldown icon, drawn as the game's action bars draw theirs. The client moves
-- it once started, so it takes no writes while it runs.
local draw = require("src/draw")

local swipe = {}

-- The wipe's opacity, which keeps the icon under it readable.
local ALPHA = 0.375

-- Builds the wipe on parent, hidden. The caller places and sizes it.
function swipe.create(parent)
  local c = draw.styled(draw.new(ui.RadialProgressOverlay, parent), "RADIAL_SQUARE")
  draw.set(c, "alpha", ALPHA)
  draw.set(c, "hidden", true)
  return c
end

-- REVERSE empties the wipe, and the flip turns its edge clockwise.
local function start(c, elapsed, length, still)
  local flags = ui.RadialProgressOverlayFlag
  local clockwise = flags.REVERSE + flags.FLIP_HORIZONTAL
  c:Start(0, length, still and clockwise or clockwise + flags.AUTOMATIC)
  c.curValue = elapsed
end

-- Shows c with elapsed of its length seconds gone, emptying to the end of them, or held there when still.
function swipe.run(c, elapsed, length, still)
  draw.set(c, "hidden", false)
  pcall(start, c, elapsed, length, still)
end

return swipe
