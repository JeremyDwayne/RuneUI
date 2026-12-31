-- One choice of several on a row of its own: a radio button, its name and a note on it, gold on the one picked.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local id = require("src/data/gameids")

local radiorow = {}

local W = draw.WINDOW
local FONT, LEFT = draw.FONTS.body, ui.AlignMode.TOPLEFT
-- The side of a radio button, where it and the name start, and the game's sprites for one that is on and one that is
-- off.
local DOT, DOT_X, NAME_X = 16, 13, 42
local ON, OFF = id.Sprite.RS3_BTN_RADIO_ON, id.Sprite.RS3_BTN_RADIO_OFF
radiorow.NAME_X = NAME_X

-- The choice called name on parent in box, { x, y, w, h }. onPick runs on a click anywhere on it. note, optional,
-- starts noteX from its left. Returns show(chosen).
function radiorow.create(parent, box, name, onPick, note, noteX)
  local x, y, w, h = box.x, box.y, box.w, box.h
  local edge = draw.rect(parent, W.line, x, y, w, h)
  local face = draw.inside(parent, W.row, x, y, w, h)
  local dot = draw.new(ui.Sprite, parent)
  draw.pos(dot, x + DOT_X, y + (h - DOT) // 2)
  draw.size(dot, DOT, DOT)
  draw.set(draw.windowText(parent, FONT, LEFT, x + NAME_X, y, w - NAME_X, h), "content", name)
  if note ~= nil then
    local text = draw.windowText(parent, FONT, LEFT, x + noteX, y, w - noteX - 6, h)
    draw.set(text, "content", note)
    draw.set(text, "rgb", W.mutedText)
  end
  draw.on(draw.hitArea(edge), "ONCLICK", onPick)
  return function(chosen)
    controls.paintChosen(edge, face, chosen, W.row, W.line)
    draw.set(dot, "sprite", chosen and ON or OFF)
  end
end

return radiorow
