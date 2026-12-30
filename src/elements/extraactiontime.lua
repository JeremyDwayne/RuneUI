-- The seconds left on the cooldown of the game's extra action button, a number over the button's picture.
local draw = require("src/ui/draw")
local hudparts = require("src/elements/hudparts")

local extraactiontime = {}

-- How far past the picture's sides a number in its middle can reach, how far in from them one beside a side starts, and
-- the width one of three digits takes.
local REACH, PAD, WIDTH = 20, 2, 60

-- The number on root, in root's units: { layer, setLook(look), place(x, y, w, h), show(seconds) }. place takes the box
-- of the picture, and show the whole seconds to draw, or nil to hide it. Clicks go through it to the button.
function extraactiontime.create(root)
  local layer = draw.span(root)
  local label = draw.edgedText(layer, draw.FONTS.seconds, ui.AlignMode.CENTRE, 0, 0, 0, 0)
  draw.set(layer, "hidden", true)
  local text, spot = nil, nil
  local left, top, width, height = 0, 0, 0, 0
  local time = { layer = layer }

  function time.place(x, y, w, h)
    left, top, width, height = x, y, w, h
    hudparts.placeLabel(label, text.setting, spot, x - REACH, y, w + 2 * REACH, h)
  end

  -- Takes a src/settings/style look. The number is outlined whatever its edge, to read over any picture.
  function time.setLook(look)
    text = hudparts.resolve(look.labels.extraAction, look, "seconds")
    spot = { w = WIDTH, h = text.points + 3, padX = REACH + PAD, padY = 0 }
    hudparts.styleFont(label, text.font, look, false, text.rgb, true)
    time.place(left, top, width, height)
  end

  function time.show(seconds)
    if seconds ~= nil then
      draw.set(label, "content", tostring(seconds))
    end
    draw.set(layer, "hidden", seconds == nil)
  end

  time.setLook(hudparts.DEFAULT_LOOK)
  return time
end

return extraactiontime
