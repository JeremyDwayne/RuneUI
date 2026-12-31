-- The preview of the Global settings page: an icon for each way one is lit over adrenaline, then the player's and the
-- target's frames, where there is room for them.
local ammo = require("src/track/ammo")
local frames = require("src/track/frames")
local framespreview = require("src/options/framespreview")
local id = require("src/data/gameids")
local previewstage = require("src/options/previewstage")
local samplefight = require("src/track/samplefight")
local savedcooldownbars = require("src/settings/savedcooldownbars")
local tooltip = require("src/ui/tooltip")

local globalpreview = {}

local GAP, SPREAD, SIZE = 6, 18, 36
-- An ability that is ready, one whose buff runs, one that is queued and that revolution presses, and one whose effect
-- runs out.
local TILES = {
  { name = "Living Death", icon = id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_LIVING_DEATH, keybind = "T" },
  {
    name = "Split Soul",
    icon = id.Sprite.SPELL_ICON_NECROMANCY_SPLIT_SOUL,
    buff = { text = "12", left = 12, full = 20, fill = 0.6 },
  },
  {
    name = "Touch of Death",
    icon = id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_DEATH_TOUCH,
    keybind = "Q",
    queued = true,
    revolution = 1,
  },
  {
    name = "Invoke Death",
    icon = id.Sprite.SPELL_ICON_NECROMANCY_INVOKE_DEATH,
    buff = { text = "4", left = 4, full = 60, fill = 0.07 },
    upkeep = "ending",
  },
}
for _, tile in ipairs(TILES) do
  tile.key, tile.initials, tile.ready, tile.passive = tile.name, tile.name:sub(1, 2), true, true
end

function globalpreview.create(layer, stage)
  local ctx = stage.ctx
  local icons, proc = ctx.view.cooldownBar(layer, tooltip.NONE), ctx.view.ammoIcon(layer)
  icons.configure(savedcooldownbars.bar({ size = SIZE, perRow = #TILES, readyBorder = true }))
  local bar = ctx.view.resourceBar(layer, "resource")
  local both, showBoth = framespreview.pair(layer, ctx.view)
  return {
    show = function()
      local look, settings = ctx.hudLook(), setmetatable({ size = SIZE }, { __index = ctx.saved.ammo().icon })
      icons.setLook(look)
      icons.update(TILES, 0, samplefight.GLOBAL)
      proc.setLook(look)
      proc.update(ammo.SAMPLE_EARNED, settings, true, true)
      local left = icons.bounds.w + GAP + SIZE
      bar.setLook(look)
      bar.fit(left)
      bar.show(frames.resources(samplefight.RESOURCES, ctx.saved.markers()).resource)
      showBoth(ctx)
      local tall = SIZE + GAP + bar.bounds.h
      local shown, wide = previewstage.fitting(both, stage.w - left - SPREAD, SPREAD), left
      for _, frame in ipairs(shown) do
        wide = wide + SPREAD + frame.bounds.w
      end
      local x, y = (stage.w - wide) // 2, (stage.h - tall) // 2
      previewstage.put(icons, x, y)
      previewstage.put(proc, x + left - SIZE, y)
      previewstage.put(bar, x, y + SIZE + GAP)
      x = x + left + SPREAD
      for _, frame in ipairs(shown) do
        previewstage.put(frame, x, (stage.h - frame.bounds.h) // 2)
        x = x + frame.bounds.w + SPREAD
      end
    end,
  }
end

return globalpreview
