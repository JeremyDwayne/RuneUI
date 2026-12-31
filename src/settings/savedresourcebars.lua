-- Saved resource bars: whether each src/settings/bardefs bar is on, its look, labels and when it shows, under one
-- key, and under "seenBars", shared by every profile, which untilWorn bars' items have been worn. Pure: reads and
-- writes go through a store with get(key) and set(key, table), so specs use a fake.
local bardefs = require("src/settings/bardefs")
local edits = require("src/settings/edits")
local fields = require("src/settings/fields")
local labels = require("src/settings/labels")
local styling = require("src/settings/style")
local textures = require("src/data/textures")
local tileborder = require("src/settings/tileborder")
local util = require("src/lib/util")

local savedresourcebars = {}

savedresourcebars.KEY = "resourceBars"
local KEY = savedresourcebars.KEY

local COLOUR = fields.colour(styling.BAR_COLOURS)
-- Every setting a bar may have, whose src/settings/bardefs defaults say which it has.
local SCHEMA = {
  on = fields.bool(),
  hideEmpty = fields.bool(),
  keep = fields.bool(),
  rule = fields.rule(),
  width = fields.number(bardefs.WIDTH),
  colour = COLOUR,
  goldColour = COLOUR,
  changeColour = COLOUR,
  timerColour = COLOUR,
  cooldownColour = COLOUR,
  border = tileborder.field("hud"),
  texture = fields.option(styling.OWN_SHADINGS),
  barTexture = fields.option(styling.OWN_TEXTURES),
  barTextureStrength = fields.strict(textures.STRENGTH),
  font = fields.option(styling.OWN_FONTS),
  shape = fields.option(bardefs.SHAPES),
  changeWhen = fields.option(bardefs.CHANGES),
}
-- Each bar's schema by name: the settings it has, those with a range or choices of the bar's own among them.
local SCHEMAS = {}
for _, def in ipairs(bardefs.BARS) do
  local own = {
    height = fields.number(bardefs.HEIGHTS[def.kind]),
    changeAt = fields.number({ min = 0, max = def.max or 100 }),
  }
  SCHEMAS[def.name] = {}
  for field in pairs(bardefs.defaults(def.name)) do
    SCHEMAS[def.name][field] = own[field] or SCHEMA[field]
  end
end

-- A bar's labels from saved, a stored bar, over defaults, a src/settings/bardefs bar's labels. A bar saved before
-- labels had settings kept whether its value showed under text and the size of every label under textSize.
local function readLabels(saved, defaults)
  local size = saved.textSize
  local older = { value = { on = saved.text, size = size }, name = { size = size }, time = { size = size } }
  return labels.read(saved.labels, labels.read(older, defaults))
end

local function readBar(saved, name)
  local defaults = bardefs.defaults(name)
  local bar = fields.read(SCHEMAS[name], saved, defaults)
  bar.labels = defaults.labels and readLabels(util.tableOr(saved), defaults.labels)
  return bar
end

-- Loads the resource bars from store, reading an unknown or malformed setting as its default.
function savedresourcebars.load(store)
  local saved = util.tableOr(store.get(KEY))
  local bars = {}
  for _, def in ipairs(bardefs.BARS) do
    bars[def.name] = readBar(saved[def.name], def.name)
  end
  local seen = util.tableOr(store.get("seenBars"))

  -- Saves every bar, each bar's labels as only what differs from its defaults.
  local function save()
    local out = {}
    for name, bar in pairs(bars) do
      out[name] = bar.labels and labels.saving(bar, bardefs.defaults(name).labels) or bar
    end
    store.set(KEY, out)
  end
  local edit = edits.new(save)

  local s = {}

  -- { [name] = settings } of every resource bar. Read only.
  function s.resourceBars()
    return bars
  end

  s.resourceBarsVersion = edit.version

  -- Whether a bar other than the cast bar is on.
  function s.anyResourceBar()
    for name, bar in pairs(bars) do
      if bar.on and name ~= "castbar" then
        return true
      end
    end
    return false
  end

  -- Saves one of name's settings, or with preview shows it, and returns whether it changed, as edits.put. A value its
  -- check refuses, or a setting the bar does not have, changes nothing.
  function s.setResourceBar(name, field, value, preview)
    local def = SCHEMAS[name][field]
    return edit.put(name, bars[name], field, def and def.check(value), preview)
  end

  -- Saves one field of name's label id, or with preview shows it, and returns whether it changed, as edits.put.
  function s.setResourceBarLabel(name, id, field, value, preview)
    local own = bars[name].labels
    return edit.put("labels", own and own[id], field, labels.check(field, value), preview)
  end

  -- { [name] = true } for each untilWorn bar whose item has been worn, shared by every profile. Read only.
  function s.seenBars()
    return seen
  end

  -- Records that name's item has been worn, saving only the first time.
  function s.seeBar(name)
    if seen[name] ~= true then
      seen[name] = true
      store.set("seenBars", seen)
    end
  end

  return s
end

return savedresourcebars
