-- The profiles a player can start from: Endgame, Leveling and Essentials, each showing less of the HUD than the one
-- before, and Skilling, which hides the combat HUD and reminds of a familiar. The guided setup starts from one, and the
-- Profiles page adds a profile from any of them. A new install starts on Leveling until the setup is saved.
-- Pure: reads and writes go through a store with get(key), set(key, table) and delete(key).
local alerts = require("src/settings/alerts")
local buffhomes = require("src/data/buffhomes")
local buffmatch = require("src/track/buffmatch")
local buffrows = require("src/data/buffrows")
local ids = require("src/data/ids")
local labels = require("src/settings/labels")
local modules = require("src/data/modules")
local presets = require("src/data/presets")
local profiles = require("src/settings/profiles")
local savedammo = require("src/settings/savedammo")
local savedappearance = require("src/settings/savedappearance")
local savedbuffs = require("src/settings/savedbuffs")
local savedcooldownbars = require("src/settings/savedcooldownbars")
local savedlayout = require("src/settings/savedlayout")
local savedparty = require("src/settings/savedparty")
local savedresourcebars = require("src/settings/savedresourcebars")
local savedscale = require("src/settings/savedscale")
local savedupgrade = require("src/settings/savedupgrade")
local tileborder = require("src/settings/tileborder")
local util = require("src/lib/util")

local templates = {}

-- The src/data/families ids kept up, whose tiles show while missing. The other potions only show while they run.
local COMBAT_KEPT = { "overload" }
local SKILLING_KEPT = { "familiar" }
-- The src/data/modules switches Skilling turns off.
local SKILLING_OFF = { "unitFrames", "cooldownBars", "resourceBars", "playerDebuffs", "targetDebuffs", "targetPlate" }

-- The abilities on the templates' cooldown bars whose buff the buff bar shows, which their icons show in its place,
-- and the defensive abilities, which the Defensives buff row shows, by cooldown key: hidden from the rows.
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
-- What stands for a familiar, which Skilling reminds of.
local FAMILIAR = id.Sprite.COMBAT_ICON_BUFF_2
local ELDER_OVERLOAD = ids.item(id.Obj._6DOSECOMBOELDEROVERLOAD)

