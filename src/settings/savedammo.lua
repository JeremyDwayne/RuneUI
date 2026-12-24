-- Saved ammo icon and ammo text: whether each shows, its look, when it shows and its labels, under one key. Pure:
-- reads and writes go through a store with get(key) and set(key, table), so specs use a fake.
local edits = require("src/settings/edits")
local fields = require("src/settings/fields")
local labeldefs = require("src/lib/labeldefs")
local labels = require("src/settings/labels")
local tileborder = require("src/settings/tileborder")
local tileicon = require("src/settings/tileicon")
local util = require("src/lib/util")

local savedammo = {}

savedammo.KEY = "ammo"
savedammo.ELEMENTS = {
  { id = "icon", label = "Icon", element = "ammoIcon" },
  { id = "text", label = "Text", element = "ammoText" },
}
-- Where the icon's name goes.
savedammo.NAMES = {
  { id = "on", label = "On icon" },
  { id = "under", label = "Below icon" },
  { id = "beside", label = "Beside icon" },
}
-- How the stacks show.
savedammo.STACKS = { { id = "number", label = "Number" }, { id = "blocks", label = "Blocks" } }
savedammo.ICON_SIZE = { min = 24, max = 80 }
-- How much of the icon shows while its cooldown runs, a percent.
savedammo.COOLING = { min = 0, max = 100, step = 2 }
-- Each label of the icon and its default: on the icon, the name along the bottom, the stacks top right and the
-- earned buff's time in the middle. The text draws in its name label's size and colour.
savedammo.LABELS = {
  labeldefs.new("name", 8),
  labeldefs.new("stacks", 3),
  labeldefs.new("earned", 5),
}
local LABEL_DEFAULTS = labeldefs.defaults(savedammo.LABELS)

-- Which edge of the text stays still as it grows: its left, its middle or its right.
savedammo.ALIGNS = {
  { id = "left", label = "Left" },
  { id = "centre", label = "Centre" },
  { id = "right", label = "Right" },
}

-- The icon's background and border read as a cooldown bar's, and its zoom, x and y as an icon's on one. The text's
-- stacks can be "off", where the icon's have a label to turn off.
local SCHEMAS = {
  icon = {
    on = fields.bool(false),
    size = fields.number(savedammo.ICON_SIZE, 45),
    background = fields.colour({ "default" }, "default"),
    border = tileborder.field("default"),
    zoom = fields.number(tileicon.ZOOM, 100),
    x = fields.number(tileicon.NUDGE, 0),
    y = fields.number(tileicon.NUDGE, 0),
    cooling = fields.number(savedammo.COOLING, 38),
    name = fields.option(savedammo.NAMES, "on"),
    stacks = fields.option(savedammo.STACKS, "number"),
    short = fields.bool(true),
    rule = fields.rule(),
  },
  text = {
    on = fields.bool(false),
    stacks = fields.option({ "number", "blocks", "off" }, "number"),
    short = fields.bool(false),
    align = fields.option(savedammo.ALIGNS, "left"),
    rule = fields.rule(),
  },
}

-- Loads the icon's and the text's settings from store.
function savedammo.load(store)
  local saved = util.tableOr(store.get(savedammo.KEY))
  local elements = {}
  for id, schema in pairs(SCHEMAS) do
    elements[id] = fields.read(schema, saved[id])
    elements[id].labels = labels.read(util.tableOr(saved[id]).labels, LABEL_DEFAULTS)
  end
  -- Saves both elements, each one's labels as only what differs from their defaults.
  local edit = edits.new(function()
    local saving = {}
    for id, element in pairs(elements) do
      saving[id] = labels.saving(element, LABEL_DEFAULTS)
    end
    store.set(savedammo.KEY, saving)
  end)

  local s = {}

  -- { icon, text }, each { on, stacks, short, rule, labels }, the text's align and the rest of the icon's fields. Read
  -- only.
  function s.ammo()
    return elements
  end

  -- Saves one of an element's settings, or with preview shows it, and returns whether it changed, as edits.put.
  function s.setAmmo(id, field, value, preview)
    return edit.put(id, elements[id], field, SCHEMAS[id][field].check(value), preview)
  end

  -- Saves one field of an element's label, or with preview shows it, and returns whether it changed, as edits.put.
  function s.setAmmoLabel(id, labelID, field, value, preview)
    return edit.put("labels", elements[id].labels[labelID], field, labels.check(field, value), preview)
  end

  return s
end

return savedammo
