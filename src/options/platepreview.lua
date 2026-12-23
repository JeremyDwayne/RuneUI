-- The Nameplates page's preview: a player, a boss, an enemy and the player's target as the game's own models, each with
-- what shows over its head in the game. An enemy has its name over the health bar the game draws. The target has
-- RuneUI's nameplate while the settings and a docked target panel show it, and otherwise its name, which has the game's
-- bar only once the panel is undocked.
local bossnames = require("src/track/bossnames")
local draw = require("src/ui/draw")
local frames = require("src/track/frames")
local modules = require("src/data/modules")
local plateView = require("src/elements/plate")
local previewstrip = require("src/options/previewstrip")
local targetplate = require("src/hud/targetplate")

local platepreview = {}

-- The strip's height.
platepreview.H = 240
-- The models: whose each is, how far off its camera stands, which sets its size, and the animation it plays, for one
-- with no natural pose without. The player's own character has the id -1.
local YOU = { kind = ui.ModelType.PLAYER_MODEL, of = -1, away = 1050 }
local BOSS = {
  kind = ui.ModelType.NPC_MODEL,
  of = id.NPC.GODWARS_BANDOS_AVATAR,
  away = 2300,
  plays = id.Seq.GODWARS_GENERAL_GRAARDOR_2012_READY,
}
local DUMMY = { kind = ui.ModelType.NPC_MODEL, of = id.NPC.CBTV2CA_TRAINING_DUMMY_PUNCHBAG, away = 1050 }
-- Who stands in the preview, left to right with the target last: the caption, the name, the plates colour it takes,
-- its model and whether the game draws a health bar over it.
local SAMPLES = {
  { caption = "Player", name = "Mirelle", tier = "name", model = YOU },
  { caption = "Boss", name = "General Graardor", tier = "boss", model = BOSS, bar = true },
  { caption = "Enemy", name = "Training dummy", tier = "enemy", model = DUMMY, bar = true },
  { caption = "Your target", name = "Training dummy", tier = "enemy", model = DUMMY, bar = true },
}
local TARGET = #SAMPLES
local TARGET_READS =
  { target = 1, name = SAMPLES[TARGET].name, lifepointsLabel = "5,580", healthPercent = 62, bossMax = 9000 }
local DEBUFFS = {
  { sprite = id.Sprite.AIF_MAGIC_STANDARD_ICONS_63, text = "27", left = 27, full = 60, fill = 0.45, highlight = false },
  {
    sprite = id.Sprite.DEBUFF_ICON_NECROMANCY_HAUNTED,
    text = "12",
    left = 12,
    full = 20,
    fill = 0.6,
    highlight = false,
  },
  { sprite = id.Sprite.BUFF_ICON_NECROMANCY_BLOATED, text = "6", left = 6, full = 20, fill = 0.3, highlight = false },
}
-- The bottom of the names, the game's bar under them, the models' feet and the captions, down the strip.
local NAME_Y = 81
local BAR = { y = NAME_Y + 9, w = 56, h = 7 }
local FEET_Y = 204
local CAPTION = { y = 214, w = 160, h = 16 }
-- A model's box. The client stands its feet at the middle and draws past the edges.
local MODEL = { w = 100, h = 82 }
-- The space between the target's nameplate and the backdrop's buttons.
local GAP = 8
-- The game's bar, row by row inside its dark outline: what is left, from its bright left end through SHINE px to where
-- the health ends, and what is gone, left to right.
local OUTLINE = draw.opaque(0x0a1003)
local SHINE = 15
local ROWS = {
  { left = { 0x67a709, 0x4f9607, 0x438f07 }, gone = { 0xb92600, 0xa0150a } },
  { left = { 0x9bd505, 0x77c706, 0x6dc407 }, gone = { 0xcc520a, 0xd0200e } },
  { left = { 0x9ecf05, 0x64c102, 0x56c100 }, gone = { 0xca2600, 0xc21004 } },
  { left = { 0x8ecb02, 0x50bb03, 0x43b803 }, gone = { 0xc91902, 0xba0c06 } },
  { left = { 0x4ea009, 0x298706, 0x268707 }, gone = { 0xba1f01, 0x960f07 } },
}

