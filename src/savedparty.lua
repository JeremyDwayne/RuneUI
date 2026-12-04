-- Saved party choices: each tier's cell size, cells per row and column and Show my frame, how the grid fills
-- and grows, and the sidebar's state. Pure: reads and writes go through a store with get(key) and set(key,
-- table), so specs use a fake. Nothing here names another player.
local party = require("src/party")
local util = require("src/util")

local savedparty = {}

-- The range of each tier number a player can set.
savedparty.TIER_RANGES = { w = { 40, 200 }, h = { 16, 80 }, columns = { 1, 10 }, rows = { 1, 10 } }
-- The values each grid setting takes, its default first.
savedparty.GRID_CHOICES = { fill = { "rows", "columns" }, growX = { "right", "left" }, growY = { "down", "up" } }
-- Keys whose saved data may hold other players' names. The store has no delete, so load empties each one
-- that still holds anything.
savedparty.NAME_KEYS = { "partyRoles" }
for slot = 1, 8 do
  savedparty.NAME_KEYS[#savedparty.NAME_KEYS + 1] = "partyPreset" .. slot
end

-- A saved tier over its defaults, keeping each number in range and whole.
local function readTier(saved, default)
  local tier =
    { w = default.w, h = default.h, columns = default.columns, rows = default.rows, showSelf = default.showSelf }
  if type(saved) ~= "table" then
    return tier
  end
  for field, range in pairs(savedparty.TIER_RANGES) do
    local n = saved[field]
    if type(n) == "number" and n >= range[1] and n <= range[2] then
      tier[field] = util.whole(n)
    end
  end
  if type(saved.showSelf) == "boolean" then
    tier.showSelf = saved.showSelf
  end
  return tier
end

-- Loads the party choices from store, dropping malformed entries.
function savedparty.load(store)
  local saved = store.get("party")
  if type(saved) ~= "table" then
    saved = {}
  end
  local tiers = {}
  for id, default in pairs(party.TIER_DEFAULTS) do
    tiers[id] = readTier(type(saved.tiers) == "table" and saved.tiers[id], default)
  end
  local grid = {}
  for field, choices in pairs(savedparty.GRID_CHOICES) do
    local value = type(saved.grid) == "table" and saved.grid[field]
    grid[field] = util.indexOf(choices, value) and value or choices[1]
  end
  local sidebar = { on = saved.sidebar ~= false, collapsed = saved.collapsed == true }
  for _, key in ipairs(savedparty.NAME_KEYS) do
    local old = store.get(key)
    if type(old) == "table" and next(old) ~= nil then
      store.set(key, {})
    end
  end

  local function saveParty()
    store.set("party", {
      tiers = tiers,
      grid = grid,
      sidebar = sidebar.on,
      collapsed = sidebar.collapsed,
    })
  end

  local s = {}

  -- { [tier id] = { w, h, columns, rows, showSelf } } for every src/party tier.
  function s.partyTiers()
    return tiers
  end

  -- Sets a tier's w, h, columns, rows or showSelf. The caller keeps numbers inside TIER_RANGES.
  function s.setPartyTier(id, field, value)
    tiers[id][field] = value
    saveParty()
  end

  -- { fill, growX, growY } as src/party's GRID_DEFAULTS.
  function s.partyGrid()
    return grid
  end

  -- Sets fill, growX or growY to one of its GRID_CHOICES.
  function s.setPartyGrid(field, value)
    grid[field] = value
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

  -- Puts every tier's cell size and limits, the grid's fill and growth and the sidebar back to their defaults.
  function s.resetPartyLayout()
    for id, default in pairs(party.TIER_DEFAULTS) do
      for field, value in pairs(default) do
        tiers[id][field] = value
      end
    end
    for field, choices in pairs(savedparty.GRID_CHOICES) do
      grid[field] = choices[1]
    end
    sidebar.on, sidebar.collapsed = true, false
    saveParty()
  end

  return s
end

return savedparty
