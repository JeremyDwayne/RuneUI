-- The Nameplates page's preview: a player, a boss, an enemy and the player's target as the game's own models, each with
-- what shows over its head in the game, by the settings. An enemy has its name over the health bar the game draws. A
-- docked target panel puts RuneUI's nameplate over the target, the panel itself, drawn as a plain box, or the target's
-- name alone. An undocked one leaves its name over the game's bar, with RuneUI's nameplate apart beside the padlock.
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
-- Who stands in the preview, left to right with the target last: the caption, the name, the plates colour it takes, the
-- appearance field that shows it, its model and whether the game draws a health bar over it.
local SAMPLES = {
  { caption = "Player", name = "Mirelle", tier = "name", shows = "nameplates", model = YOU },
  { caption = "Boss", name = "General Graardor", tier = "boss", shows = "enemyNames", model = BOSS, bar = true },
  { caption = "Enemy", name = "Training dummy", tier = "enemy", shows = "enemyNames", model = DUMMY, bar = true },
  { caption = "Your target", name = "Training dummy", tier = "enemy", shows = "enemyNames", model = DUMMY, bar = true },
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
-- The height of the game's target panel, which is as wide as the nameplate.
local PANEL_H = 67
-- The space between the target's nameplate and the backdrop's buttons, which debuffs on its right run under.
local GAP = 12
-- The room kept beside the nameplate for the debuffs there, with the padlock.
local SIDE_ROOM = 116
-- Where an undocked panel's padlock goes, from the nameplate's left, by the side the debuffs are on: clear of the
-- target's name, and of the backdrop's buttons.
local LOCK_AT = {
  top = { x = 0, y = 38 },
  bottom = { x = 0, y = 6 },
  left = { x = 0, y = 38 },
  right = { x = -SIDE_ROOM, y = 38 },
}
-- The game's bar at full health, row by row inside its dark outline: its colour at the left end, SHINE px in and at the
-- right end. It is never part red, which is hard to tell from green for some players.
local OUTLINE = draw.opaque(0x0a1003)
local SHINE = 15
local ROWS = {
  { 0x67a709, 0x4f9607, 0x2c8307 },
  { 0x9bd505, 0x77c706, 0x55b909 },
  { 0x9ecf05, 0x64c102, 0x36b403 },
  { 0x8ecb02, 0x50bb03, 0x2aad05 },
  { 0x4ea009, 0x298706, 0x147f05 },
}

-- The game's health bar on layer, its middle at x.
local function gameBar(layer, x)
  local canvas = draw.new(ui.Canvas, layer)
  draw.pos(canvas, x - BAR.w // 2, BAR.y)
  draw.size(canvas, BAR.w, BAR.h)
  canvas:AddRectangle(1, 0, BAR.w - 2, BAR.h, OUTLINE)
  canvas:AddRectangle(0, 1, BAR.w, BAR.h - 2, OUTLINE)
  for y, row in ipairs(ROWS) do
    -- The first and last rows are a pixel shorter at each end, which rounds the corners.
    local left = (y == 1 or y == #ROWS) and 2 or 1
    local middle, right = 1 + SHINE, BAR.w - left
    canvas:AddGradientH(left, y, middle - left, 1, draw.opaque(row[1]), draw.opaque(row[2]))
    canvas:AddGradientH(middle, y, right - middle, 1, draw.opaque(row[2]), draw.opaque(row[3]))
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
  local apart = (targetX - targetplate.W // 2 - SIDE_ROOM) // (TARGET - 1)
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

  -- The game's target panel, its foot where the nameplate's is.
  local panel = draw.new(ui.Layer, layer)
  draw.pos(panel, targetX - targetplate.W // 2, BAR.y + BAR.h - PANEL_H)
  draw.size(panel, targetplate.W, PANEL_H)
  draw.rect(panel, draw.WINDOW.bronze, 0, 0, targetplate.W, PANEL_H)
  draw.rect(panel, draw.WINDOW.row, 1, 1, targetplate.W - 2, PANEL_H - 2)
  local panelName = draw.windowText(panel, draw.FONTS.body, ui.AlignMode.CENTRE, 0, 0, targetplate.W, PANEL_H)
  draw.set(panelName, "content", "Game's target panel")

  -- The padlock of a panel in a window of its own, which the nameplate stands beside.
  local lock = draw.new(ui.Sprite, layer)
  draw.size(lock, targetplate.LOCK, targetplate.LOCK)
  draw.set(lock, "sprite", id.Sprite.HUD_COMBAT_BTN_UNLOCKED)
  local lockX, lockY = 0, 0

  -- covered is whether what is over the target names it, so its name over its head goes.
  local docked, covered = true, false
  local on, hides = {}, {}
  local plate = targetplate.create(layer, {
    saved = saved,
    on = on,
    hides = hides,
    info = deps.auraInfo,
    place = function()
      if docked then
        return targetX - targetplate.W // 2, BAR.y + BAR.h - PANEL_H, targetplate.W, PANEL_H, true
      end
      return lockX, lockY, targetplate.W, PANEL_H, false
    end,
    cover = function(name)
      covered = name ~= nil
    end,
  })

  local p = {}

  function p.show(look, appearance)
    modules.hides(modules.state(saved, on), appearance, hides, docked)
    local at = LOCK_AT[look.plates.debuffs.side]
    lockX, lockY = targetX - targetplate.W // 2 - targetplate.LOCK + at.x, at.y
    draw.pos(lock, lockX, lockY)
    draw.set(lock, "hidden", hides.targetLock or not hides.targetPanel)
    plate.setLook(look)
    plate.update(frames.target(TARGET_READS))
    plate.debuffs(DEBUFFS, appearance.auraBars, saved.auraTimers("targetDebuffs"))
    plate.follow()
    for i, sample in ipairs(SAMPLES) do
      names[i].setLook(look.plates)
      if appearance[sample.shows] and not (i == TARGET and covered) then
        local name = look.plates.shortNames and bossnames.short(sample.name) or sample.name
        names[i].show(name, look.plates[sample.tier])
        names[i].place(xs[i], NAME_Y)
      else
        names[i].hide()
      end
    end
    draw.set(bars[TARGET], "hidden", docked)
    draw.set(panel, "hidden", not docked or hides.targetPanel)
  end

  function p.dock(now)
    docked = now
  end

  return p
end

return platepreview
