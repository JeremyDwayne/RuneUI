-- The profiles a player can start from: Essentials, Leveling and Endgame, each showing more of the HUD than the one
-- before, and Skilling, which hides the combat HUD and reminds of a familiar. The guided setup starts from one, and the
-- Manage profiles page adds a profile from any of them. A new install starts on Leveling until the setup is saved.
-- Pure: reads and writes go through a store with get(key), set(key, table) and delete(key).
local alerts = require("src/settings/alerts")
local aurarows = require("src/data/aurarows")
local buffmatch = require("src/track/buffmatch")
local ids = require("src/data/ids")
local modules = require("src/data/modules")
local presets = require("src/data/presets")
local profiles = require("src/settings/profiles")
local savedappearance = require("src/settings/savedappearance")
local savedauras = require("src/settings/savedauras")
local savedbars = require("src/settings/savedbars")
local savedgroups = require("src/settings/savedgroups")
local savedlayout = require("src/settings/savedlayout")
local savedparty = require("src/settings/savedparty")
local savedupgrade = require("src/settings/savedupgrade")
local showrules = require("src/track/showrules")
local spirits = require("src/data/spirits")
local tileborder = require("src/settings/tileborder")

local templates = {}

-- The src/data/families ids kept up, whose tiles show while missing. The other potions only show while they run.
local COMBAT_KEPT = { "overload" }
local SKILLING_KEPT = { "familiar" }
-- The src/data/modules Skilling turns off.
local SKILLING_OFF =
  { "playerFrame", "targetFrame", "cooldownBars", "resourceBars", "castBar", "playerDebuffs", "targetDebuffs" }

