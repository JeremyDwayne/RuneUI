-- The preview of the Nameplates page: the target's nameplate with its debuffs, or two names as they draw over heads,
-- of players, or of a boss and another enemy.
local bossnames = require("src/track/bossnames")
local bufftexts = require("src/elements/bufftexts")
local draw = require("src/ui/draw")
local frames = require("src/track/frames")
local id = require("src/data/gameids")
local labels = require("src/settings/labels")
local outerborder = require("src/settings/outerborder")
local plate = require("src/elements/plate")
local samplefight = require("src/track/samplefight")
local targetplate = require("src/hud/targetplate")
local util = require("src/lib/util")

local platespreview = {}

-- The space between the two names, between the target's nameplate and its debuffs, and the smallest those draw.
local SPREAD, PLATE_GAP, LEAST = 60, 6, 12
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

-- The target's nameplate with its debuffs, in the middle, their icons smaller where they and the texts outside them
-- have no room.
local function target(layer, stage)
  local ctx, texts = stage.ctx, bufftexts.create({ name = "targetPlate" })
  local foot = nil
  local shown = targetplate.create(layer, {
    saved = ctx.saved,
    on = { targetPlate = true },
    hides = { targetPanel = true },
    info = ctx.buffInfo,
    -- In pixels, as the game gives the place of its panel.
    place = function()
      local left, w = (stage.w - targetplate.W) // 2, targetplate.W
      return draw.pixels(layer, left), 0, draw.pixels(layer, w), draw.pixels(layer, foot), true
    end,
    standIn = function() end,
  })
  return function()
    local look = util.copy(ctx.hudLook())
    local debuffs, own = look.plates.target.debuffs, look.buffRows.targetPlate.size
    local plateH, outer = look.plates.target.size + targetplate.TEXT_ROOM, look.outers.targetPlate.outer
    local edge = outer and outerborder.reach(outer).side or 0
    local side, lines = debuffs.side, math.max(1, math.ceil(#DEBUFFS / debuffs.icons.iconsPer))
    local over, spaces = side == "top" or side == "bottom", (lines - 1) * debuffs.icons.iconGap
    texts.setLook(look)
    texts.sizeTo(own)
    local text = texts.of(nil)
    -- What the lines of icons take of the height, with the texts over the first and under the last.
    local room = over and stage.h - plateH - 2 * edge - PLATE_GAP or stage.h
    local tall, above, below = labels.strip({ text.time, text.stacks, text.name }, lines * own + spaces, room)
    local size = math.max(LEAST, (tall - spaces) // lines)
    look.buffRows = util.copy(look.buffRows)
    look.buffRows.targetPlate, tall = { size = size }, lines * size + spaces
    local top = (room - above - tall - below) // 2
    if side == "top" then
      foot = stage.h - top - edge
    elseif side == "bottom" then
      foot = top + edge + plateH
    else
      -- The last line is level with the bar.
      foot = top + above + tall - size // 2 + plateH // 2
    end
    shown.setLook(look)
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
