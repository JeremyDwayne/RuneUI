-- The preview of the Damage meter page: the meter with a fight on it, as tall as the strip has room for.
local draw = require("src/ui/draw")
local fights = require("src/track/fights")
local id = require("src/data/gameids")
local previewstage = require("src/options/previewstage")

local meterpreview = {}

-- The abilities there is room for.
local ROWS = 1
local TICKS, DAMAGE = 268, 1104000
local FIGHT = {
  name = "Rasial",
  active = true,
  ticks = TICKS,
  damage = DAMAGE,
  dps = fights.dps(DAMAGE, TICKS),
  dpm = fights.dpm(DAMAGE, TICKS),
  abilities = {
    {
      key = "sample",
      name = "Finger of Death",
      icon = id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_FINGER_OF_DEATH,
      casts = 24,
      first = 1,
    },
  },
}

function meterpreview.create(layer, stage)
  local ctx = stage.ctx
  local meter = ctx.view.meter(layer)
  -- Over the meter, whose own grip and scrolling are for the HUD.
  local cover = draw.hitArea(draw.rect(layer, draw.WINDOW.panel, 0, 0, stage.w, stage.h))
  draw.set(cover, "alpha", 0)
  return {
    show = function()
      local appearance = ctx.saved.appearance()
      meter.setLook(ctx.hudLook())
      meter.fit(ctx.fitOf("meter"))
      meter.update(setmetatable({ meter = true, meterRows = ROWS }, { __index = appearance }), FIGHT, true)
      previewstage.borders({ meter }, { "meter" }, ctx.saved)
      previewstage.line({ meter }, stage, 0, true)
    end,
    close = meter.destroy,
  }
end

return meterpreview