-- The Buffs page's lists a template starts with, each { sprite, row }: buffs on you as sprites, or minus item ids for
-- buffs the buff bar shows as an item, by the row src/settings/savedauras files them in, in the order the rows show
-- them. A buff not listed still joins a row by its time when first seen. A name the client lacks resolves to nil and
-- is left out.
local LISTED = {}
local item = ids.item
local function entry(sprite, row)
  if sprite ~= nil then
    LISTED[#LISTED + 1] = { sprite = sprite, row = row }
  end
end
local ELDER_OVERLOAD = item(id.Obj._6DOSECOMBOELDEROVERLOAD)
-- Gear and ability effects no cooldown icon shows.
entry(item(id.Obj.NECRO_RASIAL_ARMGUARD_T95), "combat") -- Death Essence
entry(item(id.Obj.EGWD_BIK_CRITICAL_ARROW_5), "combat") -- Deathspore's free cast
entry(item(id.Obj.EGWD_JAS_BOSS_MAGIC_WEAPON_NEW), "combat")
entry(id.Sprite.BUFF_ICON_ANCIENT_MAGICKS_EXSANGUINATE, "combat") -- Blood Tithe
entry(id.Sprite.BUFF_ICON_ANCIENT_MAGICKS_INCITE_FEAR, "combat")
entry(id.Sprite.COMBAT_ABILITY_ICON_DEFENCE_STOP_ATTACK, "combat") -- Cease
entry(id.Sprite.BUFF_ICON_BALANCE_BY_FORCE, "combat")
entry(id.Sprite.BUFF_ICON_NECROMANCY_NECRO_RASIAL_ARMGUARD_T95_INACTIVE, "combat") -- Death Spark
entry(id.Sprite.BUFF_ICON_COMBAT_ADRENALINE_CRIT, "combat")
-- Potions, aspects and spells kept up through a fight.
entry(ELDER_OVERLOAD, "upkeep")
entry(item(id.Obj._6DOSECOMBOSUPREMEOVERLOAD), "upkeep")
entry(id.Sprite.COMBAT_ICON_BUFF_0, "upkeep") -- Overloaded
entry(id.Sprite.BUFF_ICON_ANTI_DRAGONFIRE, "upkeep")
entry(id.Sprite.BUFF_ICON_WEAPON_POISON, "upkeep")
entry(item(id.Obj._4DOSEANTISANGUINE), "upkeep")
entry(id.Sprite.BUFF_ICON_NECROMANCY_BONE_SHIELD, "upkeep")
entry(id.Sprite.BUFF_ICON_NECROMANCY_DARKNESS, "upkeep")
entry(id.Sprite.BUFF_ICON_SPELL_STANDARD_COMBAT_TEMPORAL_ANOMALY, "upkeep")
entry(id.Sprite.BUFF_ICON_ANCIENT_MAGICKS_VAMPYRISM, "upkeep")
entry(id.Sprite.BUFF_ICON_SPELL_STANDARD_COMBAT_PENANCE, "upkeep")
-- Off-hand books while they are switched on.
entry(item(id.Obj.NATURE_BOSS_PRAYER_RESTORE_BOOK), "upkeep")
entry(item(id.Obj.EGWD_WEN_BOOK), "upkeep")
entry(item(id.Obj.ELIDINIS_BOSS_ELIDINIS_BOOK), "upkeep")
entry(item(id.Obj.RAID_REBIRTH1_AMASCUT_BOOK), "upkeep")
entry(item(id.Obj.EGWD_FUL_BOOK), "upkeep")
entry(item(id.Obj.EGWD_BIK_BOOK), "upkeep")
entry(item(id.Obj.EGWD_JAS_BOOK), "upkeep")
-- What an overload or a cooldown icon shows as well.
entry(id.Sprite.COMBATV2_PRAYER_RESTORE_ICON, "hidden")
entry(id.Sprite.BUFF_ICON_ANTI_POISON, "hidden")
entry(id.Sprite.COMBAT_ICON_BUFF_2, "hidden") -- Familiar summoned
entry(spirits.ARMY, "hidden")
for _, spirit in ipairs(spirits.LIST) do
  entry(spirit.buff, "hidden")
end
-- Stacks a resource bar or the ammo elements show.
entry(id.Sprite.BUFF_ICON_MELEE_BLOODLUST, "hidden")
entry(id.Sprite.BUFF_ICON_MELEE_BLOODLUST_INACTIVE, "hidden")
entry(id.Sprite.BUFF_ICON_NECROMANCY_NECROSIS, "hidden")
entry(id.Sprite.BUFF_ICON_NECROMANCY_RESIDUAL_SOUL, "hidden")
entry(id.Sprite.BUFF_ICON_EGW_GUTHIX_RUNE_H, "hidden") -- Perfect Equilibrium
entry(id.Sprite.BUFF_ICON_EGW_GUTHIX_RUNE_H_GREY, "hidden")
entry(item(id.Obj.EGWD_BIK_CRITICAL_ARROW), "hidden")
entry(item(id.Obj.DINARROW_FUL), "hidden")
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
  "NECROMANCY_INVOKE_DEATH",
  "NECROMANCY_THREADS_OF_FATE",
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

-- Files each listed buff in its row, or with rows in the row it names, else hidden.
local function fillAuras(s, rows)
  for _, listed in ipairs(LISTED) do
    s.setAuraCategory(listed.sprite, rows and (rows[tostring(listed.sprite)] or "hidden") or listed.row)
  end
end

-- Skilling: the unit frames, cooldown, resource and cast bars and debuff rows off, keeping up its families with no
-- target too.
local function skilling(s)
  for _, id in ipairs(SKILLING_OFF) do
    modules.set(s, id, false)
  end
  s.setMissingBuffs(SKILLING_KEPT)
  fillAuras(s, SKILLING_ROWS)
end

-- The icon backgrounds a template gives buffs and debuffs, and the cooldown icons in ON_DARK, whose art is light.
local GREY, DARK = 0x3a3a3a, 0x1a1a1a
local ON_DARK = {
  ids.AMMO_KEY,
  "ITEM_VULNERABILITY_BOMB",
  "NECROMANCY_INVOKE_DEATH",
  "NECROMANCY_SPLIT_SOUL",
  "NECROMANCY_THREADS_OF_FATE",
}
local BLACK_LINE = tileborder.HUD.square

-- What every template for combat has: every buff filed and in order, and prayer on the player frame.
local function combat(s)
  s.trackArmy()
  fillAuras(s)
  local order = {}
  for _, listed in ipairs(LISTED) do
    order[#order + 1] = listed.row ~= "hidden" and listed.sprite or nil
  end
  s.setOrder("buffs", order)
  for _, row in ipairs(aurarows) do
    s.setAuraTimer(row.name, "background", GREY)
  end
  s.setAuraTimer("upkeepBuffs", "border", BLACK_LINE)
  if ELDER_OVERLOAD ~= nil then
    s.setAuraIcon(ELDER_OVERLOAD, "background", GREY)
    s.setAuraIcon(ELDER_OVERLOAD, "text", "OVL")
    s.setAuraIconLabel(ELDER_OVERLOAD, "Name", { on = true })
  end
  s.setElementLabel("playerPrayer", "on", true)
end

-- Endgame: everything, with the damage meter and a tile while no overload runs.
local function endgame(s)
  combat(s)
  s.setMissingBuffs(COMBAT_KEPT)
  s.setAppearance("meter", true)
end

-- Leveling: Endgame without what a new character has no use for yet.
local function leveling(s)
  combat(s)
  modules.set(s, "nameplates", false)
  modules.set(s, "enemyNames", false)
end

-- Essentials: Leveling with only the unit frames, the main resource bars, the Major and Rotation bars and the target's
-- debuffs, which leaves the game its own buff bars and group window.
local ESSENTIALS_OFF = { "party", "buffRows", "playerDebuffs", "missingBuffs" }
local ESSENTIALS_BARS_OFF = { "familiarLife", "familiarPoints" }
-- The Utility, Defensives and Conjures cooldown bars.
local ESSENTIALS_GROUPS_OFF = { "utility", "custom1", "custom2" }
local function essentials(s)
  leveling(s)
  for _, id in ipairs(ESSENTIALS_OFF) do
    modules.set(s, id, false)
  end
  for _, name in ipairs(ESSENTIALS_BARS_OFF) do
    s.setBar(name, "on", false)
  end
  for _, name in ipairs(ESSENTIALS_GROUPS_OFF) do
    s.setGroup(name, "rule", showrules.with(s.group(name).rule, "show", "never"))
  end
end

-- The look every template starts with: Verdana for the HUD, which its bars, party frames and labels follow, and for
-- names over heads, unit frames as tall as the rotation's icons and smaller combat buff icons.
local FRAME = { w = 220, h = 40 }
local LOOK = { font = "verdana", plateFont = "verdana", combatBuffsIcon = 32 }
LOOK.playerWidth, LOOK.playerHeight, LOOK.targetWidth, LOOK.targetHeight = FRAME.w, FRAME.h, FRAME.w, FRAME.h

-- The Defensives buff group's icon size.
local DEFENSIVES_SIZE = 36

-- The cooldown bars of every template: a black line round each icon, ON_DARK's backgrounds, and a flash with no border
-- as what an icon shows runs out.
local function cooldownBars(s)
  s.setTileColour("border", BLACK_LINE)
  for _, name in ipairs(s.groupNames()) do
    s.setGroupTimer(name, "alertBorder", alerts.OFF.alertBorder)
  end
  for _, key in ipairs(ON_DARK) do
    s.setTileIcon(key, "background", DARK)
  end
end

-- How far the player and target frames sit from Rotation and Defensives from Utility, by element, and where the damage
-- meter sits, right of the target frame, in a window wide enough to show it all there.
local GAPS = { player = 2, target = 2, custom1 = 2 }
local METER = { x = 729, y = -476, anchorX = 0.5, anchorY = 1 }

-- Moves what every template has away from its default place, by GAPS and METER, for a game window windowWidth wide, or
-- nil when unknown. Reset positions puts it there again.
function templates.place(s, windowWidth)
  for name, gap in pairs(GAPS) do
    local anchor = {}
    for field, value in pairs(s.anchors()[name]) do
      anchor[field] = value
    end
    anchor.gap = gap
    s.setAnchor(name, anchor)
  end
  if windowWidth == nil or METER.x + s.appearance().meterWidth <= windowWidth // 2 then
    s.setPosition("meter", METER)
  end
end

-- What every template starts from before its own changes: LOOK, the cooldown bars, the familiar's bars shaded as the
-- HUD's with its special move points green, the debuffs on the player and the target as timer bars as wide as their
-- frames, every party size showing the player's own cell, and a Defensives buff group of the defensive abilities'
-- buffs. The first buff group's place in src/settings/savedlayout is over the combat buffs.
local function base(s)
  for field, value in pairs(LOOK) do
    s.setAppearance(field, value)
  end
  cooldownBars(s)
  s.setBar("familiarLife", "texture", "hud")
  s.setBar("familiarPoints", "texture", "hud")
  s.setBar("familiarPoints", "colour", "green")
  for _, row in ipairs({ "playerDebuffs", "targetDebuffs" }) do
    s.setAuraTimer(row, "show", "bars")
    s.setAuraTimer(row, "width", FRAME.w)
  end
  for id in pairs(s.partyTiers()) do
    s.setPartyTier(id, "showSelf", true)
  end
  local name = s.addBuffGroup()
  s.renameBuffGroup(name, "Defensives")
  s.setBuffGroupSize(name, DEFENSIVES_SIZE)
  for _, key in ipairs(presets.DAMAGE_REDUCTION) do
    s.setInBuffGroup(name, key, true)
  end
end

-- Each template as { name, about, build(s) }: about is what the guided setup says of it, and build makes its changes
-- from the base through the saved parts' setters.
templates.LIST = {
  {
    name = "Essentials",
    about = "Your frame, your target, adrenaline and your main abilities",
    build = essentials,
  },
  {
    name = "Leveling",
    about = "Adds buffs, debuffs, defensives, movement and party frames",
    build = leveling,
  },
  {
    name = "Endgame",
    about = "Adds a damage meter, names over heads and an overload reminder",
    build = endgame,
  },
  {
    name = "Skilling",
    about = "Names over heads and a familiar reminder, with no combat parts",
    build = skilling,
  },
}

-- The template called name.
function templates.named(name)
  for _, template in ipairs(templates.LIST) do
    if template.name == name then
      return template
    end
  end
end

-- The template a new character starts from.
templates.START = templates.named("Leveling")

-- What a profile started from template saves in a game window windowWidth wide, or nil when unknown: a store holding
-- it, and its table of values by key.
function templates.made(template, windowWidth)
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
  for _, part in ipairs({ savedgroups, savedbars, savedappearance, savedauras, savedparty, savedlayout }) do
    for name, fn in pairs(part.load(memory)) do
      s[name] = fn
    end
  end
  base(s)
  templates.place(s, windowWidth)
  template.build(s)
  return memory, data
end

-- Writes template's settings, as templates.made has them, to store, a profile's src/settings/profiles store, marked as
-- needing no upgrade so it keeps the current default sizes.
function templates.write(store, template, windowWidth)
  local _, data = templates.made(template, windowWidth)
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

-- On a new install, names the first profile after templates.START and writes it there, for a game window windowWidth
-- wide. Returns whether it did. An install that has run before keeps its profiles as they are.
function templates.install(store, windowWidth)
  if not fresh(store) then
    return false
  end
  local list = profiles.load(store)
  list.countCharacters()
  list.rename(profiles.DEFAULT, templates.START.name)
  templates.write(list.store(profiles.DEFAULT), templates.START, windowWidth)
  return true
end

return templates
