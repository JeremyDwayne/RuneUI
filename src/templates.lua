-- The profiles a player can start from. Each starts from one base, the HUD in Verdana with 220 by 45 unit frames, every
-- party size showing the player's own cell and a Defensives buff group, and fills the Buffs page's lists. Endgame keeps
-- an overload up, Leveling adds the combat potions a player levels with, and Skilling hides the combat HUD and keeps
-- up skilling boosts. A new install gets all three
-- with Endgame in use, and the Manage profiles page adds a profile from any of them. Pure: reads and writes go through
-- a store with get(key), set(key, table) and delete(key), so specs use a fake.
local bardefs = require("src/bardefs")
local buffmatch = require("src/buffmatch")
local modules = require("src/modules")
local presets = require("src/presets")
local profiles = require("src/profiles")
local savedappearance = require("src/savedappearance")
local savedauras = require("src/savedauras")
local savedbars = require("src/savedbars")
local savedgroups = require("src/savedgroups")
local savedparty = require("src/savedparty")
local savedupgrade = require("src/savedupgrade")

local templates = {}

-- The src/families ids each template keeps up, whose tiles show while missing. The other potions only show while
-- they run.
local ENDGAME = { "overload" }
local LEVELING = { table.unpack(ENDGAME) }
for _, familyID in ipairs({ "attack", "strength", "defence", "ranged", "magic", "necromancy", "combat" }) do
  LEVELING[#LEVELING + 1] = familyID
end
local SKILLING = { "porter", "juju", "perfectPlus", "familiar" }
-- The src/modules Skilling turns off, and the resource bars it keeps on.
local SKILLING_OFF = { "playerFrame", "targetFrame", "cooldownBars", "playerDebuffs", "targetDebuffs" }
local SKILLING_BARS = { familiarLife = true, familiarPoints = true }

-- The Buffs page's lists a template starts with, each { sprite, row, gear }: buffs on you as sprites, or minus item
-- ids for buffs the buff bar shows as an item, by the row src/savedauras files them in. gear marks endgame gear and
-- its ammo, which Leveling leaves out. A buff not listed still joins a row by its time when first seen. A name the
-- client lacks resolves to nil and is left out.
local LISTED = {}
local function entry(sprite, row, gear)
  if sprite ~= nil then
    LISTED[#LISTED + 1] = { sprite = sprite, row = row, gear = gear }
  end
end
local function item(obj, row, gear)
  entry(obj and -obj, row, gear)
end
-- Gear and ability effects no cooldown icon shows.
entry(id.Sprite.BUFF_ICON_BALANCE_BY_FORCE, "combat", true)
entry(id.Sprite.BUFF_ICON_NECROMANCY_NECRO_RASIAL_ARMGUARD_T95_INACTIVE, "combat", true) -- Death Spark
item(id.Obj.EGWD_JAS_BOSS_MAGIC_WEAPON_NEW, "combat", true)
item(id.Obj.EGWD_BIK_CRITICAL_ARROW_5, "combat", true) -- Deathspore's free cast
entry(id.Sprite.BUFF_ICON_ANCIENT_MAGICKS_INCITE_FEAR, "combat")
entry(id.Sprite.BUFF_ICON_ANCIENT_MAGICKS_EXSANGUINATE, "combat") -- Blood Tithe
entry(id.Sprite.BUFF_ICON_COMBAT_ADRENALINE_CRIT, "combat")
entry(id.Sprite.COMBAT_ABILITY_ICON_DEFENCE_STOP_ATTACK, "combat") -- Cease
-- Potions and buffs kept up.
entry(id.Sprite.COMBAT_ICON_BUFF_0, "upkeep") -- Overloaded
item(id.Obj._6DOSECOMBOELDEROVERLOAD, "upkeep")
item(id.Obj._6DOSECOMBOSUPREMEOVERLOAD, "upkeep")
entry(id.Sprite.COMBATV2_PRAYER_RESTORE_ICON, "upkeep")
entry(id.Sprite.BUFF_ICON_ANTI_DRAGONFIRE, "upkeep")
entry(id.Sprite.BUFF_ICON_ANTI_POISON, "upkeep")
item(id.Obj._4DOSEANTISANGUINE, "upkeep")
entry(id.Sprite.BUFF_ICON_WEAPON_POISON, "upkeep")
entry(id.Sprite.BUFF_ICON_NECROMANCY_BONE_SHIELD, "upkeep")
entry(id.Sprite.COMBAT_ICON_BUFF_2, "upkeep") -- Familiar summoned
-- Aspects and spells kept up through a fight.
entry(id.Sprite.BUFF_ICON_NECROMANCY_DARKNESS, "upkeep")
entry(id.Sprite.BUFF_ICON_SPELL_STANDARD_COMBAT_PENANCE, "upkeep")
entry(id.Sprite.BUFF_ICON_ANCIENT_MAGICKS_VAMPYRISM, "upkeep")
entry(id.Sprite.BUFF_ICON_SPELL_STANDARD_COMBAT_TEMPORAL_ANOMALY, "upkeep")
-- Stacks a resource bar or the ammo elements show.
entry(id.Sprite.BUFF_ICON_MELEE_BLOODLUST, "hidden")
entry(id.Sprite.BUFF_ICON_MELEE_BLOODLUST_INACTIVE, "hidden")
entry(id.Sprite.BUFF_ICON_NECROMANCY_NECROSIS, "hidden")
entry(id.Sprite.BUFF_ICON_NECROMANCY_RESIDUAL_SOUL, "hidden")
entry(id.Sprite.BUFF_ICON_EGW_GUTHIX_RUNE_H, "hidden", true) -- Perfect Equilibrium
entry(id.Sprite.BUFF_ICON_EGW_GUTHIX_RUNE_H_GREY, "hidden", true)
item(id.Obj.EGWD_BIK_CRITICAL_ARROW, "hidden", true)
item(id.Obj.EGWD_WEN_BOOK, "hidden", true)
item(id.Obj.DINARROW_FUL, "hidden", true)
-- The abilities on the templates' cooldown bars whose buff the buff bar shows, which their icons show in its place,
-- and the defensive abilities, which the Defensives buff group shows, by cooldown key: hidden from the rows.
local SHOWN_ELSEWHERE = {
  "MAGIC_SUNSHINE",
  "MAGIC_SONIC_BOOM",
  "MAGIC_CHOKE",
  "RANGED_DEATHS_SWIFTNESS",
  "RANGED_IMBUE_SHADOWS",
  "RANGED_GALESHOT",
  "NECROMANCY_LIVING_DEATH",
  "NECROMANCY_SPLIT_SOUL",
  "STRENGTH_BERSERK",
  "ATTACK_METEOR_STRIKE",
  "STRENGTH_CHAOS_ROAR",
  "MELEE_DISMEMBER",
  table.unpack(presets.DAMAGE_REDUCTION),
}
for _, key in ipairs(SHOWN_ELSEWHERE) do
  local info = presets.INFO[key]
  for _, sprite in ipairs(buffmatch.sprites(key, info.icon, info.forms)) do
    entry(sprite, "hidden")
  end
end
-- The row Skilling keeps a listed buff in, all others hidden.
local SKILLING_ROWS = { [tostring(id.Sprite.COMBAT_ICON_BUFF_2)] = "upkeep" }

-- Files each listed buff in its row, leaving out gear unless withGear, or with rows, the row it names or hidden.
local function fillAuras(s, withGear, rows)
  for _, listed in ipairs(LISTED) do
    if withGear or not listed.gear then
      local row = rows and (rows[tostring(listed.sprite)] or "hidden") or listed.row
      s.setAuraCategory(listed.sprite, row)
    end
  end
end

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
  s.setMissingBuffs(SKILLING)
  fillAuras(s, true, SKILLING_ROWS)
end

-- The look every template starts with: Verdana for the HUD, which its bars, party frames and labels follow, and for
-- names over heads, unit frames as tall as the rotation's icons and smaller combat buff icons.
local LOOK = { font = "verdana", plateFont = "verdana", combatBuffsIcon = 32 }
LOOK.playerWidth, LOOK.playerHeight, LOOK.targetWidth, LOOK.targetHeight = 220, 45, 220, 45
-- The src/party tiers every template fills by columns, a duo's and a party's cells in one column.
local COLUMNS = { "duo", "party" }

-- The Defensives buff group's icon size.
local DEFENSIVES_SIZE = 36

-- What every template starts from before its own changes: LOOK, every party size showing the player's own cell with a
-- duo's and a party's in one column, and the Defensives buff group, the first, which src/savedlayout places over the
-- combat buffs, holding the defensive abilities' buffs by ability key. The global cooldown on adrenaline and the party
-- grid's place are the src/bardefs and src/savedlayout defaults, which a template keeps as it is marked current.
local function base(s)
  for field, value in pairs(LOOK) do
    s.setAppearance(field, value)
  end
  for id in pairs(s.partyTiers()) do
    s.setPartyTier(id, "showSelf", true)
  end
  for _, id in ipairs(COLUMNS) do
    s.setPartyTier(id, "fill", "columns")
  end
  local name = s.addBuffGroup()
  s.renameBuffGroup(name, "Defensives")
  s.setBuffGroupSize(name, DEFENSIVES_SIZE)
  for _, key in ipairs(presets.DAMAGE_REDUCTION) do
    s.setInBuffGroup(name, key, true)
  end
end

-- Each template as { name, build(s) }, where build makes its changes from the base through the saved parts' setters.
templates.LIST = {
  {
    name = "Endgame",
    build = function(s)
      s.setMissingBuffs(ENDGAME)
      fillAuras(s, true)
      -- Magic's Major bar holds seven with the special attacks.
      s.setGroup("major", "perRow", 7)
      for _, key in ipairs(presets.SPECIALS) do
        s.remove("utility", nil, key)
        for style in pairs(presets.STYLES) do
          s.add("major", style, key)
        end
      end
      for _, key in ipairs(presets.ENDGAME_UTILITY) do
        s.add("utility", nil, key)
      end
    end,
  },
  {
    name = "Leveling",
    build = function(s)
      s.setMissingBuffs(LEVELING)
      fillAuras(s, false)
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
  for _, part in ipairs({ savedgroups, savedbars, savedappearance, savedauras, savedparty }) do
    for name, fn in pairs(part.load(memory)) do
      s[name] = fn
    end
  end
  base(s)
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
