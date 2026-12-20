-- The profiles a player can start from. Endgame is the defaults with the upkeep potions, aura and familiar kept up,
-- Leveling adds the combat potions a player levels with, and Skilling hides the combat HUD and keeps up skilling
-- boosts with or without a target. A new install gets all three with Endgame in use, and the Manage profiles page
-- adds a profile from any of them. Pure: reads and writes go through a store with get(key), set(key, table) and
-- delete(key), so specs use a fake.
local auralists = require("src/auralists")
local bardefs = require("src/bardefs")
local savedappearance = require("src/savedappearance")
local savedauras = require("src/savedauras")
local savedbars = require("src/savedbars")
local savedgroups = require("src/savedgroups")
local savedupgrade = require("src/savedupgrade")
local showrules = require("src/showrules")

local templates = {}

-- The src/families ids each template keeps up.
local ENDGAME = { "overload", "prayerRenewal", "weaponPoison", "antifire", "antisanguine", "antipoison", "aura" }
ENDGAME[#ENDGAME + 1] = "familiar"
local LEVELING = { table.unpack(ENDGAME) }
for _, familyID in ipairs({ "attack", "strength", "defence", "ranged", "magic", "necromancy", "combat" }) do
  LEVELING[#LEVELING + 1] = familyID
end
local SKILLING = { "porter", "aura", "juju", "perfectPlus", "familiar" }
-- The resource bars Skilling keeps on.
local SKILLING_BARS = { familiarLife = true, familiarPoints = true }

-- Skilling: every cooldown bar shown never, every resource bar off but the familiar's, no target frame and no
-- debuff tracked, keeping up its families with no target too.
local function skilling(s)
  for _, name in ipairs(s.groupNames()) do
    s.setGroup(name, "rule", showrules.with(s.group(name).rule, "show", "never"))
  end
  for _, def in ipairs(bardefs.BARS) do
    if not SKILLING_BARS[def.name] then
      s.setBar(def.name, "on", false)
    end
  end
  s.setAppearance("targetFrame", false)
  for kind, list in pairs({ target = auralists.TARGET_DEFAULTS, player = auralists.PLAYER_DEFAULTS }) do
    for _, sprite in ipairs(list) do
      s.setTracked(kind, sprite, false)
    end
  end
  s.setMissingBuffs(SKILLING, true)
end

-- Each template as { name, build(s) }, where build makes its changes from the defaults through the saved parts'
-- setters.
templates.LIST = {
  {
    name = "Endgame",
    build = function(s)
      s.setMissingBuffs(ENDGAME, false)
    end,
  },
  {
    name = "Leveling",
    build = function(s)
      s.setMissingBuffs(LEVELING, false)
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

return templates