-- Files every buff of src/data/buffhomes in the row that rowOf(buff) gives, in their order there, and hides those of
-- SHOWN_ELSEWHERE.
local function fileBuffs(s, rowOf)
  local order = {}
  for _, buff in ipairs(buffhomes.LIST) do
    local row = rowOf(buff)
    s.setBuffCategory(buff.sprite, row)
    if row ~= "hidden" then
      order[#order + 1] = buff.sprite
    end
  end
  s.setOrder("buffs", order)
  for _, key in ipairs(SHOWN_ELSEWHERE) do
    local info = presets.INFO[key]
    for _, sprite in ipairs(buffmatch.sprites(key, info.icon, info.forms)) do
      s.setBuffCategory(sprite, "hidden")
    end
  end
end

-- Skilling: the unit frames, cooldown, resource and cast bars and debuff rows off, keeping up its families with no
-- target too.
local function skilling(s)
  for _, id in ipairs(SKILLING_OFF) do
    modules.set(s, id, false)
  end
  s.setKeptFamilies(SKILLING_KEPT)
  fileBuffs(s, function(buff)
    return buff.sprite == FAMILIAR and "upkeep" or "hidden"
  end)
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

-- What every template for combat has: every buff in the row that rowOf(buff) gives, new skilling and event buffs
-- hidden, and prayer on the player frame.
local function combat(s, rowOf)
  s.trackArmy()
  s.setOtherBuffs(false)
  fileBuffs(s, rowOf)
  for _, row in ipairs(buffrows) do
    s.setBuffTimer(row.name, "background", GREY)
  end
  s.setBuffTimer("upkeepBuffs", "border", BLACK_LINE)
  if ELDER_OVERLOAD ~= nil then
    s.setBuffIcon(ELDER_OVERLOAD, "background", GREY)
    s.setBuffIcon(ELDER_OVERLOAD, "text", "OVL")
    -- Small and low, clear of the time in the middle.
    s.setBuffIconLabel(ELDER_OVERLOAD, "Name", { on = true, size = labels.SIZE.min, y = 1 })
  end
  s.setElementLabel("playerPrayer", "on", true)
end

-- Endgame: everything, with the damage meter and a tile while no overload runs, whose boosts it hides.
local function endgame(s)
  combat(s, function(buff)
    return buff.boost and "hidden" or buff.row
  end)
  s.setKeptFamilies(COMBAT_KEPT)
  s.setAppearance("meter", true)
end

-- Leveling: Endgame without what a new character has no use for yet, and with the potions for one stat.
local function leveling(s)
  combat(s, function(buff)
    return buff.row
  end)
  modules.set(s, "nameplates", false)
  modules.set(s, "enemyNames", false)
end

-- Essentials: Leveling with only the unit frames, the main resource bars, the Major and Rotation bars and the target's
-- debuffs, which leaves the game its own buff bars and group window.
local ESSENTIALS_OFF = { "party", "combatBuffs", "upkeepBuffs", "playerDebuffs" }
local ESSENTIALS_RESOURCE_BARS_OFF = { "familiarLife", "familiarPoints" }
-- The Utility, Defensives and Conjures cooldown bars.
local ESSENTIALS_COOLDOWN_BARS_OFF = { "utility", "custom1", "custom2" }
local function essentials(s)
  leveling(s)
  for _, id in ipairs(ESSENTIALS_OFF) do
    modules.set(s, id, false)
  end
  for _, name in ipairs(ESSENTIALS_RESOURCE_BARS_OFF) do
    s.setResourceBar(name, "on", false)
  end
  for _, name in ipairs(ESSENTIALS_COOLDOWN_BARS_OFF) do
    s.setCooldownBar(name, "on", false)
  end
  for _, name in ipairs(s.addedBuffRowNames()) do
    s.setBuffRow(name, "on", false)
  end
end

-- The look every template starts with: Verdana for the HUD, which its bars, party frames and labels follow, and for
-- names over heads, unit frames as tall as the rotation's icons and smaller combat buff icons.
local FRAME = { w = 220, h = 40 }
local LOOK = { font = "verdana", combatBuffsIcon = 32 }
LOOK.targetPlateFont, LOOK.playerPlateFont, LOOK.enemyPlateFont = "verdana", "verdana", "verdana"
LOOK.playerWidth, LOOK.playerHeight, LOOK.targetWidth, LOOK.targetHeight = FRAME.w, FRAME.h, FRAME.w, FRAME.h

-- The Defensives buff row's icon size.
local DEFENSIVES_SIZE = 36

-- The cooldown bars and ammo icon of every template: a black line round each icon, ON_DARK's backgrounds, and a flash
-- with no border as what an icon shows runs out.
local function cooldownBars(s)
  for _, name in ipairs(s.cooldownBarNames()) do
    s.setCooldownBar(name, "border", BLACK_LINE)
    s.setCooldownBarTimer(name, "alertBorder", alerts.OFF.alertBorder)
  end
  s.setAmmo("icon", "border", BLACK_LINE)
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
    local anchor = util.copy(s.anchors()[name])
    anchor.gap = gap
    s.setAnchor(name, anchor)
  end
  if windowWidth == nil or METER.x + s.appearance().meterWidth <= windowWidth / 2 then
    s.setPosition("meter", METER)
  end
end

-- What every template starts from before its own changes: LOOK, the cooldown bars, the familiar's bars shaded as the
-- HUD's with its special move points green, the debuffs on the player and the target as timer bars as wide as their
-- frames, every party size showing the player's own cell, and a Defensives buff row of the defensive abilities'
-- buffs. The first added row's place in src/settings/savedlayout is over the combat buffs.
local function base(s)
  for field, value in pairs(LOOK) do
    s.setAppearance(field, value)
  end
  cooldownBars(s)
  s.setResourceBar("familiarLife", "texture", "hud")
  s.setResourceBar("familiarPoints", "texture", "hud")
  s.setResourceBar("familiarPoints", "colour", "green")
  for _, row in ipairs({ "playerDebuffs", "targetDebuffs" }) do
    s.setBuffTimer(row, "show", "bars")
    s.setBuffTimer(row, "width", FRAME.w)
  end
  for id in pairs(s.partyTiers()) do
    s.setPartyTier(id, "showSelf", true)
  end
  local name = s.addBuffRow()
  s.setBuffRow(name, "title", "Defensives")
  s.setBuffRow(name, "size", DEFENSIVES_SIZE)
  for _, key in ipairs(presets.DAMAGE_REDUCTION) do
    s.setInBuffRow(name, key, true)
  end
end

-- Each template as { name, about, build(s) }: about is what the guided setup says of it, and build makes its changes
-- from the base through the saved parts' setters.
templates.LIST = {
  {
    name = "Endgame",
    about = "Leveling plus damage meter, nameplates and overload reminder",
    build = endgame,
  },
  {
    name = "Leveling",
    about = "Essentials plus buffs, debuffs, defensives, movement and party",
    build = leveling,
  },
  {
    name = "Essentials",
    about = "Your frame, your target, adrenaline and your main abilities",
    build = essentials,
  },
  {
    name = "Skilling",
    about = "Nameplates and a familiar reminder, with no combat parts",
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

-- What a profile started from template saves in a game window windowHeight by windowWidth, in the HUD's units, or nil
-- when unknown: a store holding it, and its table of values by key.
function templates.made(template, windowHeight, windowWidth)
  local memory, data = profiles.memory()
  local s = {}
  local parts =
    { savedcooldownbars, savedresourcebars, savedappearance, savedbuffs, savedparty, savedlayout, savedammo }
  for _, part in ipairs(parts) do
    for name, fn in pairs(part.load(memory, windowHeight, windowWidth)) do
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
function templates.write(store, template, windowHeight, windowWidth)
  local _, data = templates.made(template, windowHeight, windowWidth)
  for key, value in pairs(data) do
    store.set(key, value)
  end
  savedupgrade.markCurrent(store)
end

-- On a new install, names the first profile after templates.START, writes it there and saves the HUD scale that fits
-- the game window, windowHeight by windowWidth. Returns whether it did. An install that has run before keeps its
-- profiles and its scale as they are.
function templates.install(store, windowHeight, windowWidth)
  -- A profile that ever loaded holds at least its upgrade mark.
  if store.get("profiles") ~= nil or profiles.used(store) then
    return false
  end
  local list = profiles.load(store)
  list.countCharacters()
  list.rename(profiles.DEFAULT, templates.START.name)
  templates.write(list.store(profiles.DEFAULT), templates.START, savedscale.start(store, windowHeight, windowWidth))
  return true
end

return templates
