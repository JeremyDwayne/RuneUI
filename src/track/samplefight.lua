-- A fight that stands still, for the options' previews and for the whole HUD while the guided setup shows it. It only
-- stands in for what is drawn: the game is still read as ever, and nothing here is saved as seen. Pure.
local ammo = require("src/track/ammo")
local bossicons = require("src/data/bossicons")
local families = require("src/data/families")
local id = require("src/data/gameids")
local showrules = require("src/track/showrules")
local skilling = require("src/data/skilling")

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

-- What src/track/bossmodel takes as reads of the boss bar: Nex partway through, with three mages fallen
-- and the stones in her pillars.
samplefight.BOSS = {
  struct = 0,
  health = { value = 1040000, max = 2000000, colour = 0x0a9900 },
  secondary = { value = 0, max = 0 },
  shield = { value = 0, max = 0 },
  main = { name = "Nex", marks = { 0.8, 0.6, 0.4, 0.2 } },
  phase = "Phase: 3",
  enrage = "Enrage: 120%",
  bars = {},
  icons = {},
}
for _, mage in ipairs({ "Fumus", "Umbra", "Cruor" }) do
  for sprite, name in pairs(bossicons.MAGES) do
    if name == mage then
      table.insert(samplefight.BOSS.icons, { sprite = sprite })
    end
  end
end
if id.Sprite.EASTER2015_DISTRACTION_ZAROS_SYMBOL ~= nil then
  table.insert(samplefight.BOSS.icons, { sprite = id.Sprite.EASTER2015_DISTRACTION_ZAROS_SYMBOL, label = "12" })
end

-- What src/track/bossmodel takes as the read of the game's kill timer in that fight.
samplefight.BOSS_TIMER = { text = "01:24", rgb = 0xffffff }

-- What the stack bar of each ammo shows in turn, as src/track/ammo rows gives it: some stacks, all of them, the buff
-- they earn and, for the one with a cooldown, that.
samplefight.AMMO = {
  ammoStacks = {
    { key = "ammoStacks", count = 7, max = 12, gold = 0, name = "Spore" },
    { key = "ammoStacks", count = 12, max = 12, gold = 12, name = "Spore" },
    { key = "ammoStacks", count = 9, max = 12, gold = 0, timer = "buff", text = "Free cast 7s" },
    { key = "ammoStacks", count = 5, max = 12, gold = 0, timer = "cooldown", text = "Spore wait 12s" },
  },
  wenStacks = {
    { key = "wenStacks", count = 8, max = 10, gold = 0, name = "Wen" },
    { key = "wenStacks", count = 10, max = 10, gold = 10, name = "Wen" },
    { key = "wenStacks", count = 8, max = 10, gold = 0, timer = "buff", text = "Icy 7s" },
  },
}

-- What frames.resources takes, with every bar holding something: adrenaline at 82%, 3 souls, 8 necrosis, 3 Death
-- Spark, 2 Soul Reave, 2 Bloodlust, 6 Primordial Ice, 5 bow stacks, 18 Essence Corruption, 7 Deathspore stacks, 8 Wen
-- stacks and a familiar short of full.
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
  ammo = { ammoStacks = samplefight.AMMO.ammoStacks[1], wenStacks = samplefight.AMMO.wenStacks[1] },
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

-- A global cooldown partway through, as src/elements/cooldownbar takes it, its wipe held in place.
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

-- The buffs or debuffs of rows, each with its sprite, whose sprite the client has.
function samplefight.known(rows)
  local out = {}
  for _, row in ipairs(rows) do
    if row.sprite ~= nil then
      out[#out + 1] = row
    end
  end
  return out
end
-- What a src/track/bufftimes tracker reads: Devotion, Anticipation, critical adrenaline, Prayer renewal and an antifire
-- on the player, who is bound and poisoned. Porter charges and a sprite's focus, which only the Skilling template
-- shows, have no time, so a profile that has not filed them keeps them hidden.
samplefight.BUFF_READS = {
  buffs = samplefight.known({
    { sprite = id.Sprite.AIF_ATTRIB_DEFENCE_ICONS_1_14, label = "8" },
    { sprite = id.Sprite.AIF_ATTRIB_DEFENCE_ICONS_1_0, label = "5" },
    { sprite = id.Sprite.BUFF_ICON_COMBAT_ADRENALINE_CRIT, label = "21" },
    { sprite = id.Sprite.COMBATV2_PRAYER_RESTORE_ICON, label = "4m" },
    { sprite = id.Sprite.BUFF_ICON_ANTI_DRAGONFIRE, label = "9m" },
    { sprite = skilling.PORTER_ON, label = "1.2K" },
    { sprite = id.Sprite.SKILL_BUFF_ICON_ARCH_EXCAVATION_FOCUS, label = "47%" },
  }),
  debuffs = samplefight.known({
    { sprite = id.Sprite.AIF_MAGIC_STANDARD_ICONS_60, label = "6" },
    { sprite = id.Sprite.DEBUFF_ICON_POISONED, label = "" },
  }),
}
-- The target's debuffs, Vulnerability and Smoke Cloud, with the ticks left and in full of each.
samplefight.DEBUFFS, samplefight.DEBUFF_TIMERS = {}, {}
for _, debuff in
  ipairs(samplefight.known({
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

-- What the tile of an ability the player has yet to unlock shows, as the game dims it, with a padlock.
samplefight.LOCKED = { ready = true, passive = true, locked = true, usable = false }

-- A tile model of the ability of model, a src/track/cooldowns one, that shows state, the fields of such a model that
-- change through a fight. Ammo in use stays as it is.
function samplefight.tile(model, state)
  if model.key == ammo.KEY then
    return model
  end
  local tile = {
    key = model.key,
    name = model.name,
    initials = model.initials,
    icon = model.icon,
    item = model.item,
    short = model.short,
    keybind = model.keybind,
    offGlobal = model.offGlobal,
  }
  for field, value in pairs(state) do
    tile[field] = value
  end
  return tile
end

-- The tile models of a bar's abilities, every third cooling and every third under the global cooldown's wipe.
-- locked(key) gives what the player still needs for an ability, or nil.
function samplefight.tiles(models, locked)
  local tiles = {}
  for i, model in ipairs(models) do
    local state = { ready = true, passive = i % 3 ~= 2 }
    if locked(model.key) ~= nil then
      state = samplefight.LOCKED
    elseif i % 3 == 1 then
      local left = SECONDS[i // 3 % #SECONDS + 1]
      state = { ready = false, passive = true, remaining = left, cooldown = left + BACK }
    end
    tiles[i] = samplefight.tile(model, state)
  end
  return tiles
end

return samplefight
