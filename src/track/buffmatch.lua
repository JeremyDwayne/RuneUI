-- Finds an ability's or an item's running buff on the game's buff bar for its cooldown tile: under the sprites listed
-- here for its cooldown key, else under the tile's icon or one of the ability's forms' icons. Also names the debuff an
-- ability leaves on the target. Pure data and lookup.
local debuffs = require("src/data/debuffs")
local id = require("src/data/gameids")
local ids = require("src/data/ids")
local spirits = require("src/data/spirits")

local buffmatch = {}

local NONE = {}

-- The buff bar sprite of each ability whose buff shows under another than the tile's icon, by cooldown key.
local BY_KEY = {
  MAGIC_SUNSHINE = id.Sprite.COMBAT_ABILITY_ICON_MAGIC_SOLAR_CHARGE,
  -- Greater Death's Swiftness's tile shows its own icon, and its buff the base ability's.
  RANGED_DEATHS_SWIFTNESS = id.Sprite.COMBAT_ABILITY_ICON_RANGED_DEATHS_SWIFTNESS,
  -- Searing Winds counts the abilities left that Galeshot buffs.
  RANGED_GALESHOT = id.Sprite.BUFF_ICON_RANGED_SEARING_WINDS,
  RANGED_IMBUE_SHADOWS = id.Sprite.BUFF_ICON_RANGED_IMBUED_SHADOWS,
  -- Asphyxiate's Channelled Might, the critical hit buff its channel leaves.
  MAGIC_CHOKE = id.Sprite.BUFF_ICON_MAGIC_ASPHYXIATE,
  -- Tsunami's 30 s of magic critical hits giving 8% more adrenaline, which the ranged effect's icon shares.
  MAGIC_TSUNAMI = id.Sprite.BUFF_ICON_COMBAT_ADRENALINE_CRIT,
  NECROMANCY_SPLIT_SOUL = id.Sprite.BUFF_ICON_NECROMANCY_SPLIT_SOUL,
  WEAPON_BALANCE_BY_FORCE = id.Sprite.BUFF_ICON_BALANCE_BY_FORCE,
  WEAPON_SOULFIRE = id.Sprite.SWORLDS_ICON_02_COMBUSTION_72PX,
  -- Death Essence, which the buff bar shows as the guard itself.
  WEAPON_NECRO_RASIAL_ARMGUARD_T95 = ids.item(id.Obj.NECRO_RASIAL_ARMGUARD_T95),
  -- The Eldritch crossbow's buff shares the icon of the necromancy ability of the same name.
  WEAPON_SPLIT_SOUL = id.Sprite.BUFF_ICON_NECROMANCY_SPLIT_SOUL,
  NECROMANCY_INVOKE_DEATH = id.Sprite.BUFF_ICON_NECROMANCY_INVOKE_DEATH,
  NECROMANCY_DARKNESS = id.Sprite.BUFF_ICON_NECROMANCY_DARKNESS,
  NECROMANCY_THREADS_OF_FATE = id.Sprite.BUFF_ICON_NECROMANCY_THREADS_OF_FATE,
  NECROMANCY_INVOKE_LORD_OF_BONES = id.Sprite.BUFF_ICON_NECROMANCY_LORD_OF_BONES,
}
for _, spirit in ipairs(spirits.LIST) do
  BY_KEY[spirit.conjure] = spirit.buff
end
-- The potions whose buff shows under an icon of its own or that of one of their doses, by the start of the item's name,
-- which ends in one of KINDS. One with several effects goes by its overload.
local KINDS = { "", "_POTION", "_FLASK", "_SALVE" }
local OVERLOADED = id.Sprite.COMBAT_ICON_BUFF_0
local PRAYER_RENEWAL = id.Sprite.COMBATV2_PRAYER_RESTORE_ICON
local ANTIFIRE, ANTIPOISON = id.Sprite.BUFF_ICON_ANTI_DRAGONFIRE, id.Sprite.BUFF_ICON_ANTI_POISON
local ANTISANGUINE = ids.item(id.Obj._4DOSEANTISANGUINE)
for potion, buff in pairs({
  ELDER_OVERLOAD = ids.item(id.Obj._6DOSECOMBOELDEROVERLOAD),
  SUPREME_OVERLOAD = ids.item(id.Obj._6DOSECOMBOSUPREMEOVERLOAD),
  OVERLOAD = OVERLOADED,
  HOLY_OVERLOAD = OVERLOADED,
  SEARING_OVERLOAD = OVERLOADED,
  AGGROVERLOAD = OVERLOADED,
  HOLY_AGGROVERLOAD = OVERLOADED,
  ADRENALINE_RENEWAL = ids.item(id.Obj._4DOSE_POW_ADRENALINE),
  POWERBURST_OF_ACCELERATION = ids.item(id.Obj._4DOSE_POW_MOVEMENT),
  POWERBURST_OF_FEATS = ids.item(id.Obj._4DOSE_POW_SPECIAL_MOVES),
  POWERBURST_OF_VITALITY = ids.item(id.Obj._4DOSE_POW_DOUBLE_LIFEPOINTS),
  PRAYER_RENEWAL = PRAYER_RENEWAL,
  SUPER_PRAYER_RENEWAL = PRAYER_RENEWAL,
  SUMMONING_RENEWAL = ids.item(id.Obj._4DOSELORERENEW),
  ANTIFIRE = ANTIFIRE,
  SUPER_ANTIFIRE = ANTIFIRE,
  EXTENDED_SUPER_ANTIFIRE = ANTIFIRE,
  WYRMFIRE = ANTIFIRE,
  ANTIPOISON = ANTIPOISON,
  SUPER_ANTIPOISON = ANTIPOISON,
  ANTISANGUINE = ANTISANGUINE,
  SUPER_ANTISANGUINE = ANTISANGUINE,
  AGGRESSION = ids.item(id.Obj._3DOSEWILDERNESS_AGGRESSION_POTION),
  WEAPON_POISON = id.Sprite.BUFF_ICON_WEAPON_POISON,
}) do
  for _, kind in ipairs(KINDS) do
    BY_KEY[ids.ITEM_KEY .. potion .. kind] = buff
  end
end

-- The target debuff an ability can keep up, whose time left its tile shows and warns of, by cooldown key.
buffmatch.DEBUFFS = {}
for _, debuff in ipairs(debuffs) do
  if debuff.ability ~= nil then
    buffmatch.DEBUFFS[debuff.ability] = debuff.sprite
  end
end

-- Whether the tile of the ability under key, which shows icon, warns as what it keeps up runs out: a debuff on the
-- target, or the spirits.
function buffmatch.keepsUp(key, icon)
  return buffmatch.DEBUFFS[key] ~= nil or icon == spirits.ARMY
end

-- The first running buff buffs(sprite) gives for the ability with cooldown key: under its listed sprite, then icon,
-- then each of forms' icons, a list of { name, icon }. Returns nil when none runs.
function buffmatch.find(buffs, key, icon, forms)
  local buff = BY_KEY[key] and buffs(BY_KEY[key]) or icon and buffs(icon) or nil
  for _, form in ipairs(forms or NONE) do
    buff = buff or buffs(form.icon)
  end
  return buff
end

-- Every sprite find looks under for the ability with key, icon and forms, in that order, such as for hiding its buff
-- from the buff rows.
function buffmatch.sprites(key, icon, forms)
  local out = ids.list(BY_KEY[key], icon)
  for _, form in ipairs(forms or NONE) do
    out[#out + 1] = form.icon
  end
  return out
end

return buffmatch
