-- The resource bars: each one's element name, label, kind and colour, in list order, and the settings it starts with.
-- Pure data that src/settings/style and src/settings/savedresourcebars share.
local labeldefs = require("src/lib/labeldefs")
local showrules = require("src/track/showrules")
local textures = require("src/data/textures")
local tileborder = require("src/settings/tileborder")
local util = require("src/lib/util")

local bardefs = {}

-- short is what a narrow list calls it. kind is "global" for the global cooldown strip, "fill" for a percent, "stacks"
-- for blocks or "cast". rgb is its Default colour, role its text's HUD role, max the most it holds and shape its first
-- of SHAPES, blocks when nil. style is whose weapons a stack bar starts out showing with, keep whether it starts out
-- staying through a swap of weapon or ammo, absent why one that waits for something does not show without it, untilWorn
-- that it is offered once its item is worn, and off that it starts turned off. An ammo's bar also times the buff its
-- stacks earn and, with cooldown, the wait to build again.
bardefs.BARS = {
  { name = "globalbar", label = "Global cooldown", kind = "global", rgb = 0xf2c66d },
  { name = "resource", label = "Adrenaline", kind = "fill", rgb = 0xffb000, role = "body" },
  {
    name = "souls",
    label = "Residual souls",
    kind = "stacks",
    rgb = 0xdfe4ea,
    role = "small",
    style = "necromancy",
    max = 5,
  },
  {
    name = "necrosis",
    label = "Necrosis",
    kind = "stacks",
    rgb = 0x9b59d0,
    role = "small",
    style = "necromancy",
    max = 12,
  },
  {
    name = "sparks",
    label = "Death Spark",
    kind = "stacks",
    rgb = 0x2fb8b0,
    role = "small",
    style = "necromancy",
    keep = false,
    max = 5,
    absent = "no Omni guard worn",
    untilWorn = true,
  },
  {
    name = "reave",
    label = "Soul Reave",
    kind = "stacks",
    rgb = 0xd977b0,
    role = "small",
    style = "necromancy",
    keep = false,
    max = 4,
    absent = "no Devourer's Guard worn",
    untilWorn = true,
  },
  {
    name = "bloodlust",
    label = "Bloodlust",
    kind = "stacks",
    rgb = 0xc8281c,
    role = "small",
    style = "melee",
    max = 8,
  },
  {
    name = "ice",
    label = "Primordial Ice",
    kind = "stacks",
    rgb = 0x8fd0f0,
    role = "small",
    style = "melee",
    keep = true,
    max = 10,
    absent = "no Dark Ice or Leng weapon worn",
    untilWorn = true,
  },
  {
    name = "bow",
    label = "Bow of the Last Guardian",
    short = "BOLG stacks",
    kind = "stacks",
    rgb = 0x2b8a1e,
    role = "small",
    style = "ranged",
    keep = false,
    max = 7,
    absent = "no Bow of the Last Guardian worn",
    untilWorn = true,
  },
  {
    name = "corruption",
    label = "Essence Corruption",
    short = "Corruption",
    kind = "stacks",
    rgb = 0xc56a1a,
    role = "small",
    style = "magic",
    keep = true,
    max = 100,
    shape = "bar",
    absent = "no Roar of Awakening or Ode to Deceit worn",
    untilWorn = true,
  },
  {
    name = "ammoStacks",
    label = "Deathspore stacks",
    short = "Deathspore",
    kind = "stacks",
    rgb = 0x9fd3ee,
    role = "small",
    style = "ranged",
    max = 12,
    absent = "no Deathspore arrows in use",
    ammo = true,
    keep = true,
    cooldown = true,
    off = true,
  },
  {
    name = "wenStacks",
    label = "Wen stacks",
    kind = "stacks",
    rgb = 0x3a8dde,
    role = "small",
    style = "ranged",
    max = 10,
    absent = "no Wen arrows in use",
    ammo = true,
    keep = true,
    off = true,
  },
  {
    name = "familiarLife",
    label = "Familiar lifepoints",
    short = "Familiar life",
    kind = "fill",
    rgb = 0xc8281c,
    role = "small",
    absent = "no familiar out",
  },
  {
    name = "familiarPoints",
    label = "Familiar special",
    kind = "fill",
    rgb = 0x2f6fb0,
    role = "small",
    absent = "no familiar out",
  },
  { name = "castbar", label = "Cast bar", kind = "cast", rgb = 0x2f6fb0, role = "body", absent = "not casting" },
}
bardefs.BY_NAME = {}
-- The stack bars' names, in the order their group first holds them, and the group's own name as an element.
bardefs.STACKS = {}
bardefs.GROUP = "stacks"
for _, def in ipairs(bardefs.BARS) do
  bardefs.BY_NAME[def.name] = def
  if def.kind == "stacks" then
    bardefs.STACKS[#bardefs.STACKS + 1] = def.name
  end
end

-- The labels each kind of bar draws, in the order its page lists them.
bardefs.LABELS = {
  global = {},
  fill = { labeldefs.new("value", 5) },
  stacks = { labeldefs.new("value", 5, false) },
  cast = { labeldefs.new("name", 4), labeldefs.new("time", 6) },
}

-- What a whole cast's stacks and an ammo's earned buff, the changed colour and an ammo's cooldown are by default.
bardefs.GOLD = 0xf2c66d
bardefs.COOLDOWN = 0xe5483b
bardefs.CHANGED = 0xffffff

bardefs.SHAPES = { { id = "blocks", label = "Blocks" }, { id = "bar", label = "Bar" } }
bardefs.CHANGES = {
  { id = "off", label = "Off" },
  { id = "below", label = "Below" },
  { id = "above", label = "At or above" },
}
-- The range of a bar's width, and of each kind's height.
bardefs.WIDTH = { min = 120, max = 1000 }
bardefs.HEIGHTS = {
  global = { min = 3, max = 20 },
  fill = { min = 8, max = 40 },
  stacks = { min = 4, max = 40 },
  cast = { min = 14, max = 40 },
}

-- The height each bar starts at, a stack bar left out at STACK_HEIGHT. The ammo stacks bars are taller for the count
-- and times they write.
local HEIGHT = { globalbar = 4, resource = 14, castbar = 20, familiarLife = 10, familiarPoints = 10 }
HEIGHT.ammoStacks, HEIGHT.wenStacks = 14, 14
local STACK_HEIGHT = 10

-- The bars that start with Global settings' border. The rest are thin, and start with a square one.
local HUD_BORDER = { resource = true, castbar = true }

-- Whether name is the stack bars group or one of its bars out of it.
function bardefs.isStack(name)
  return name == bardefs.GROUP or util.indexOf(bardefs.STACKS, name) ~= nil
end

-- The settings name's bar starts with: on, its showrules rule, size and colour, and what its kind adds. border is a
-- src/settings/tileborder, texture the id of its shading and barTexture that of the picture over it, at
-- barTextureStrength percent. Any of the three is "hud" to follow Global settings. labels holds each of the kind's
-- LABELS settings by id. changeWhen, changeAt and changeColour turn the bar another colour below, or at or above, a
-- percent or number of stacks. timerColour and cooldownColour are an ammo's earned buff's and its cooldown's.
function bardefs.defaults(name)
  local def = bardefs.BY_NAME[name]
  local rule = showrules.read(def.style and { styles = { [def.style] = true } })
  local bar = { on = not def.off, rule = rule, width = 278, colour = "default", keep = def.keep }
  bar.height = HEIGHT[name] or STACK_HEIGHT
  bar.border = HUD_BORDER[name] and "hud" or tileborder.HUD.square
  if def.kind == "global" then
    return bar
  end
  bar.labels = labeldefs.defaults(bardefs.LABELS[def.kind])
  -- Adrenaline's percent fits its thinner bar at 11 pt, a pixel low so its digits sit in the middle of the fill.
  if name == "resource" then
    bar.labels.value.size = 11
    bar.labels.value.y = 1
  end
  if def.kind ~= "stacks" then
    bar.texture = def.role == "small" and "flat" or "hud"
    bar.barTexture, bar.barTextureStrength = "hud", textures.START
  end
  if def.kind == "cast" then
    bar.font = "hud"
    return bar
  end
  bar.changeWhen = "off"
  bar.changeAt = def.kind == "fill" and 25 or def.max // 2
  bar.changeColour = "default"
  if def.kind == "stacks" then
    bar.shape = def.shape or "blocks"
    bar.goldColour = "default"
    bar.hideEmpty = false
  end
  if def.ammo then
    bar.labels.value.on = true
    bar.timerColour = "default"
    if def.cooldown then
      bar.cooldownColour = "default"
    end
  end
  return bar
end

return bardefs