-- The game's health bar on layer, its middle at x.
local function gameBar(layer, x)
  local canvas = draw.new(ui.Canvas, layer)
  draw.pos(canvas, x - BAR.w // 2, BAR.y)
  draw.size(canvas, BAR.w, BAR.h)
  local inner = BAR.w - 2
  local goneX = 1 + inner * TARGET_READS.healthPercent // 100
  canvas:AddRectangle(1, 0, inner, BAR.h, OUTLINE)
  canvas:AddRectangle(0, 1, BAR.w, BAR.h - 2, OUTLINE)
  for y, row in ipairs(ROWS) do
    -- The first and last rows are a pixel shorter at each end, which rounds the corners.
    local cut = (y == 1 or y == #ROWS) and 1 or 0
    local function run(from, to, a, b)
      canvas:AddGradientH(from, y, to - from, 1, draw.opaque(a), draw.opaque(b))
    end
    run(1 + cut, 1 + SHINE, row.left[1], row.left[2])
    run(1 + SHINE, goneX, row.left[2], row.left[3])
    run(goneX, 1 + inner - cut, row.gone[1], row.gone[2])
  end
  return canvas
end

-- Stands a model on layer with its feet at x, or nothing for one the client has no name for.
local function stand(layer, x, model)
  if model.of == nil then
    return
  end
  local m = draw.new(ui.Model, layer)
  draw.pos(m, x - MODEL.w // 2, FEET_Y - MODEL.h // 2)
  draw.size(m, MODEL.w, MODEL.h)
  m:SetModel(model.kind, model.of)
  draw.set(m, "viewDistance", model.away)
  if model.plays ~= nil then
    draw.set(m, "animID", model.plays)
  end
end

-- Builds the preview on layer, a src/options/previewstrip layer w wide and platepreview.H tall. deps: { saved =
-- src/settings/settings, auraInfo(sprite) naming an icon }. Returns { show(look, appearance), dock(docked) }: show
-- redraws it in a src/settings/style look and the appearance it came from, and dock says whether the game's target
-- panel is docked to the target, true until told.
function platepreview.create(layer, w, deps)
  local saved = deps.saved
  local targetX = w - previewstrip.PICK_W - GAP - targetplate.W // 2
  local apart = (targetX - targetplate.W // 2) // (TARGET - 1)
  -- Each sample's middle across the strip, name and bar. The models are built first, to draw under the rest.
  local xs, names, bars = {}, {}, {}
  for i, sample in ipairs(SAMPLES) do
    xs[i] = i == TARGET and targetX or (i - 1) * apart + apart // 2
    stand(layer, xs[i], sample.model)
  end
  local captions = draw.new(ui.Canvas, layer)
  draw.pos(captions, 0, CAPTION.y)
  draw.size(captions, w, CAPTION.h)
  for i, sample in ipairs(SAMPLES) do
    local font, left = draw.FONTS.small, xs[i] - CAPTION.w // 2
    draw.addEdgedText(captions, left, 0, CAPTION.w, CAPTION.h, sample.caption, font, draw.WINDOW.accent, 0x000000)
    bars[i] = sample.bar and gameBar(layer, xs[i])
    names[i] = plateView.create(layer)
  end

  local docked, plated = true, false
  local on, hides = {}, {}
  local plate = targetplate.create(layer, {
    saved = saved,
    on = on,
    hides = hides,
    info = deps.auraInfo,
    place = function()
      if docked then
        return targetX, BAR.y + BAR.h
      end
    end,
    cover = function(name)
      plated = name ~= nil
    end,
  })

  local p = {}

  function p.show(look, appearance)
    for i, sample in ipairs(SAMPLES) do
      names[i].setLook(look.plates)
      local name = look.plates.shortNames and bossnames.short(sample.name) or sample.name
      names[i].show(name, look.plates[sample.tier])
      names[i].place(xs[i], NAME_Y)
    end
    modules.hides(modules.state(saved, on), appearance, hides)
    plate.setLook(look)
    plate.update(frames.target(TARGET_READS))
    plate.debuffs(DEBUFFS, appearance.auraBars, saved.auraTimers("targetDebuffs"))
    plate.follow()
    if plated then
      names[TARGET].hide()
    end
    draw.set(bars[TARGET], "hidden", docked)
  end

  function p.dock(now)
    docked = now
  end

  return p
end

return platepreview
