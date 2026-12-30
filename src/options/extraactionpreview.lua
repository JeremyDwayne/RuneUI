-- The preview of the Extra action button tab: the picture of one such button, the Gate of Elidinis's, with the seconds
-- left over it as in a fight.
local draw = require("src/ui/draw")
local extraactiontime = require("src/elements/extraactiontime")
local id = require("src/data/gameids")

local extraactionpreview = {}

-- The size the game draws the picture at, and the seconds shown.
local SIZE, SECONDS = 38, 24

function extraactionpreview.create(layer, stage)
  local x, y = (stage.w - SIZE) // 2, (stage.h - SIZE) // 2
  local picture = draw.new(ui.Sprite, layer)
  draw.set(picture, "sprite", id.Sprite.EXTRA_ACTION_BUTTON_ELIDINIS)
  draw.pos(picture, x, y)
  draw.size(picture, SIZE, SIZE)
  local time = extraactiontime.create(layer)
  time.place(x, y, SIZE, SIZE)
  time.show(SECONDS)
  return {
    show = function()
      time.setLook(stage.ctx.hudLook())
    end,
  }
end

return extraactionpreview
