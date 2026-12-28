-- Where the HUD draws each resource bar and what is anchored around them, for settings saved by version 1.0 and
-- before: the places an update must keep. With the stacks under the player frame, the frame itself now stays still as
-- they show, 10 px lower than version 1.0 moved it. The default save holds nothing, as a new install does, so it
-- draws at the current default sizes and places.
local fake = require("spec/support/fake_ui")
local bardefs = require("src/settings/bardefs")
local fakeStore = require("spec/support/fake_store")
local frames = require("src/track/frames")
local modules = require("src/data/modules")
local presets = require("src/data/presets")
local resourcebars = require("src/hud/resourcebars")
local samples = require("spec/support/samples")
local savedcooldownbars = require("src/settings/savedcooldownbars")
local settings = require("src/settings/settings")
local style = require("src/settings/style")
local view = require("src/elements/view")

local READS = {
  adrenaline = 800,
  spenders = {
    COMBATV2_BUFF_NECROMANCY_RESIDUAL_SOUL_STACKS = 2,
    COMBATV2_BUFF_NECROMANCY_NECROSIS_STACKS = 4,
  },
  familiar = { life = 50, lifeMax = 100, points = 30 },
}

local function anchor(target, side, align, gap)
  return { target = target, side = side, align = align, gap = gap or 0, offset = 0 }
end

local SAVES = {
  default = {},
  above = { appearance = { spenders = "above" } },
  player = { appearance = { spenders = "player" } },
  familiarOff = { appearance = { familiarLife = false, barWidth = 320, barHeight = 26 } },
  free = {
    layout = { resource = { x = -50, y = -600, anchorX = 0.5, anchorY = 1 } },
    anchors = { castbar = anchor("resource", "bottom", "center"), rotation = anchor("major", "bottom", "center", 4) },
  },
  groupsBelow = {
    layout = {
      resource = { x = -139, y = -700, anchorX = 0.5, anchorY = 1 },
      major = { x = -110, y = -400, anchorX = 0.5, anchorY = 1 },
    },
    anchors = {
      rotation = anchor("major", "bottom", "center", 4),
      castbar = anchor("resource", "top", "center", 3),
      target = anchor("resource", "right", "center", 10),
      utility = anchor("castbar", "bottom", "center", 16),
    },
  },
}

-- The window boxes of each save in SAVES, as { x, y, w, h }.
local PLACES = {
  default = {
    resource = { -188, -311, 376, 14 },
    castbar = { -188, -271, 376, 20 },
    globalbar = { -188, -315, 376, 4 },
    familiarLife = { -159, -173, 318, 10 },
    necrosis = { -188, -283, 376, 10 },
    player = { -438, -356, 250, 38 },
    rotation = { -188, -357, 376, 40 },
    souls = { -188, -295, 376, 10 },
    upkeepBuffs = { -438, -390, 30, 30 },
    utility = { -63, -235, 126, 30 },
  },
  above = {
    resource = { -140, -260, 278, 20 },
    castbar = { -140, -231, 278, 22 },
    globalbar = { -140, -238, 278, 5 },
    familiarLife = { -140, -312, 278, 14 },
    necrosis = { -140, -270, 278, 8 },
    player = { -391, -357, 250, 45 },
    rotation = { -141, -357, 280, 45 },
    souls = { -140, -280, 278, 8 },
    upkeepBuffs = { -391, -310, 26, 26 },
    utility = { -80, -193, 158, 30 },
  },
  player = {
    resource = { -140, -303, 278, 20 },
    castbar = { -140, -251, 278, 22 },
    globalbar = { -140, -310, 278, 5 },
    familiarLife = { -140, -281, 278, 14 },
    necrosis = { -391, -300, 250, 8 },
    player = { -391, -357, 250, 45 },
    rotation = { -141, -357, 280, 45 },
    souls = { -391, -310, 250, 8 },
    upkeepBuffs = { -391, -290, 26, 26 },
    utility = { -80, -213, 158, 30 },
  },
  familiarOff = {
    resource = { -161, -303, 320, 26 },
    castbar = { -161, -241, 320, 22 },
    globalbar = { -161, -310, 320, 5 },
    familiarPoints = { -161, -255, 320, 14 },
    necrosis = { -161, -265, 320, 8 },
    player = { -391, -357, 250, 45 },
    rotation = { -141, -357, 280, 45 },
    souls = { -161, -275, 320, 8 },
    upkeepBuffs = { -391, -310, 26, 26 },
    utility = { -80, -203, 158, 30 },
  },
  free = {
    resource = { -50, -529, 278, 20 },
    castbar = { -50, -448, 278, 22 },
    globalbar = { -50, -507, 278, 5 },
    familiarLife = { -50, -478, 278, 14 },
    necrosis = { -50, -488, 278, 8 },
    player = { -391, -357, 250, 45 },
    rotation = { -141, -357, 280, 45 },
    souls = { -50, -498, 278, 8 },
    upkeepBuffs = { -391, -310, 26, 26 },
    utility = { 10, -410, 158, 30 },
  },
  groupsBelow = {
    resource = { -139, -629, 278, 20 },
    castbar = { -139, -654, 278, 22 },
    globalbar = { -139, -607, 278, 5 },
    familiarLife = { -139, -578, 278, 14 },
    necrosis = { -139, -588, 278, 8 },
    player = { -391, -361, 250, 45 },
    rotation = { -141, -361, 280, 45 },
    souls = { -139, -598, 278, 8 },
    upkeepBuffs = { -391, -314, 26, 26 },
    utility = { -79, -616, 158, 30 },
  },
}

