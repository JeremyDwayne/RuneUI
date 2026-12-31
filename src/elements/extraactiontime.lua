-- The seconds left on the game's extra action button, a number on the button's picture or beside it: those of its
-- cooldown, or, with a border round the picture and in the colour of running buffs, those of the buff that using it
-- gave.
local draw = require("src/ui/draw")
local highlight = require("src/elements/highlight")
local hudparts = require("src/elements/hudparts")
local labels = require("src/settings/labels")
local style = require("src/settings/style")

local extraactiontime = {}

-- How far past the picture's sides a number in its middle can reach, how far in from them one beside a side starts, and
-- the width one of three digits takes.
local REACH, PAD, WIDTH = 20, 2, 60

-- The number on root, in root's units: { layer, setLook(look), place(x, y, w, h), show(seconds, isBuff) }. place takes
-- the box of the picture, and show the whole seconds to draw, or nil to hide it, and whether they are a buff's. Clicks
-- go through it to the button.
function extraactiontime.create(root)
  local layer = draw.span(root)
  -- What src/elements/highlight draws the border on, behind the number.
  local picture = { layer = layer, all = {}, left = 0, top = 0, side = 0 }
  highlight.canvas(picture, "border")
  local label = draw.edgedText(layer, draw.FONTS.seconds, ui.AlignMode.CENTRE, 0, 0, 0, 0)
  draw.set(layer, "hidden", true)
  local text, spot, rgb, run = nil, nil, nil, nil
  local left, top, width, height = 0, 0, 0, 0
  local buffed = false
  local time = { layer = layer }

  function time.place(x, y, w, h)
    left, top, width, height = x, y, w, h
    if text.outside then
      local column
      x, y, w, h, column = labels.outside(text.setting, spot.h, x, y, w, h)
      draw.pos(label, x, y)
      draw.size(label, w, h)
      draw.align(label, draw.COLUMNS[column])
    else
      hudparts.placeLabel(label, text.setting, spot, x - REACH, y, w + 2 * REACH, h)
    end
    picture.left, picture.top, picture.side = left, top, math.min(width, height)
  end

  local function mark()
    draw.set(label, "rgb", buffed and run.rgb or rgb)
    highlight.show(picture, "border", run.rgb, buffed and (run.border == "light" and "solid" or run.border) or "none")
  end

  -- Takes a src/settings/style look. The number is as large as its setting says in any font, and outlined whatever the
  -- look's edge, to read over any picture.
  function time.setLook(look)
    local setting = look.labels.extraAction
    local family = style.familyFor(look.family, labels.points(setting, look, "seconds"))
    text = hudparts.resolve(setting, look, "seconds", family)
    spot = { w = WIDTH, h = text.points + 3, padX = REACH + PAD, padY = 0 }
    rgb, run = text.rgb or look.text, look.highlights.run
    hudparts.styleFont(label, text.font, look, false, rgb, true)
    time.place(left, top, width, height)
    mark()
  end

  function time.show(seconds, isBuff)
    if seconds ~= nil then
      buffed = isBuff == true
      mark()
      draw.set(label, "content", tostring(seconds))
    end
    draw.set(layer, "hidden", seconds == nil)
  end

  time.setLook(hudparts.DEFAULT_LOOK)
  return time
end

return extraactiontime
