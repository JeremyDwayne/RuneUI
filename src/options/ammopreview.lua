-- The preview of the Ammo tab: the ammo icon or the ammo text three times, as its stacks build, while the buff they
-- earned runs and while they wait to build again.
local ammo = require("src/track/ammo")
local ammoicon = require("src/elements/ammoicon")
local labels = require("src/settings/labels")
local previewstage = require("src/options/previewstage")
local util = require("src/lib/util")

local ammopreview = {}

local GAP = 44
local STATES = { ammo.SAMPLE, ammo.SAMPLE_EARNED, ammo.SAMPLE_COOLING }

function ammopreview.create(layer, stage)
  local ctx, isIcon = stage.ctx, stage.part.id == "ammoIcon"
  local shown = {}
  for i in ipairs(STATES) do
    shown[i] = isIcon and ctx.view.ammoIcon(layer) or ctx.view.ammoText(layer)
  end

  local function update(settings, look)
    for i, element in ipairs(shown) do
      element.setLook(look)
      element.update(STATES[i], settings, true, true)
    end
  end

  -- Draws the icon as large as it fits with every text over and under it. Returns the room those over it and those
  -- under it take.
  local function showIcon(look)
    local settings, texts = util.copy(ctx.saved.ammo().icon), {}
    for id, on in pairs({ name = settings.name == "on", stacks = settings.stacks == "number", earned = true }) do
      if on then
        local setting = settings.labels[id]
        texts[#texts + 1] = { setting = setting, points = labels.points(setting, look, ammoicon.ROLES[id]) }
      end
    end
    local above, below
    settings.size, above, below = labels.strip(texts, ctx.fitOf("ammoIcon") or settings.size, stage.h)
    update(settings, look)
    -- A name or blocks under the icon are part of it, and as tall whatever its size.
    local over = shown[1].bounds.h - (stage.h - above - below)
    if over > 0 then
      settings.size = settings.size - over
      update(settings, look)
    end
    return above, below
  end

  return {
    show = function()
      local look, above, below = ctx.hudLook(), 0, 0
      if isIcon then
        above, below = showIcon(look)
      else
        update(ctx.saved.ammo().text, look)
      end
      previewstage.borders(shown, { stage.part.id }, ctx.saved)
      previewstage.line(shown, { w = stage.w, h = stage.h + above - below }, GAP, true)
    end,
  }
end

return ammopreview
