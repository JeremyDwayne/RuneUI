-- The preview of the Nameplates page: the target's nameplate with its debuffs, or two names as they draw over heads,
-- of players, or of a boss and another enemy.
local bossnames = require("src/track/bossnames")
local frames = require("src/track/frames")
local id = require("src/data/gameids")
local plate = require("src/elements/plate")
local samplefight = require("src/track/samplefight")
local targetplate = require("src/hud/targetplate")

local platespreview = {}

-- The space between the two names, and from the target's nameplate to the edge its debuffs are not on.
local SPREAD, EDGE = 60, 22
-- The names each part shows, with the src/settings/style look's kind each draws as.
local NAMES = {
  players = { { name = "Oakhelm", kind = "player" }, { name = "Mirelle", kind = "player" } },
  enemies = { { name = "General Graardor", kind = "boss" }, { name = "Skeleton", kind = "enemy" } },
}
-- The debuffs on the target: Vulnerability, Punctured with its stacks, and Bloated about to run out.
local DEBUFFS = samplefight.known({
  { sprite = id.Sprite.AIF_MAGIC_STANDARD_ICONS_63, text = "27", left = 27, full = 60, fill = 0.45 },
  { sprite = id.Sprite.COMBAT_ICON_BUFF_26, text = "18", stacks = "5", left = 18, full = 30, fill = 0.6 },
  { sprite = id.Sprite.BUFF_ICON_NECROMANCY_BLOATED, text = "4", left = 4, full = 20, fill = 0.2, highlight = true },
})

local function names(layer, stage, shown)
  local plates = {}
  for i in ipairs(shown) do
    plates[i] = plate.create(layer)
  end
  return function()
    local look = stage.ctx.hudLook().plates
    for i, each in ipairs(shown) do
      local name = each.kind == "boss" and look.shortNames and bossnames.short(each.name) or each.name
      plates[i].show(name, look[each.kind], nil, 1)
      -- Each side of the middle by half the space, and by about half of the longest name.
      local side = (i == 1 and -1 or 1) * (SPREAD + look[each.kind].size * 4)
      plates[i].place(stage.w // 2 + side, (stage.h + look[each.kind].size) // 2)
    end
  end
end

local function target(layer, stage)
  local ctx = stage.ctx
  local side = nil
  local shown = targetplate.create(layer, {
    saved = ctx.saved,
    on = { targetPlate = true },
    hides = { targetPanel = true },
    info = ctx.buffInfo,
    place = function()
      local foot = side == "top" and stage.h - EDGE or side == "bottom" and 2 * EDGE or stage.h // 2 + EDGE // 2
      return (stage.w - targetplate.W) // 2, 0, targetplate.W, foot, true
    end,
    standIn = function() end,
  })
  return function()
    side = ctx.saved.appearance().targetPlateSide
    shown.setLook(ctx.hudLook())
    shown.update(frames.target(samplefight.TARGET))
    shown.debuffs(DEBUFFS)
    shown.follow()
  end
end

function platespreview.create(layer, stage)
  local shown = NAMES[stage.part.id]
  return { show = shown and names(layer, stage, shown) or target(layer, stage) }
end

return platespreview
