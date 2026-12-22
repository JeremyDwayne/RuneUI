-- Finds an ability's running buff on the game's buff bar for its cooldown tile: under the sprites listed here for its
-- cooldown key, else under the tile's icon or one of the ability's forms' icons. Also names the debuff an ability
-- leaves on the target. Pure data and lookup.
local spirits = require("src/spirits")

local buffmatch = {}

local S = id.Sprite
local NONE = {}

-- The buff bar's icon for item obj, minus its id, or nil when the client lacks it.
local function item(obj)
  return obj and -obj
end

-- The buff bar sprites of the abilities whose buff shows under another sprite than the tile's icon, by cooldown key.
local BY_KEY = {
  MAGIC_SUNSHINE = { S.COMBAT_ABILITY_ICON_MAGIC_SOLAR_CHARGE },
  -- Greater Death's Swiftness's tile shows its own icon, and its buff the base ability's.
  RANGED_DEATHS_SWIFTNESS = { S.COMBAT_ABILITY_ICON_RANGED_DEATHS_SWIFTNESS },
  -- Searing Winds counts the abilities left that Galeshot buffs.
  RANGED_GALESHOT = { S.BUFF_ICON_RANGED_SEARING_WINDS },
  RANGED_IMBUE_SHADOWS = { S.BUFF_ICON_RANGED_IMBUED_SHADOWS },
  -- Asphyxiate's Channelled Might, the critical hit buff its channel leaves.
  MAGIC_CHOKE = { S.BUFF_ICON_MAGIC_ASPHYXIATE },
  -- Tsunami's 30 s of magic critical hits giving 8% more adrenaline, which the ranged effect's icon shares.
  MAGIC_TSUNAMI = { S.BUFF_ICON_COMBAT_ADRENALINE_CRIT },
  NECROMANCY_SPLIT_SOUL = { S.BUFF_ICON_NECROMANCY_SPLIT_SOUL },
  WEAPON_BALANCE_BY_FORCE = { S.BUFF_ICON_BALANCE_BY_FORCE },
  WEAPON_SOULFIRE = { S.SWORLDS_ICON_02_COMBUSTION_72PX },
  -- Death Essence, which the buff bar shows as the guard itself.
  WEAPON_NECRO_RASIAL_ARMGUARD_T95 = { item(id.Obj.NECRO_RASIAL_ARMGUARD_T95) },
  -- The Eldritch crossbow's buff shares the icon of the necromancy ability of the same name.
  WEAPON_SPLIT_SOUL = { S.BUFF_ICON_NECROMANCY_SPLIT_SOUL },
  NECROMANCY_INVOKE_DEATH = { S.BUFF_ICON_NECROMANCY_INVOKE_DEATH },
  NECROMANCY_DARKNESS = { S.BUFF_ICON_NECROMANCY_DARKNESS },
  NECROMANCY_THREADS_OF_FATE = { S.BUFF_ICON_NECROMANCY_THREADS_OF_FATE },
  NECROMANCY_INVOKE_LORD_OF_BONES = { S.BUFF_ICON_NECROMANCY_LORD_OF_BONES },
}
for _, spirit in ipairs(spirits.LIST) do
  BY_KEY[spirit.conjure] = { spirit.buff }
end

-- The target debuff an ability leaves, whose time left its tile shows and warns of, by cooldown key: only those that
-- can be kept up, lasting at least as long as the cooldown. Corruption Blast and Corruption Shot run 6 s of 15, and
-- each cast of Dismember leaves a bleed of its own.
buffmatch.DEBUFFS = {
  NECROMANCY_BLOAT = S.BUFF_ICON_NECROMANCY_BLOATED,
  MAGIC_COMBUST = S.COMBAT_ABILITY_ICON_MAGIC_COMBUST,
  ITEM_VULNERABILITY_BOMB = S.AIF_MAGIC_STANDARD_ICONS_63,
}

-- The first running buff buffs(sprite) gives for the ability with cooldown key: under its listed sprites, then icon,
-- then each of forms' icons, a list of { name, icon }. Returns nil when none runs.
function buffmatch.find(buffs, key, icon, forms)
  for _, sprite in ipairs(BY_KEY[key] or NONE) do
    local buff = buffs(sprite)
    if buff ~= nil then
      return buff
    end
  end
  local buff = icon ~= nil and buffs(icon) or nil
  for _, form in ipairs(buff == nil and forms or NONE) do
    buff = buffs(form.icon)
    if buff ~= nil then
      return buff
    end
  end
  return buff
end

-- Every sprite find looks under for the ability with key, icon and forms, in that order, such as for hiding its buff
-- from the buff rows.
function buffmatch.sprites(key, icon, forms)
  local out = { table.unpack(BY_KEY[key] or NONE) }
  out[#out + 1] = icon
  for _, form in ipairs(forms or NONE) do
    out[#out + 1] = form.icon
  end
  return out
end

return buffmatch
