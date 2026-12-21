-- The profiles a player can start from. Endgame is the defaults with the upkeep potions, aura and familiar kept up and
-- a Defensives buff group, Leveling adds the combat potions a player levels with, and Skilling hides the combat HUD and
-- keeps up skilling boosts with or without a target. A new install gets all three with Endgame in use, and the Manage profiles page
-- adds a profile from any of them. Pure: reads and writes go through a store with get(key), set(key, table) and
-- delete(key), so specs use a fake.
local bardefs = require("src/bardefs")
local modules = require("src/modules")
local presets = require("src/presets")
local profiles = require("src/profiles")
local savedappearance = require("src/savedappearance")
local savedauras = require("src/savedauras")
local savedbars = require("src/savedbars")
local savedgroups = require("src/savedgroups")
local savedupgrade = require("src/savedupgrade")

local templates = {}

-- The src/families ids each template keeps up.
local ENDGAME = { "overload", "prayerRenewal", "weaponPoison", "antifire", "antisanguine", "antipoison", "aura" }
ENDGAME[#ENDGAME + 1] = "familiar"
local LEVELING = { table.unpack(ENDGAME) }
for _, familyID in ipairs({ "attack", "strength", "defence", "ranged", "magic", "necromancy", "combat" }) do
  LEVELING[#LEVELING + 1] = familyID
end
local SKILLING = { "porter", "aura", "juju", "perfectPlus", "familiar" }
-- The src/modules Skilling turns off, and the resource bars it keeps on.
local SKILLING_OFF = { "playerFrame", "targetFrame", "cooldownBars", "playerDebuffs", "targetDebuffs" }
local SKILLING_BARS = { familiarLife = true, familiarPoints = true }

-- Skilling: the unit frames, cooldown bars and debuff rows off, and every resource bar off but the familiar's, the
-- cast bar's own switch being the Cast bar module, keeping up its families with no target too.
local function skilling(s)
  for _, id in ipairs(SKILLING_OFF) do
    modules.set(s, id, false)
  end
  for _, def in ipairs(bardefs.BARS) do
    if not SKILLING_BARS[def.name] then
      s.setBar(def.name, "on", false)
    end
  end
  s.setMissingBuffs(SKILLING, true)
end

-- The Defensives buff group's icon size.
local DEFENSIVES_SIZE = 36

-- The Defensives buff group, the first, which src/savedlayout places over the combat buffs: the damage reduction
-- abilities' buffs, found by ability key.
local function defensives(s)
  local name = s.addBuffGroup()
  s.renameBuffGroup(name, "Defensives")
  s.setBuffGroupSize(name, DEFENSIVES_SIZE)
  for _, key in ipairs(presets.DAMAGE_REDUCTION) do
    s.setInBuffGroup(name, key, true)
  end
end

-- Each template as { name, build(s) }, where build makes its changes from the defaults through the saved parts'
-- setters.
templates.LIST = {
  {
    name = "Endgame",
    build = function(s)
      s.setMissingBuffs(ENDGAME, false)
      defensives(s)
    end,
  },
  {
    name = "Leveling",
    build = function(s)
      s.setMissingBuffs(LEVELING, false)
      defensives(s)
    end,
  },
  { name = "Skilling", build = skilling },
}

-- Writes template's settings to store, a profile's src/profiles store, marked as needing no upgrade so it keeps the
-- current default sizes.
function templates.write(store, template)
  local data = {}
  local memory = {
    get = function(key)
      return data[key]
    end,
    set = function(key, value)
      data[key] = value
    end,
    delete = function(key)
      data[key] = nil
    end,
  }
  local s = {}
  for _, part in ipairs({ savedgroups, savedbars, savedappearance, savedauras }) do
    for name, fn in pairs(part.load(memory)) do
      s[name] = fn
    end
  end
  template.build(s)
  for key, value in pairs(data) do
    store.set(key, value)
  end
  savedupgrade.markCurrent(store)
end

-- Whether store, the store every profile is kept in, holds nothing from RuneUI: no profile list and no setting of
-- the first profile, which a profile that ever loaded holds at least its upgrade mark in.
local function fresh(store)
  if store.get("profiles") ~= nil then
    return false
  end
  for _, key in ipairs(profiles.KEYS) do
    if store.get(key) ~= nil then
      return false
    end
  end
  return true
end

-- On a new install, names the first profile after the first template and writes it there, adds a profile for each
-- other template, and leaves the first in use. Returns whether it did. An install that has run before keeps its
-- profiles as they are.
function templates.install(store)
  if not fresh(store) then
    return false
  end
  local list = profiles.load(store)
  list.rename(profiles.DEFAULT, templates.LIST[1].name)
  templates.write(list.store(profiles.DEFAULT), templates.LIST[1])
  for i = 2, #templates.LIST do
    local template = templates.LIST[i]
    templates.write(list.store(list.add(template.name)), template)
  end
  return true
end

return templates
