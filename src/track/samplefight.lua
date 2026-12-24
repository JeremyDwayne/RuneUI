-- A fight that stands still, for the options' previews and for the whole HUD while the guided setup shows it. It only
-- stands in for what is drawn: the game is still read as ever, and nothing here is saved as seen. Pure.
local ammo = require("src/track/ammo")
local families = require("src/data/families")
local showrules = require("src/track/showrules")

local samplefight = {}

-- The combat style shown while the weapon in hand names none.
samplefight.STYLE = "melee"

-- What src/track/frames takes as reads of the player and of the target.
samplefight.PLAYER = {
  available = true,
  name = "Player",
  lifepoints = 12242,
  lifepointsLabel = "12,242/15,695",
  prayerValue = 640,
  prayerLabel = "64/99",
}
samplefight.TARGET = { target = 1, name = "Rasial", lifepointsLabel = "58,000", healthPercent = 58, bossMax = 100000 }

-- What frames.resources takes, with every bar holding something: adrenaline at 82%, 3 souls, 8 necrosis, 3 Death
-- Spark, 2 Soul Reave, 2 Bloodlust, 6 Primordial Ice, 5 bow stacks, 18 Essence Corruption, 7 Deathspore stacks, 7 s of
-- Icy Precision and a familiar short of full.
samplefight.RESOURCES = {
  adrenaline = 820,
  lantern = true,
  spenders = {
    COMBATV2_BUFF_NECROMANCY_RESIDUAL_SOUL_STACKS = 3,
    COMBATV2_BUFF_NECROMANCY_NECROSIS_STACKS = 8,
    COMBATV2_BUFF_NECRO_RASIAL_ARMGUARD_T95_PASSIVE_STACKS = 3,
    COMBATV2_BUFF_NECRO_DEVOURER_ARMGUARD_T95_PASSIVE_STACKS = 2,
    COMBATV2_BUFF_PRIMORDIAL_ICE_STACKS = 6,
    COMBATV2_BUFF_MAGIC_DEVOURER_T95_PASSIVE_STACKS = 18,
    COMBATV2_BUFF_MELEE_BLOODLUST_STACKS = 2,
    COMBATV2_BUFF_PERFECT_EQUILIBRIUM_STACKS = 5,
  },
  familiar = { life = 73, lifeMax = 100, points = 24 },
  wearing = { bow = true, sparks = true, reave = true, ice = true, corruption = true },
  ammo = {
    ammoStacks = { key = "ammoStacks", count = 7, max = 12, gold = 0, name = "Spore" },
    wenStacks = { key = "wenStacks", count = 8, max = 10, gold = 0, timer = "buff", text = "Icy 7s" },
  },
}
-- The same for the HUD, with only the stacks any weapon of a style builds, since a weapon's own bar counts as worn once
-- it shows.
samplefight.HUD_RESOURCES = {
  adrenaline = samplefight.RESOURCES.adrenaline,
  familiar = samplefight.RESOURCES.familiar,
  spenders = {
    COMBATV2_BUFF_NECROMANCY_RESIDUAL_SOUL_STACKS = 3,
    COMBATV2_BUFF_NECROMANCY_NECROSIS_STACKS = 8,
    COMBATV2_BUFF_MELEE_BLOODLUST_STACKS = 2,
  },
}

-- A global cooldown partway through, as src/elements/cooldowngroup takes it, its wipe held in place.
samplefight.GLOBAL = { start = 0, remaining = 0.7, length = 1.8, still = true }

-- A src/track/channel model two ticks from its end, by combat style.
samplefight.CASTS = {}
local CASTS = {
  necromancy = { name = "Finger of Death", icon = id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_FINGER_OF_DEATH },
  magic = { name = "Asphyxiate", icon = id.Sprite.AIF_ATTRIB_MAGIC_ICONS_1_6 },
  ranged = { name = "Rapid Fire", icon = id.Sprite.AIF_ATTRIB_RANGED_ICONS_1_7 },
  melee = { name = "Assault", icon = id.Sprite.AIF_ATTRIB_STRENGTH_ICONS_1_6 },
}
for i, style in ipairs(showrules.STYLES) do
  local cast = CASTS[style]
  cast.start, cast.style, cast.duration, cast.ticksLeft, cast.hits = i, style, 3.6, 2, { 0, 1.2, 2.4 }
  samplefight.CASTS[style] = cast
