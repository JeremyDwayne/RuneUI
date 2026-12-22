-- Saved party choices: each tier's cell size, cells per row and column, fill, growth, Show my frame, look and where
-- its tags sit, and the sidebar's state. Pure: reads and writes go through a store with get(key) and set(key,
-- table), so specs use a fake. Nothing here names another player.
local edits = require("src/edits")
local fields = require("src/fields")
local labels = require("src/labels")
local party = require("src/party")
local styling = require("src/style")
local tagplaces = require("src/tagplaces")
local util = require("src/util")

local savedparty = {}

-- The range of each tier number a player can set.
savedparty.TIER_RANGES = {
  w = { 40, 200 },
  h = { 16, 80 },
  columns = { 1, 10 },
  rows = { 1, 10 },
  tagLine = { 1, 10 },
  tagMost = { 1, 10 },
  tagSize = { 10, 20 },
}
-- Keys whose saved data may hold other players' names. The store has no delete, so load empties each one
-- that still holds anything.
savedparty.NAME_KEYS = { "partyRoles" }
for slot = 1, 8 do
  savedparty.NAME_KEYS[#savedparty.NAME_KEYS + 1] = "partyPreset" .. slot
end

-- Every tier setting. A number outside its range is refused.
local SCHEMA = {
  showSelf = fields.bool(),
  fill = fields.option({ "rows", "columns" }),
  growX = fields.option({ "right", "left" }),
  growY = fields.option({ "down", "up" }),
  colour = fields.colour(styling.BAR_COLOURS),
  font = fields.option(styling.OWN_FONTS),
  edge = fields.option(styling.OWN_EDGES),
  textColour = fields.option(styling.OWN_TEXT_COLOURS),
  lifepoints = fields.option(party.LIFEPOINTS),
  tagPlace = fields.option(tagplaces.PLACES),
  tagGrow = fields.option({ "row", "column" }),
}
for field, range in pairs(savedparty.TIER_RANGES) do
  SCHEMA[field] = fields.strict({ min = range[1], max = range[2] })
end

-- Tier id's saved settings over its defaults, dropping each malformed one. grid is the one { fill, growX, growY } that
-- earlier saves hold for every tier, which a tier with none of its own takes.
local function readTier(saved, grid, id)
  saved = util.tableOr(saved)
  local tier = fields.read(SCHEMA, saved, fields.read(SCHEMA, grid, party.TIER_DEFAULTS[id]))
  -- A tier saved before labels had settings kept its name's and number's sizes under these.
  local older = { name = { size = saved.nameSize }, number = { size = saved.numberSize } }
  tier.labels = labels.read(saved.labels, labels.read(older, party.defaultLabels(id)))
  return tier
end

-- Loads the party choices from store, dropping malformed entries.
function savedparty.load(store)
  local saved = util.tableOr(store.get("party"))
  local grid = util.tableOr(saved.grid)
  grid = { fill = grid.fill, growX = grid.growX, growY = grid.growY }
  local tiers = {}
  for id in pairs(party.TIER_DEFAULTS) do
    tiers[id] = readTier(util.tableOr(saved.tiers)[id], grid, id)
  end
  local sidebar = { on = saved.sidebar ~= false, collapsed = saved.collapsed == true }
  for _, key in ipairs(savedparty.NAME_KEYS) do
    local old = store.get(key)
    if next(util.tableOr(old)) ~= nil then
      store.set(key, {})
    end
  end

  -- Saves every tier, each tier's labels as only what differs from their defaults.
  local function saveParty()
    local saving = {}
    for id, tier in pairs(tiers) do
      saving[id] = labels.saving(tier, party.TIER_DEFAULTS[id].labels)
    end
    store.set("party", {
      tiers = saving,
      sidebar = sidebar.on,
      collapsed = sidebar.collapsed,
    })
  end
  local edit = edits.new(saveParty)

  local s = {}

  -- { [tier id] = settings } for every src/party tier, as its TIER_DEFAULTS. Read only.
  function s.partyTiers()
    return tiers
  end

  s.partyVersion = edit.version

  -- Shows value for one of a tier's settings until the next save. A value its check refuses changes nothing.
  function s.previewPartyTier(id, field, value)
    edit.put(id, tiers[id], field, SCHEMA[field].check(value), true)
  end

  -- Saves one of a tier's settings.
  function s.setPartyTier(id, field, value)
    s.previewPartyTier(id, field, value)
    saveParty()
  end

  -- Saves one field of tier's label id, or with preview shows it, and returns whether it changed, as edits.put.
  function s.setPartyLabel(tier, id, field, value, preview)
    return edit.put("labels", tiers[tier].labels[id], field, labels.check(field, value), preview)
  end

  -- Puts tier's labels back to their defaults.
  function s.resetPartyLabels(tier)
    tiers[tier].labels = party.defaultLabels(tier)
    edit.changed()
  end

  -- Gives every tier the colour, text and labels of tier id, leaving their sizes, limits, fill, growth and Show my
  -- frame.
  function s.copyPartyLook(id)
    for each, tier in pairs(tiers) do
      for field in pairs(party.LOOK_DEFAULTS) do
        tier[field] = tiers[id][field]
      end
      if tier ~= tiers[id] then
        tier.labels = labels.read(tiers[id].labels, party.defaultLabels(each))
      end
    end
    edit.changed()
  end

  -- { on, collapsed }: whether the party grid and the sidebar stand in for the game's group window, and
  -- whether the sidebar is folded.
  function s.sidebar()
    return sidebar
  end

  function s.setSidebar(field, value)
    sidebar[field] = value
    saveParty()
  end

  return s
end

return savedparty
