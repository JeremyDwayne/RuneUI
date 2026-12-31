-- The preview of the Extra action button tab: the picture of one such button, the Gate of Elidinis's, with the seconds
-- left as in a fight.
local draw = require("src/ui/draw")
local extraactiontime = require("src/elements/extraactiontime")
local id = require("src/data/gameids")
local labels = require("src/settings/labels")

local extraactionpreview = {}

-- The size the game draws the picture at, and the seconds shown.
local SIZE, SECONDS = 38, 24

function extraactionpreview.create(layer, stage)
  local picture = draw.new(ui.Sprite, layer)
  draw.set(picture, "sprite", id.Sprite.EXTRA_ACTION_BUTTON_ELIDINIS)
  local time = extraactiontime.create(layer)
  time.show(SECONDS)
  return {
    show = function()
      local look = stage.ctx.hudLook()
      local setting = look.labels.extraAction
      local text = { setting = setting, points = labels.points(setting, look, "seconds") }
      local size, above, below = labels.strip({ text }, SIZE, stage.h)
      local x, y = (stage.w - size) // 2, above + (stage.h - above - below - size) // 2
      draw.pos(picture, x, y)
      draw.size(picture, size, size)
      time.place(x, y, size, size)
      time.setLook(look)
    end,
  }
end

return extraactionpreview
