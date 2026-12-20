-- Saved party choices: each tier's cell size, cells per row and column, fill, growth, Show my frame and
-- look, and the sidebar's state. Pure: reads and writes go through a store with get(key) and set(key,
-- table), so specs use a fake. Nothing here names another player.
local labels = require("src/labels")
local party = require("src/party")
local savedbars = require("src/savedbars")
local styling = require("src/style")
local util = require("src/util")

local savedparty = {}

-- The range of each tier number a player can set.
savedparty.TIER_RANGES = { w = { 40, 200 }, h = { 16, 80 }, columns = { 1, 10 }, rows = { 1, 10 } }
-- Keys whose saved data may hold other players' names. The store has no delete, so load empties each one
-- that still holds anything.
savedparty.NAME_KEYS = { "partyRoles" }
for slot = 1, 8 do
  savedparty.NAME_KEYS[#savedparty.NAME_KEYS + 1] = "partyPreset" .. slot
end

local function optionOf(list)
  return function(value)
    return styling.find(list, value) and value or nil
  end
end

local function oneOf(...)
  local choices = { ... }
  return function(value)
    return util.indexOf(choices, value) and value or nil
  end
end

-- Each tier setting's check, returning a stored or chosen value as the tier holds it, or nil.
local CHECKS = {
  showSelf = function(value)
    if type(value) == "boolean" then
      return value
    end
  end,
  fill = oneOf("rows", "columns"),
  growX = oneOf("right", "left"),
  growY = oneOf("down", "up"),
  colour = savedbars.CHECKS.colour,
  font = savedbars.CHECKS.font,
  edge = optionOf(styling.OWN_EDGES),
  textColour = optionOf(styling.OWN_TEXT_COLOURS),
  lifepoints = optionOf(party.LIFEPOINTS),
}
for field, range in pairs(savedparty.TIER_RANGES) do
  CHECKS[field] = function(value)
    return type(value) == "number" and value >= range[1] and value <= range[2] and math.tointeger(value) or nil
  end
end

-- Each label's default setting by id.
local LABEL_DEFAULTS = party.defaultLabels()

-- A tier's labels from saved, a stored tier. A tier saved before labels had settings kept its name's and number's
-- sizes under nameSize and numberSize.
local function readLabels(saved)
  local own = type(saved.labels) == "table" and saved.labels or {}
  local out = {}
  for id, default in pairs(party.defaultLabels()) do
    out[id] = labels.read(own[id], labels.read({ size = saved[id .. "Size"] }, default))
  end
  return out
end

-- A saved tier over its defaults, dropping each malformed setting. grid is the one { fill, growX, growY } that earlier
-- saves hold for every tier, which a tier with none of its own takes.
local function readTier(saved, grid, default)
  saved = type(saved) == "table" and saved or {}
  local tier = {}
  for field, value in pairs(default) do
    if field ~= "labels" then
      tier[field] = value
      local own = CHECKS[field](saved[field])
      if own == nil and party.GRID_DEFAULTS[field] ~= nil then
        own = CHECKS[field](grid[field])
      end
      if own ~= nil then
        tier[field] = own
      end
    end
  end
  tier.labels = readLabels(saved)
  return tier
end

-- Loads the party choices from store, dropping malformed entries.
function savedparty.load(store)
  local saved = store.get("party")
  if type(saved) ~= "table" then
    saved = {}
  end
  local grid = type(saved.grid) == "table" and saved.grid or {}
  local tiers = {}
  for id, default in pairs(party.TIER_DEFAULTS) do
    tiers[id] = readTier(type(saved.tiers) == "table" and saved.tiers[id], grid, default)
  end
  local sidebar = { on = saved.sidebar ~= false, collapsed = saved.collapsed == true }
  for _, key in ipairs(savedparty.NAME_KEYS) do
    local old = store.get(key)
    if type(old) == "table" and next(old) ~= nil then
      store.set(key, {})
    end
  end

  -- Saves every tier, each tier's labels as only what differs from their defaults.
  local function saveParty()
    local saving = {}
    for id, tier in pairs(tiers) do
      saving[id] = labels.saving(tier, LABEL_DEFAULTS)
    end
    store.set("party", {
      tiers = saving,
      sidebar = sidebar.on,
      collapsed = sidebar.collapsed,
    })
  end

  local version = 0
  local s = {}

  -- { [tier id] = settings } for every src/party tier, as its TIER_DEFAULTS. Read only.
  function s.partyTiers()
    return tiers
  end

  -- A number that changes with every change to a tier.
  function s.partyVersion()
    return version
  end

  -- Shows value for one of a tier's settings until the next save without saving it, as a colour drag does before its
  -- release. A value its check refuses changes nothing.
  function s.previewPartyTier(id, field, value)
    value = CHECKS[field](value)
    if value ~= nil then
      tiers[id][field] = value
      version = version + 1
    end
  end

  -- Saves one of a tier's settings.
  function s.setPartyTier(id, field, value)
    s.previewPartyTier(id, field, value)
    saveParty()
  end

  -- Saves field of tier's label id as src/labels checks it, or with preview shows it until the next save without
  -- saving it, as a colour drag does before its release. Returns whether it changed, or saved a previewed value.
  local previewed = false
  function s.setPartyLabel(tier, id, field, value, preview)
    local setting = tiers[tier].labels[id]
    value = labels.check(field, value)
    if setting == nil or value == nil or value == setting[field] and (preview or not previewed) then
      return false
    end
    setting[field] = value
    previewed = preview == true
    version = version + 1
    if not preview then
      saveParty()
    end
    return true
  end

  -- Puts tier's labels back to their defaults.
  function s.resetPartyLabels(tier)
    tiers[tier].labels = party.defaultLabels()
    version = version + 1
    saveParty()
  end

  -- Gives every tier the colour, text and labels of tier id, leaving their sizes, limits, fill, growth and Show my
  -- frame.
  function s.copyPartyLook(id)
    for _, tier in pairs(tiers) do
      for field in pairs(party.LOOK_DEFAULTS) do
        tier[field] = tiers[id][field]
      end
      if tier ~= tiers[id] then
        tier.labels = readLabels({ labels = tiers[id].labels })
      end
    end
    version = version + 1
    saveParty()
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

  -- Puts every tier and the sidebar back to their defaults.
  function s.resetPartyLayout()
    for id, default in pairs(party.TIER_DEFAULTS) do
      for field, value in pairs(default) do
        tiers[id][field] = value
      end
      tiers[id].labels = party.defaultLabels()
    end
    sidebar.on, sidebar.collapsed = true, false
    version = version + 1
    saveParty()
  end

  return s
end

return savedparty
