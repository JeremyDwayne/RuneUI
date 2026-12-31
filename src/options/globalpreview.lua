-- The preview of the Global settings page: an icon for each way one is lit over adrenaline, then the player's and the
-- target's frames, where there is room for them.
local ammo = require("src/track/ammo")
local frames = require("src/track/frames")
local framespreview = require("src/options/framespreview")
local id = require("src/data/gameids")
local layout = require("src/lib/layout")
local previewstage = require("src/options/previewstage")
local samplefight = require("src/track/samplefight")
local savedcooldownbars = require("src/settings/savedcooldownbars")
local tooltip = require("src/ui/tooltip")

local globalpreview = {}

local GAP, SPREAD, SIZE = 6, 18, 36
-- The parts whose outer borders the icons, the ammo icon, the bar and the frames have. The icons follow the one set
-- here.
local NAMES = { "hud", "ammoIcon", "resource", table.unpack(framespreview.PAIR) }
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
  local elements = { icons, proc, bar, both[1], both[2] }
  return {
    show = function()
      local look, settings = ctx.hudLook(), setmetatable({ size = SIZE }, { __index = ctx.saved.ammo().icon })
      icons.setLook(look)
      icons.update(TILES, 0, samplefight.GLOBAL)
      proc.setLook(look)
      proc.update(ammo.SAMPLE_EARNED, settings, true, true)
      previewstage.borders({ icons, proc }, NAMES, ctx.saved)
      local first, second = layout.boxOf(icons), layout.boxOf(proc)
      bar.setLook(look)
      -- As wide as the icons over it, whose borders go as far past them as its own does.
      bar.fit(icons.bounds.w + GAP + second.w)
      bar.show(frames.resources(samplefight.RESOURCES, ctx.saved.markers()).resource)
      showBoth(ctx)
      previewstage.borders(elements, NAMES, ctx.saved)
      local left, tall = first.w + GAP + second.w, first.h + GAP + layout.boxOf(bar).h
      local shown, wide = previewstage.fitting(both, stage.w - left - SPREAD, SPREAD), left
      for _, frame in ipairs(shown) do
        wide = wide + SPREAD + layout.boxOf(frame).w
      end
      local middle, y = (stage.w - wide) // 2, (stage.h - tall) // 2
      -- Left of Dark and Light where it fits there.
      local x = clamp(stage.w - previewstage.BUTTONS_W - GAP - wide, math.min(GAP, middle), middle)
      local at = { { x = x, y = y }, { x = x + first.w + GAP, y = y }, { x = x, y = y + first.h + GAP } }
      x = x + left + SPREAD
      for _, frame in ipairs(shown) do
        local box = layout.boxOf(frame)
        at[#at + 1] = { x = x, y = (stage.h - box.h) // 2 }
        x = x + box.w + SPREAD
      end
      previewstage.put({ icons, proc, bar, table.unpack(shown) }, at)
    end,
  }
end

return globalpreview
