-- A record of what the HUD draws for a saved profile: every element's place and bounds, and every shown label's
-- box, alignment, font, colour, alpha and shadow, edge copies included. take(data, members) loads data, { [store key]
-- = saved table }, through src/settings/settings, builds every element as main.lua does, draws sample models with a
-- group of members, 3 when nil, and returns the record. FIXTURES are saves from before label settings, which
-- spec/support/hudrecord.lua holds the record of, and MEMBERS the group size each draws when not 3.
local fake = require("spec/support/fake_ui")
local draw = require("src/ui/draw")
local fakeStore = require("spec/support/fake_store")
local party = require("src/track/party")
local settings = require("src/settings/settings")
local style = require("src/settings/style")
local view = require("src/elements/view")

local hudshot = {}

hudshot.FIXTURES = {
  -- A new profile in square borders, which the others keep from their save.
  defaults = { upgraded = { version = 21 }, appearance = { hudBorder = "square" } },
  -- Keybinds and seconds off on Major, a large added bar, own text sizes, a larger HUD text step, and Outline on a
  -- font with no outlined copy.
  older = {
    upgraded = { version = 4 },
    bars = { names = { "custom1" } },
    ["bar/major"] = { title = "Major", size = 35, perRow = 6, grow = "down", keybinds = false, seconds = false },
    ["bar/custom1"] = { title = "Big", size = 50, perRow = 8, grow = "down", shared = true },
    appearance = {
      textStep = 2,
      edge = "outline",
      combatBuffsText = 15,
      targetDebuffsText = 12,
      playerColour = "gold",
      textColour = "auto",
    },
    resourceBars = { resource = { textSize = 17 }, souls = { text = true }, castbar = { textSize = 15 } },
    party = { tiers = { party = { nameSize = 15, numberSize = 12, textColour = "yellow" } } },
  },
  -- Noto Sans, whose 13 pt bold has an outlined copy, white text and a smaller text step.
  noto = {
    upgraded = { version = 4 },
    appearance = { font = "noto", edge = "outlineShadow", textStep = -2, textColour = "white" },
  },
  -- A duo with its own font, edge and name size, a cast bar with its own font at the HUD's size, and larger frames.
  duo = {
    upgraded = { version = 4 },
    appearance = { frameWidth = 300, frameHeight = 60 },
    resourceBars = { castbar = { font = "cinzel" } },
    party = { tiers = { duo = { font = "noto", edge = "outline", nameSize = 15 } } },
  },
  -- A large group with its own text sizes and colour, a cast bar with its own font and size, counts on the stack
  -- bars, smaller frames, and a debuff row's own size above the HUD's.
  large = {
    upgraded = { version = 4 },
    appearance = { frameWidth = 200, frameHeight = 32, playerDebuffsText = 12, upkeepBuffsText = 16 },
    resourceBars = {
      castbar = { font = "verdana", textSize = 12 },
      souls = { text = true, textSize = 14 },
      necrosis = { text = true },
      resource = { text = false },
    },
    party = { tiers = { large = { nameSize = 12, numberSize = 15, textColour = "yellow" } } },
  },
  -- A raid with its own font and name size, at a smaller HUD text step.
  raid = {
    upgraded = { version = 4 },
    appearance = { textStep = -1, edge = "outline" },
    party = { tiers = { raid = { font = "cinzel", nameSize = 13 } } },
  },
}
hudshot.MEMBERS = { duo = 2, large = 6, raid = 9 }

-- Sample tiles: ready with a keybind, cooling, blocked, a spender's count over its bar, a charge recharging, and one
-- with no icon showing initials.
local function tiles()
  return {
    { key = "A1", name = "Ready", initials = "RE", icon = 101, keybind = "Q", ready = true },
    { key = "A2", name = "Cooling", initials = "CO", icon = 102, keybind = "W", remaining = 7.2 },
    { key = "A3", name = "Blocked", initials = "BL", icon = 103, keybind = "E", ready = true, usable = false },
    {
      key = "A4",
      name = "Spender",
      initials = "SP",
      icon = 104,
      keybind = "R",
      ready = true,
      count = "4",
      stacks = { key = "necrosis", count = 4, max = 12, gold = 0, notch = 6 },
    },
    {
      key = "A5",
      name = "Charge",
      initials = "CH",
      icon = 105,
      keybind = "T",
      ready = true,
      count = "1",
      charges = { { remaining = 0, length = 10.2 }, { remaining = 6, length = 10.2 } },
    },
    { key = "A6", name = "No icon", initials = "NI", keybind = "Y", ready = true },
  }
end

local FIGHT = {
  name = "Vorago",
  active = true,
  ticks = 217,
  damage = 1600000,
  dps = 12289,
  dpm = 737327,
  casts = 3,
  abilities = { { key = "RANGED_GALESHOT", name = "Galeshot", casts = 19 } },
}

local INCITE = {
  { sprite = 14766, text = "10", stacks = "5", left = 10, full = 20, fill = 0.5, highlight = false },
}

local ASPHYXIATE =
  { start = 227269, name = "Asphyxiate", icon = 14660, duration = 4.2, ticksLeft = 7, hits = { 0, 1.2, 2.4, 3.6 } }

