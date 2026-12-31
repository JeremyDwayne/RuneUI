-- Saved party choices: each size of group's src/track/party settings and the sidebar's state. Pure: reads and writes
-- go through a store with get(key) and set(key, table), so specs use a fake. Nothing here names another player.
local edits = require("src/settings/edits")
local fields = require("src/settings/fields")
local grows = require("src/lib/grows")
local labels = require("src/settings/labels")
local party = require("src/track/party")
local styling = require("src/settings/style")
local tagplaces = require("src/lib/tagplaces")
local textures = require("src/data/textures")
local tileborder = require("src/settings/tileborder")
local util = require("src/lib/util")

local savedparty = {}

-- The range of each tier number a player can set.
savedparty.TIER_RANGES = {
  w = { min = 40, max = 200 },
  h = { min = 16, max = 80 },
  columns = { min = 1, max = 10 },
  rows = { min = 1, max = 10 },
  tagLine = { min = 1, max = 10 },
  tagMost = { min = 1, max = 10 },
  tagSize = { min = 10, max = 20 },
}
-- Keys whose saved data may hold other players' names, which load empties.
local NAME_KEYS = { "partyRoles" }
for slot = 1, 8 do
  NAME_KEYS[#NAME_KEYS + 1] = "partyPreset" .. slot
end

-- Every tier setting. A number outside its range is refused.
local SCHEMA = {
  showSelf = fields.bool(),
  grow = fields.option(grows.WAYS),
  colour = fields.colour(styling.BAR_COLOURS),
  healthColour = fields.healthColour(styling.BAR_COLOURS),
  border = tileborder.field("hud"),
  barTexture = fields.option(styling.OWN_TEXTURES),
  barTextureStrength = fields.strict(textures.STRENGTH),
  font = fields.option(styling.OWN_FONTS),
  edge = fields.option(styling.OWN_EDGES),
  textColour = fields.colour(styling.OWN_TEXT_COLOURS),
  lifepoints = fields.option(party.LIFEPOINTS),
  tagPlace = fields.option(tagplaces.PLACES),
  tagGrow = fields.option({ "row", "column" }),
}
for field, range in pairs(savedparty.TIER_RANGES) do
  SCHEMA[field] = fields.strict(range)
end

-- Tier id's saved settings over its defaults, dropping each malformed one.
local function readTier(saved, id)
  saved = util.tableOr(saved)
  local tier = fields.read(SCHEMA, saved, party.TIER_DEFAULTS[id])
  -- A tier saved before labels had settings kept its name's and number's sizes under these.
  local older = { name = { size = saved.nameSize }, number = { size = saved.numberSize } }
  tier.labels = labels.read(saved.labels, labels.read(older, party.defaultLabels(id)))
  return tier
end

-- Loads the party choices from store, dropping malformed entries.
function savedparty.load(store)
  local saved = util.tableOr(store.get("party"))
  local tiers = {}
  for id in pairs(party.TIER_DEFAULTS) do
    tiers[id] = readTier(util.tableOr(saved.tiers)[id], id)
  end
  local sidebar = { on = saved.sidebar ~= false, collapsed = saved.collapsed == true }
  for _, key in ipairs(NAME_KEYS) do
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

  -- { [tier id] = settings } for every src/track/party tier, as its TIER_DEFAULTS. Read only.
  function s.partyTiers()
    return tiers
  end

  s.partyVersion = edit.version

  -- Saves one of a tier's settings, or with preview shows it, and returns whether it changed, as edits.put. A value
  -- its check refuses changes nothing.
  function s.setPartyTier(id, field, value, preview)
    return edit.put(id, tiers[id], field, SCHEMA[field].check(value), preview)
  end

  -- Saves one field of tier's label id, or with preview shows it, and returns whether it changed, as edits.put.
  function s.setPartyLabel(tier, id, field, value, preview)
    return edit.put("labels", tiers[tier].labels[id], field, labels.check(field, value), preview)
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