local function bounds(element)
  local b, o = element.bounds, element.origin or { x = 0, y = 0 }
  return { element.layer.x + o.x + b.x, element.layer.y + o.y + b.y, b.w, b.h }
end

-- The ready tiles name's bar shows with combat in the settings s.
local function tilesOf(s, name, combat)
  local count = 0
  for _, key in ipairs(s.barAbilities(name, combat)) do
    local needs = s.cooldownBar(name).shared and presets.NEEDS_STYLE[key] or combat
    count = count + (needs == combat and 1 or 0)
  end
  return samples.readyTiles(count)
end

-- The HUD the settings s give a necromancer with a familiar out, 2 souls and 4 necrosis. Returns its elements.
local function build(s)
  fake.reset()
  local root = fake.component()
  local tooltip = view.tooltip(root)
  local elements = {
    player = view.playerFrame(root),
    target = view.targetFrame(root),
    upkeepBuffs = view.buffRow(root, view.BUFF_ROWS.upkeepBuffs, tooltip, function()
      return {}
    end),
  }
  for name, bar in pairs(view.resourceBars(root)) do
    elements[name] = bar
  end
  elements.stacks = view.stackGroup(root, s.groupedStacks)
  for _, name in ipairs(s.cooldownBarNames()) do
    local group = view.cooldownBar(root, tooltip)
    group.configure(s.cooldownBar(name))
    group.update(tilesOf(s, name, "necromancy"), 0)
    elements[name] = group
  end
  view.setLook(elements, style.look(s.appearance(), "necromancy", s.resourceBars()))
  resourcebars
    .create({ elements = elements, saved = s, on = { resourceBars = true } })
    .update(frames.resources(READS, s.markers()), { style = "necromancy" })
  view.arrange(elements, s.positions(), s.anchors(), s.homes())
  return elements
end

-- The window boxes of the save's HUD.
local function places(save)
  local elements = build(settings.load(fakeStore(SAVES[save])))
  local boxes = {}
  for name in pairs(PLACES[save]) do
    boxes[name] = bounds(elements[name])
  end
  return boxes
end

describe("the HUD's places", function()
  for name in pairs(SAVES) do
    it("draws every bar of the " .. name .. " save where version 1.0 drew it", function()
      assert.are.same(PLACES[name], places(name))
    end)
  end

  it("moves the frames on a weapon swap only by half the icon melee's Rotation is shorter", function()
    local s = settings.load(fakeStore())
    local elements = build(s)
    local before, group = bounds(elements.target), s.cooldownBar("rotation")
    local left = before[1]
    for _, combat in ipairs(savedcooldownbars.STYLES) do
      for _, name in ipairs({ "major", "rotation" }) do
        elements[name].update(tilesOf(s, name, combat), 0)
      end
      before[1] = left - (combat == "melee" and (group.size + group.gap) / 2 or 0)
      view.arrange(elements, s.positions(), s.anchors(), s.homes())
      assert.are.same(before, bounds(elements.target), combat)
    end
  end)

  it("moves nothing sideways as the bars it hangs from go off, wherever they were dragged", function()
    for _, dragged in ipairs({ "none", "major", "resource" }) do
      local s = settings.load(fakeStore())
      if dragged ~= "none" then
        s.setPosition(dragged, { x = 90, y = -600, anchorX = 0.5, anchorY = 1 })
        s.setAnchor(dragged, nil)
      end
      local elements = build(s)
      local function castbar()
        view.arrange(elements, s.positions(), s.anchors(), s.homes())
        local box = bounds(elements.castbar)
        return box[1] + box[3] // 2
      end
      local middle = castbar()
      local out = {}
      modules.set(s, "cooldownBars", false)
      for _, name in ipairs(s.cooldownBarNames()) do
        elements[name].conceal(nil)
      end
      out[1] = castbar()
      -- The other resource bars hide, as each does with its own switch.
      for _, def in ipairs(bardefs.BARS) do
        s.setResourceBar(def.name, "on", def.name == "castbar")
      end
      local on = { resourceBars = true }
      resourcebars.create({ elements = elements, saved = s, on = on }).update({}, { style = "necromancy" })
      out[2] = castbar()
      assert.are.same({ middle, middle }, out, dragged)
      assert.are.equal(dragged == "none", middle == 0)
    end
  end)
end)