-- Whether c sits under layer.
local function under(c, layer)
  c = c.parent
  while c ~= nil do
    if c == layer then
      return true
    end
    c = c.parent
  end
  return false
end

-- The shown labels under layer, from origin in it, sorted by content, place and colour.
local function labelsUnder(layer, origin)
  local out = {}
  for _, c in ipairs(fake.created) do
    if c.font ~= nil and c.content ~= nil and under(c, layer) and fake.shown(c) then
      out[#out + 1] = {
        content = c.content,
        x = c.x - origin.x,
        y = c.y - origin.y,
        w = c.width,
        h = c.height,
        alignH = c.alignHorizontal,
        alignV = c.alignVertical,
        font = c.font,
        rgb = c.rgb,
        alpha = c.alpha or 1,
        shadow = c.isShadowed == true,
      }
    end
  end
  table.sort(out, function(a, b)
    if a.content ~= b.content then
      return a.content < b.content
    end
    if a.x ~= b.x then
      return a.x < b.x
    end
    if a.y ~= b.y then
      return a.y < b.y
    end
    return a.rgb < b.rgb
  end)
  return out
end

local NAMES = { "Oakhelm", "Mirelle", "Brunt", "Tamsin", "Corvale", "Ysolde", "Hask", "Corwin", "Edda" }

-- The party model of a group of the first count NAMES, the player among them.
local function partyModel(tiers, count)
  local tracker = party.tracker()
  local rows = {}
  for i, name in ipairs({ table.unpack(NAMES, 1, count) }) do
    rows[i] = { name = name, rank = 25847, lifepoints = "9400/12000" }
    tracker.near(name, true)
    tracker.near(name, false)
    tracker.near(name, true)
  end
  tracker.read({ open = true, title = "Oakhelm's group", rows = rows })
  local shown = {}
  for id, tier in pairs(tiers) do
    shown[id] = setmetatable({ showSelf = true }, { __index = tier })
  end
  return tracker.model({ name = "Mirelle", lifepoints = 9372, max = 13200 }, shown)
end

-- A deep copy of value, so loading a fixture leaves it as it was.
local function copy(value)
  if type(value) ~= "table" then
    return value
  end
  local out = {}
  for k, v in pairs(value) do
    out[k] = copy(v)
  end
  return out
end

-- Draws the HUD for data with a group of members, at scale, 1 being 100%. Returns its elements, by name, its root, and
-- redraw(), which gives them the look and the models again as main.lua does after a setting changed.
function hudshot.draw(data, members, scale)
  fake.reset()
  local saved = settings.load(fakeStore(copy(data)))
  local root = fake.component()
  draw.scale(root, scale or 1)
  local tooltip = view.tooltip(root)
  local elements = {
    player = view.playerFrame(root),
    target = view.targetFrame(root),
    party = view.partyGrid(root, tooltip),
    meter = view.meter(root, {}),
  }
  for name, bar in pairs(view.resourceBars(root)) do
    elements[name] = bar
  end
  elements.stacks = view.stackGroup(root, saved.groupedStacks)
  for name, rowStyle in pairs(view.BUFF_ROWS) do
    elements[name] = view.buffRow(root, rowStyle, tooltip, function()
      return {}
    end)
  end
  for _, name in ipairs(saved.cooldownBarNames()) do
    elements[name] = view.cooldownBar(root, tooltip)
    elements[name].configure(saved.cooldownBar(name))
  end
  local function redraw()
    view.setLook(elements, style.look(saved.appearance(), nil, saved.resourceBars(), saved.partyTiers()))
    local player = { hidden = false, name = "Jeremy", valueText = "13.1K | 78%", fill = 0.78, prayerFill = 0.9 }
    elements.player.update(player)
    elements.target.update({ hidden = false, name = "Aviansie", valueText = "6,800 | 58%", fill = 0.58 })
    elements.resource.show({ fill = 0.8, text = "80%", markers = {} })
    elements.souls.show({ key = "souls", count = 2, max = 3, gold = 0 })
    elements.necrosis.show({ key = "necrosis", count = 7, max = 12, gold = 6 })
    elements.castbar.update(ASPHYXIATE)
    for name in pairs(view.BUFF_ROWS) do
      elements[name].update(INCITE, saved.buffTimers(name))
    end
    elements.party.update(partyModel(saved.partyTiers(), members or 3))
    local meterShown = setmetatable({ meter = true }, { __index = saved.appearance() })
    elements.meter.update(meterShown, FIGHT, true)
    for _, name in ipairs(saved.cooldownBarNames()) do
      elements[name].update(tiles(), 0)
    end
    view.arrange(elements, saved.positions(), saved.anchors(), saved.homes())
  end
  redraw()
  return elements, root, redraw
end

function hudshot.take(data, members)
  local elements = hudshot.draw(data, members)
  local record = {}
  for name, element in pairs(elements) do
    local b, o = element.bounds, element.origin or { x = 0, y = 0 }
    record[name] = {
      at = { element.layer.x + o.x, element.layer.y + o.y, b.x, b.y, b.w, b.h },
      labels = labelsUnder(element.layer, o),
    }
  end
  return record
end

return hudshot
