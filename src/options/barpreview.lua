-- The Resource bars page's preview: the chosen bar in a white ring among the bars that show with it, stacked as on the
-- HUD.
local bardefs = require("src/settings/bardefs")
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local frames = require("src/track/frames")
local showrules = require("src/track/showrules")
local style = require("src/settings/style")

local barpreview = {}

local GAP = 3
-- The ring's distance from the bar and its thickness.
local RING_GAP = 2
local RING = 2

-- What it draws: adrenaline at 82%, 3 souls, 8 necrosis, 3 Death Spark, 2 Soul Reave, 2 Bloodlust, 6
-- Primordial Ice, 5 bow stacks, 18 Essence Corruption, 7 Deathspore stacks, 7 s of Icy Precision, a familiar short of
-- full, 1.1 s of a global cooldown gone and a channel two ticks from its end.
local SAMPLE = {
  adrenaline = 820,
  lantern = true,
  spenders = {
    COMBATV2_BUFF_NECROMANCY_RESIDUAL_SOUL_STACKS = 3,
    COMBATV2_BUFF_NECROMANCY_NECROSIS_STACKS = 8,
    COMBATV2_BUFF_NECRO_RASIAL_ARMGUARD_T95_PASSIVE_STACKS = 3,
    COMBATV2_BUFF_NECRO_DEVOURER_ARMGUARD_T95_PASSIVE_STACKS = 2,
    COMBATV2_BUFF_PRIMORDIAL_ICE_STACKS = 6,
    COMBATV2_BUFF_MAGIC_DEVOURER_T95_PASSIVE_STACKS = 18,
    COMBATV2_BUFF_MELEE_BLOODLUST_STACKS = 2,
    COMBATV2_BUFF_PERFECT_EQUILIBRIUM_STACKS = 5,
  },
  familiar = { life = 73, lifeMax = 100, points = 24 },
  wearing = { bow = true, sparks = true, reave = true, ice = true, corruption = true },
  ammo = {
    ammoStacks = { key = "ammoStacks", count = 7, max = 12, gold = 0, name = "Spore" },
    wenStacks = { key = "wenStacks", count = 8, max = 10, gold = 0, timer = "buff", text = "Icy 7s" },
  },
}
local SAMPLE_GLOBAL = { left = 0.7, length = 1.8 }
local SAMPLE_CAST = {
  start = 1,
  name = "Finger of Death",
  icon = id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_FINGER_OF_DEATH,
  style = "necromancy",
  duration = 3.6,
  ticksLeft = 2,
  hits = { 0, 1.2, 2.4 },
}

-- Puts ring, its four sides, round a bar w by h at x, y.
local function placeRing(ring, x, y, w, h)
  local out = RING_GAP + RING
  x, y, w, h = x - out, y - out, w + 2 * out, h + 2 * out
  for i, box in ipairs({
    { x, y, w, RING },
    { x, y + h - RING, w, RING },
    { x, y, RING, h },
    { x + w - RING, y, RING, h },
  }) do
    draw.pos(ring[i], box[1], box[2])
    draw.size(ring[i], box[3], box[4])
  end
end

-- Every bar as the HUD stacks them, the stack bars in their group's order.
local function inOrder(saved)
  local out, stacks = {}, 0
  for i, def in ipairs(bardefs.BARS) do
    if def.kind == "stacks" then
      stacks = stacks + 1
      def = bardefs.BY_NAME[saved.stackOrder()[stacks]]
    end
    out[i] = def
  end
  return out
end

-- A strip w by h at left, top on page, for bar, src/options/barspage's chosen bar, listed holding true for the name
-- of each bar the list has. Returns its redraw.
function barpreview.create(page, left, top, w, h, bar, listed)
  local saved, state = bar.saved, bar.state
  local stage = controls.stage(page, left, top, w, h)
  local stageW, stageH = w - 2, h - 2
  local preview = bar.view.resourceBars(stage)
  preview.globalbar.setGlobal(0, SAMPLE_GLOBAL.length, SAMPLE_GLOBAL.length)
  preview.castbar.update(SAMPLE_CAST)
  local ring = {}
  for i = 1, 4 do
    ring[i] = draw.rect(stage, draw.WINDOW.ring, 0, 0, RING, RING)
  end

  -- Stacks the chosen bar and the listed bars that are on with it, those that show with its combat style or, for a
  -- bar of every style, the one in hand, in the middle of the preview. A stack too tall for it scrolls to the chosen
  -- bar.
  return function()
    local bars, order = saved.bars(), inOrder(saved)
    local combat = bardefs.BY_NAME[state.bar].style or state.hand
    local models = frames.resources(SAMPLE, saved.markers())
    bar.view.setLook(preview, style.look(saved.appearance(), bar.tracker.style(), bars))
    for name, element in pairs(preview) do
      element.fit(bar.widthOf(name))
    end
    local tall = -GAP
    local chosenY = 0
    for _, def in ipairs(order) do
      local element, record = preview[def.name], bars[def.name]
      local with = record.on and (combat == nil and def.style == nil or showrules.hasStyle(record.rule, combat))
      if listed[def.name] and (with or def.name == state.bar) then
        element.show(models[def.name])
        if def.name == state.bar then
          chosenY = tall + GAP
        end
        tall = tall + GAP + element.bounds.h
      else
        element.conceal(false)
      end
    end
    preview.globalbar.step(SAMPLE_GLOBAL.length - SAMPLE_GLOBAL.left)
    local y = (stageH - tall) // 2
    if tall > stageH - 12 then
      y = math.max(stageH - 6 - tall, math.min(6, stageH // 2 - chosenY))
    end
    for _, def in ipairs(order) do
      local element = preview[def.name]
      local b = element.bounds
      if b.h > 0 then
        local x = (stageW - b.w) // 2
        draw.pos(element.layer, x, y)
        if def.name == state.bar then
          placeRing(ring, x, y, b.w, b.h)
        end
        y = y + b.h + GAP
      end
    end
  end
end

return barpreview