end

-- The entries of rows, each { sprite, label } as the game's buff bars give them, whose sprite the client has.
local function known(rows)
  local out = {}
  for _, row in ipairs(rows) do
    if row.sprite ~= nil then
      out[#out + 1] = row
    end
  end
  return out
end
-- What a src/track/auras tracker reads: Devotion, Anticipation, critical adrenaline, Prayer renewal and an antifire on
-- the player, who is bound and poisoned.
samplefight.AURAS = {
  buffs = known({
    { sprite = id.Sprite.AIF_ATTRIB_DEFENCE_ICONS_1_14, label = "8" },
    { sprite = id.Sprite.AIF_ATTRIB_DEFENCE_ICONS_1_0, label = "5" },
    { sprite = id.Sprite.BUFF_ICON_COMBAT_ADRENALINE_CRIT, label = "21" },
    { sprite = id.Sprite.COMBATV2_PRAYER_RESTORE_ICON, label = "4m" },
    { sprite = id.Sprite.BUFF_ICON_ANTI_DRAGONFIRE, label = "9m" },
  }),
  debuffs = known({
    { sprite = id.Sprite.AIF_MAGIC_STANDARD_ICONS_60, label = "6" },
    { sprite = id.Sprite.DEBUFF_ICON_POISONED, label = "" },
  }),
}
-- The target's debuffs, Vulnerability and Smoke Cloud, with the ticks left and in full of each.
samplefight.DEBUFFS, samplefight.DEBUFF_TIMERS = {}, {}
for _, debuff in
  ipairs(known({
    { sprite = id.Sprite.AIF_MAGIC_STANDARD_ICONS_63, left = 60, full = 100 },
    { sprite = id.Sprite.SPELL_ANCIENT_MAGICKS_ICON_SMOKE_CLOUD, left = 30, full = 200 },
  }))
do
  table.insert(samplefight.DEBUFFS, debuff.sprite)
  samplefight.DEBUFF_TIMERS[debuff.sprite] = { left = debuff.left, full = debuff.full }
end
-- The icon each buff family's missing tile shows, as if the player had used each.
samplefight.FAMILIES = {}
for _, family in ipairs(families.LIST) do
  samplefight.FAMILIES[family.id] = family.sprite
end

-- The seconds a cooling tile has left, in turn, and how many each has come back, which its bar shows filled.
local SECONDS = { 24, 8, 71 }
local BACK = 20

-- A tile model of the ability of model, a src/track/cooldowns one, for the ith icon of a bar: cooling for a sample time
-- where cools is true, else ready, every third under the global cooldown's wipe. Ammo in use stays as it is.
function samplefight.tile(model, i, cools)
  if model.key == ammo.KEY then
    return model
  end
  local left = cools and SECONDS[i // 3 % #SECONDS + 1] or nil
  return {
    key = model.key,
    name = model.name,
    initials = model.initials,
    icon = model.icon,
    item = model.item,
    short = model.short,
    keybind = model.keybind,
    ready = left == nil,
    passive = i % 3 ~= 2,
    remaining = left,
    cooldown = left and left + BACK,
  }
end

-- The tile models of a bar's abilities, every third cooling. locked(key) gives what the player still needs for an
-- ability, or nil: one that is locked shows as the game dims it, with a padlock.
function samplefight.tiles(models, locked)
  local tiles = {}
  for i, model in ipairs(models) do
    local away = locked(model.key) ~= nil
    local tile = samplefight.tile(model, i, i % 3 == 1 and not away)
    if away then
      tile.locked, tile.usable, tile.passive = true, false, true
    end
    tiles[i] = tile
  end
  return tiles
end

return samplefight
