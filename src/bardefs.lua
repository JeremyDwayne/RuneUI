-- The resource bars: each one's element name, label, kind and colour, in list order, and the settings it starts with.
-- Pure data that src/style and src/savedbars share.
local showrules = require("src/showrules")

local bardefs = {}

-- kind is "global" for the global cooldown strip, "fill" for a bar with a percent, "stacks" for a row of blocks and
-- "cast" for the cast bar. rgb is what Default means for its colour and role the HUD text role of its text. style is
-- the combat style that builds a stack bar's stacks, whose weapons alone it starts out showing with, max the most it
-- holds, needs what a bar waits for before it shows at all, keep, set on a bar for a weapon or an ammo, whether it
-- starts out staying after a swap to another while it has stacks, untilWorn that its bar stays off the Bars page and
-- out of edit mode until its item has been worn once, shape the one of SHAPES it starts in, blocks when nil, and off
-- says it starts turned off. ammo marks an ammo's stacks, whose bar also times the buff they earn and, with cooldown,
-- the wait before they build again.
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
    needs = "Omni guard worn",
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
    needs = "Devourer's Guard worn",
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
    needs = "Dark ice or Leng worn",
    untilWorn = true,
  },
  {
    name = "bow",
    label = "Bow of the Last Guardian",
    kind = "stacks",
    rgb = 0x2b8a1e,
    role = "small",
    style = "ranged",
    keep = false,
    max = 7,
    needs = "Bow worn",
    untilWorn = true,
  },
  {
    name = "corruption",
    label = "Essence Corruption",
    kind = "stacks",
    rgb = 0xc56a1a,
    role = "small",
    style = "magic",
    keep = true,
    max = 100,
    shape = "bar",
    needs = "Roar or Ode worn",
    untilWorn = true,
  },
  {
    name = "ammoStacks",
    label = "Deathspore stacks",
    kind = "stacks",
    rgb = 0x9fd3ee,
    role = "small",
    style = "ranged",
    max = 12,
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
    ammo = true,
    keep = true,
    off = true,
  },
  {
    name = "familiarLife",
    label = "Familiar lifepoints",
    kind = "fill",
    rgb = 0xc8281c,
    role = "small",
    needs = "Familiar out",
  },
  {
    name = "familiarPoints",
    label = "Familiar special",
    kind = "fill",
    rgb = 0x2f6fb0,
    role = "small",
    needs = "Familiar out",
  },
  { name = "castbar", label = "Cast bar", kind = "cast", rgb = 0x2f6fb0, role = "body", needs = "While casting" },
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

-- The labels each kind of bar draws, in the order its Labels tab lists them, each with its id, name and default
-- src/labels setting.
local function label(id, title, place, on)
  return { id = id, label = title, default = { on = on, place = place, x = 0, y = 0, size = "hud", colour = "hud" } }
end
bardefs.LABELS = {
  global = {},
  fill = { label("value", "Percent", 5, true) },
  stacks = { label("value", "Count", 5, false) },
  cast = { label("name", "Ability", 4, true), label("time", "Time left", 6, true) },
}

-- What a whole cast's stacks and an ammo's earned buff, the changed colour and an ammo's cooldown are by default.
bardefs.GOLD = 0xf2c66d
bardefs.COOLDOWN = 0xe5483b
bardefs.CHANGED = 0xffffff

bardefs.SHAPES = { { id = "blocks", label = "Blocks" }, { id = "bar", label = "Bar" } }
bardefs.CHANGES = {
  { id = "off", label = "Never" },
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

local HEIGHT = { globalbar = 3, resource = 14, souls = 6, necrosis = 6, sparks = 6, reave = 6, bloodlust = 6 }
HEIGHT.ice, HEIGHT.bow, HEIGHT.corruption = 6, 6, 6
HEIGHT.ammoStacks, HEIGHT.wenStacks = 14, 14
HEIGHT.familiarLife, HEIGHT.familiarPoints, HEIGHT.castbar = 12, 12, 18

-- The settings name's bar starts with: on, its showrules rule, size and colour, and what its kind adds. match is true
-- for the adrenaline bar's width, "parent" for that of what the bar is anchored above or below, as src/barfit works it
-- out, and false for its own. texture is "hud" to follow the Style page, and labels holds each of the kind's LABELS
-- settings by id. changeWhen, changeAt and changeColour turn the bar another colour below, or at or above, a percent or
-- number of stacks. timerColour and cooldownColour are an ammo's earned buff's and its cooldown's.
function bardefs.defaults(name)
  local def = bardefs.BY_NAME[name]
  local rule = showrules.read(def.style and { styles = { [def.style] = true } })
  local bar = { on = not def.off, rule = rule, width = 278, height = HEIGHT[name], colour = "default", keep = def.keep }
  bar.match = name ~= "resource" or "parent"
  if def.kind == "global" then
    return bar
  end
  bar.labels = {}
  for _, each in ipairs(bardefs.LABELS[def.kind]) do
    local setting = {}
    for field, value in pairs(each.default) do
      setting[field] = value
    end
    bar.labels[each.id] = setting
  end
  -- Adrenaline's percent fits its thinner bar at 11 pt, a pixel low so its digits sit in the middle of the fill.
  if name == "resource" then
    bar.labels.value.size = 11
    bar.labels.value.y = 1
  end
  if def.kind ~= "stacks" then
    bar.texture = def.role == "small" and "flat" or "hud"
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
