-- Where the HUD draws each resource bar and what is anchored around them, for settings saved by version 1.0 and
-- before: the places an update must keep.
local fake = require("spec/support/fake_ui")
local fakeStore = require("spec/support/fake_store")
local draw = require("src/draw")
local frames = require("src/frames")
local samples = require("spec/support/samples")
local settings = require("src/settings")
local style = require("src/style")
local view = require("src/view")

local READS = {
  adrenaline = 800,
  style = "necromancy",
  spenders = {
    COMBATV2_BUFF_NECROMANCY_RESIDUAL_SOUL_STACKS = 2,
    COMBATV2_BUFF_NECROMANCY_NECROSIS_STACKS = 4,
  },
  familiar = { life = 50, lifeMax = 100, points = 30 },
}

-- c's box in the window: { x, y, w, h }.
local function box(c)
  return { c.parent.x + c.x, c.parent.y + c.y, c.width, c.height }
end

local function shownBox(layer, matches)
  for _, c in ipairs(fake.created) do
    if c.parent == layer and fake.shown(c) and matches(c) then
      return box(c)
    end
  end
end

local function bounds(element)
  local b = element.bounds
  return { element.layer.x + b.x, element.layer.y + b.y, b.w, b.h }
end

-- The HUD a store's settings give a necromancer with a familiar out, 2 souls and 4 necrosis, as window boxes.
local function places(saved)
  fake.reset()
  local s = settings.load(fakeStore(saved))
  local root = fake.component()
  local tooltip = view.tooltip(root)
  local elements = {
    player = view.playerFrame(root),
    target = view.targetFrame(root),
    resource = view.resourceBar(root),
    castbar = view.castBar(root),
    upkeepBuffs = view.auraRow(root, view.AURA_STYLES.upkeepBuffs, tooltip, function()
      return {}
    end),
  }
  for _, name in ipairs(s.groupNames()) do
    local group = view.cooldownGroup(root, tooltip)
    group.configure(s.group(name))
    group.update(samples.readyTiles(#s.keys(name, "necromancy")), 0)
    elements[name] = group
  end
  view.setLook(elements, style.look(s.appearance(), "necromancy"))
  local model = frames.resource(READS, s.markers())
  elements.resource.setGlobal(0, 1.2, 1.8)
  elements.resource.update(model)
  elements.player.showSpenders(model.spenders)
  view.arrange(elements, s.positions(), s.anchors())
  local resource = elements.resource.layer
  local spenders = {}
  for _, host in ipairs({ resource, elements.player.layer }) do
    for _, c in ipairs(fake.created) do
      if c.parent == host and c.Clear ~= nil and c.height == 8 and fake.shown(c) then
        spenders[#spenders + 1] = box(c)
      end
    end
  end
  return {
    adrenaline = shownBox(resource, function(c)
      return c.rgb == draw.COLOURS.border and c.height == s.appearance().barHeight
    end),
    global = shownBox(resource, function(c)
      return c.rgb == draw.COLOURS.border and c.height == 5
    end),
    life = shownBox(resource, function(c)
      return c.rgb == draw.COLOURS.border and c.height == 14
    end),
    souls = spenders[1],
    necrosis = spenders[2],
    castbar = bounds(elements.castbar),
    player = bounds(elements.player),
    utility = bounds(elements.utility),
    upkeepBuffs = bounds(elements.upkeepBuffs),
    rotation = bounds(elements.rotation),
  }
end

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
    adrenaline = { -140, -303, 278, 20 },
    castbar = { -140, -231, 278, 22 },
    global = { -140, -310, 278, 5 },
    life = { -140, -261, 278, 14 },
    necrosis = { -140, -271, 278, 8 },
    player = { -391, -357, 250, 45 },
    rotation = { -141, -357, 280, 45 },
    souls = { -140, -281, 278, 8 },
    upkeepBuffs = { -391, -310, 26, 26 },
    utility = { -80, -193, 158, 30 },
  },
  above = {
    adrenaline = { -140, -260, 278, 20 },
    castbar = { -140, -231, 278, 22 },
    global = { -140, -238, 278, 5 },
    life = { -140, -312, 278, 14 },
    necrosis = { -140, -270, 278, 8 },
    player = { -391, -357, 250, 45 },
    rotation = { -141, -357, 280, 45 },
    souls = { -140, -280, 278, 8 },
    upkeepBuffs = { -391, -310, 26, 26 },
    utility = { -80, -193, 158, 30 },
  },
  player = {
    adrenaline = { -140, -303, 278, 20 },
    castbar = { -140, -251, 278, 22 },
    global = { -140, -310, 278, 5 },
    life = { -140, -281, 278, 14 },
    necrosis = { -391, -310, 250, 8 },
    player = { -391, -367, 250, 65 },
    rotation = { -141, -357, 280, 45 },
    souls = { -391, -320, 250, 8 },
    upkeepBuffs = { -391, -300, 26, 26 },
    utility = { -80, -213, 158, 30 },
  },
  familiarOff = {
    adrenaline = { -161, -303, 320, 26 },
    castbar = { -161, -241, 320, 22 },
    global = { -161, -310, 320, 5 },
    life = { -161, -255, 320, 14 },
    necrosis = { -161, -265, 320, 8 },
    player = { -391, -357, 250, 45 },
    rotation = { -141, -357, 280, 45 },
    souls = { -161, -275, 320, 8 },
    upkeepBuffs = { -391, -310, 26, 26 },
    utility = { -80, -203, 158, 30 },
  },
  free = {
    adrenaline = { -50, -529, 278, 20 },
    castbar = { -50, -448, 278, 22 },
    global = { -50, -507, 278, 5 },
    life = { -50, -478, 278, 14 },
    necrosis = { -50, -488, 278, 8 },
    player = { -391, -357, 250, 45 },
    rotation = { -141, -357, 280, 45 },
    souls = { -50, -498, 278, 8 },
    upkeepBuffs = { -391, -310, 26, 26 },
    utility = { 10, -410, 158, 30 },
  },
  groupsBelow = {
    adrenaline = { -139, -629, 278, 20 },
    castbar = { -139, -654, 278, 22 },
    global = { -139, -607, 278, 5 },
    life = { -139, -578, 278, 14 },
    necrosis = { -139, -588, 278, 8 },
    player = { -391, -361, 250, 45 },
    rotation = { -141, -361, 280, 45 },
    souls = { -139, -598, 278, 8 },
    upkeepBuffs = { -391, -314, 26, 26 },
    utility = { -79, -616, 158, 30 },
  },
}

describe("the HUD's places", function()
  for name, saved in pairs(SAVES) do
    it("draws every bar of the " .. name .. " save where version 1.0 drew it", function()
      assert.are.same(PLACES[name], places(saved))
    end)
  end
end)
