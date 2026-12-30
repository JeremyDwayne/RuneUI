-- The name and icon learned for each ability from what the client shows, by key, under "known". Every profile shares
-- them. Pure: reads and writes go through a store with get(key) and set(key, table), so specs use a fake.
local ids = require("src/data/ids")
local presets = require("src/data/presets")
local util = require("src/lib/util")

local savedknown = {}

local KEY = "known"
local ESSENCE = presets.INFO[ids.ESSENCE_KEY]
-- The icons of the four combat styles' basic attacks.
local BASIC_ICONS = {}
for key, info in pairs(presets.INFO) do
  if ids.isBasicAttack(key) and info.icon ~= nil then
    BASIC_ICONS[info.icon] = true
  end
end

-- Whether what an earlier version learned for key is another's: a stored special's under the Essence of Finality's
-- name, as the amulet has its own key, a weapon special's, which took the shared special attack icon, and a basic
-- attack's saved for another ability, whose tile would show the basic attack's icon and keybind.
local function stale(key, info)
  return info.name == ESSENCE.name and key ~= ids.ESSENCE_KEY
    or ids.isWeapon(key)
    or BASIC_ICONS[info.icon] and not ids.isBasicAttack(key)
end

-- Loads what store holds, dropping malformed values.
function savedknown.load(store)
  local known = {}
  for key, info in pairs(util.tableOr(store.get(KEY))) do
    if type(key) == "string" and type(info) == "table" and not stale(key, info) then
      known[key] = {
        name = type(info.name) == "string" and util.plain(info.name) or nil,
        icon = type(info.icon) == "number" and util.whole(info.icon) or nil,
      }
    end
  end

  local s = {}
  -- The keys saved since the plugin loaded.
  local saved = {}

  -- { [key] = { name, icon } } for every ability whose struct has been seen.
  function s.known()
    return known
  end

  -- Keeps an ability's name and icon when either changed, and saves only the first change since the plugin loaded, as
  -- spells that share a cooldown take turns under one key.
  function s.learn(key, name, icon)
    local info = known[key]
    if info ~= nil and info.name == name and info.icon == icon then
      return
    end
    known[key] = { name = name, icon = icon }
    if not saved[key] then
      saved[key] = true
      store.set(KEY, known)
    end
  end

  return s
end

return savedknown
