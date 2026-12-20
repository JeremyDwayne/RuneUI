-- Buff families a profile can keep up, such as Overload or Antifire. A family is up while any of its members shows on
-- the game's buff bar, so an elder overload salve keeps up Overload, Prayer renewal, Antifire and Antipoison at once.
-- A member is the icon a buff bar slot reads: a sprite id, or minus an item id for a slot showing an item. Which icon a
-- potion's buff shows is unconfirmed for most, so each family lists every likely one, and a family's missing tile
-- only shows after one of its members has. Pure data and lookup.
local families = {}

-- The sprites given, without the names the client lacks, which resolve to nil.
local function sprites(...)
  local out = {}
  for i = 1, select("#", ...) do
    local sprite = select(i, ...)
    if sprite ~= nil then
      out[#out + 1] = sprite
    end
  end
  return out
end

-- The items given as the minus ids a buff bar slot reads them as, without the names the client lacks.
local function items(...)
  local out = sprites(...)
  for i, item in ipairs(out) do
    out[i] = -item
  end
  return out
end

-- The lists given joined into one.
local function members(...)
  local out = {}
  for _, list in ipairs({ ... }) do
    table.move(list, 1, #list, #out + 1, out)
  end
  return out
end

-- Every family in the order its missing tiles show, each { id, name, members }.
families.LIST = {
  {
    id = "overload",
    name = "Overload",
    members = members(
      sprites(
        id.Sprite.COMBAT_ICON_BUFF_0 -- Overloaded dummy ability sprite
      ),
      items(
        id.Obj._4DOSEOVERLOAD, -- overload 4-dose
        id.Obj.BIGPOT_6DOSEOVERLOAD, -- overload flask 6
        id.Obj._6DOSECOMBOOVERLOAD, -- overload salve 6
        id.Obj._6DOSECOMBOSUPREMEOVERLOAD, -- supreme overload salve 6
        id.Obj._6DOSE2COMBOSUPREMEOVERLOAD, -- supreme overload salve variant 2, 6
        id.Obj._6DOSECOMBOELDEROVERLOAD, -- elder overload salve 6, seen on the buff bar
        id.Obj._6DOSE2COMBOELDEROVERLOAD, -- elder overload salve variant 2, 6
        id.Obj._6DOSECOMBORENEWOVERLOAD, -- renewal overload combo 6, likely holy overload
        id.Obj._6DOSECOMBOANTIFIREOVERLOAD, -- antifire overload combo 6, likely searing overload
        id.Obj._6DOSECOMBOAGGROOVERLOAD, -- aggroverload 6
        id.Obj._6DOSECOMBORENEWAGGROOVERLOAD -- renewal aggroverload 6
      )
    ),
  },
  {
    id = "prayerRenewal",
    name = "Prayer renewal",
    members = members(
      sprites(
        id.Sprite.COMBATV2_PRAYER_RESTORE_ICON -- prayer renewal buff icon, seen on the buff bar
      ),
      items(
        id.Obj._4DOSEPRAYERRENEW, -- prayer renewal 4
        id.Obj.BIGPOT_6DOSEPRAYERRENEW, -- prayer renewal flask 6
        id.Obj._6DOSECOMBOPRAYERRENEW, -- prayer renewal combo 6
        id.Obj._6DOSECOMBORENEWANTIFIRE, -- renewal+antifire combo 6
        id.Obj._6DOSECOMBORENEWOVERLOAD, -- renewal overload combo 6
        id.Obj._6DOSECOMBORENEWAGGROOVERLOAD, -- renewal aggroverload 6
        id.Obj._6DOSECOMBOELDEROVERLOAD, -- elder overload salve 6
        id.Obj._6DOSE2COMBOELDEROVERLOAD -- elder overload salve variant 2, 6
      )
    ),
  },
  {
    id = "weaponPoison",
    name = "Weapon poison",
    members = members(
      sprites(
        id.Sprite.BUFF_ICON_WEAPON_POISON -- Poisonous buff icon
      ),
      items(
        id.Obj._4DOSEWEAPONPOISON, -- weapon poison 4
        id.Obj.BIGPOT_6DOSEWEAPONPOISON, -- weapon poison flask 6
        id.Obj._4DOSEWEAPONPOISONPLUS, -- weapon poison+ 4
        id.Obj.BIGPOT_6DOSEWEAPONPOISONPLUS, -- weapon poison+ flask 6
        id.Obj._4DOSEWEAPONPOISONPLUSPLUS, -- weapon poison++ 4
        id.Obj.BIGPOT_6DOSEWEAPONPOISONPLUSPLUS, -- weapon poison++ flask 6
        id.Obj._4DOSEWEAPONPOISONPLUSPLUSPLUS, -- weapon poison+++ 4
        id.Obj.BIGPOT_6DOSEWEAPONPOISONPLUSPLUSPLUS -- weapon poison+++ flask 6
      )
    ),
  },
  {
    id = "antifire",
    name = "Antifire",
    members = members(
      sprites(
        id.Sprite.BUFF_ICON_ANTI_DRAGONFIRE -- anti-fire buff icon, seen on the buff bar
      ),
      items(
        id.Obj._4DOSE1ANTIDRAGON, -- antifire 4
        id.Obj.BIGPOT_6DOSE1ANTIDRAGON, -- antifire flask 6
        id.Obj._4DOSE2ANTIDRAGON, -- super antifire 4
        id.Obj.BIGPOT_6DOSE2ANTIDRAGON, -- super antifire flask 6
        id.Obj._4DOSEEXTENDED2ANTIDRAGON, -- extended super antifire 4
        id.Obj.BIGPOT_6DOSEEXTENDED2ANTIDRAGON, -- extended super antifire flask 6
        id.Obj._6DOSECOMBOANTIDRAGON, -- antifire combo 6, kind unknown
        id.Obj._6DOSECOMBORENEWANTIFIRE, -- renewal+antifire combo 6
        id.Obj._6DOSECOMBOANTIFIREOVERLOAD, -- antifire overload combo 6
        id.Obj._6DOSECOMBOELDEROVERLOAD, -- elder overload salve 6
        id.Obj._6DOSE2COMBOELDEROVERLOAD -- elder overload salve variant 2, 6
      )
    ),
  },
  {
    id = "antisanguine",
    name = "Antisanguine",
    members = members(items(
      id.Obj._4DOSEANTISANGUINE, -- antisanguine 4
      id.Obj.BIGPOT_6DOSEANTISANGUINE, -- antisanguine flask 6
      -- Super and extreme antisanguine named as the other potions' tiers are, which the name lists lack.
      id.Obj._4DOSE2ANTISANGUINE,
      id.Obj.BIGPOT_6DOSE2ANTISANGUINE,
      id.Obj._4DOSE3ANTISANGUINE,
      id.Obj.BIGPOT_6DOSE3ANTISANGUINE
    )),
  },
  {
    id = "antipoison",
    name = "Antipoison",
    members = members(
      sprites(
        id.Sprite.BUFF_ICON_ANTI_POISON -- anti-poison buff icon, seen on the buff bar
      ),
      items(
        id.Obj._4DOSEANTIPOISON, -- antipoison 4
        id.Obj.BIGPOT_6DOSEANTIPOISON, -- antipoison flask 6
        id.Obj._4DOSE2ANTIPOISON, -- super antipoison 4
        id.Obj.BIGPOT_6DOSE2ANTIPOISON, -- super antipoison flask 6
        id.Obj.ANTIDOTEPLUS4, -- antipoison+ 4
        id.Obj.BIGPOT_6DOSEANTIDOTEPLUS, -- antipoison+ flask 6
        id.Obj.ANTIDOTEPLUSPLUS4, -- antipoison++ 4
        id.Obj.BIGPOT_6DOSEANTIDOTEPLUSPLUS, -- antipoison++ flask 6
        id.Obj._6DOSECOMBOELDEROVERLOAD, -- elder overload salve 6
        id.Obj._6DOSE2COMBOELDEROVERLOAD, -- elder overload salve variant 2, 6
        id.Obj.SANFEW_SALVE_4_DOSE, -- sanfew serum 4
        id.Obj.BIGPOT_6DOSESANFEW_SALVE -- sanfew serum flask 6
      )
    ),
  },
  {
    id = "aura",
    name = "Aura",
    members = members(items(
      id.Obj.AURA_DWARFCANNON, -- aura item
      id.Obj.AURA_HALFPOISON, -- aura item
      id.Obj.AURA_MULTISKILLER, -- aura item
      id.Obj.AURA_KNOCKOUT, -- aura item
      id.Obj.AURA_MAGIC_HITCHANCE, -- aura item
      id.Obj.AURA_FRIENDINNEED, -- aura item
      id.Obj.AURA_AGILE, -- aura item
      id.Obj.AURA_REVERENCE, -- aura item
      id.Obj.AURA_ANGLER, -- aura item
      id.Obj.AURA_SHARPSHOOTER, -- aura item
      id.Obj.AURA_HALFPOISON_LEVEL_2, -- aura item
      id.Obj.AURA_MAGIC_HITCHANCE_LEVEL_2, -- aura item
      id.Obj.AURA_SHARPSHOOTER_LEVEL_2, -- aura item
      id.Obj.AURA_ANGLER_LEVEL_2, -- aura item
      id.Obj.AURA_REVERENCE_LEVEL_2, -- aura item
      id.Obj.AURA_AGILE_LEVEL_2, -- aura item
      id.Obj.AURA_LUMBERJACK_LEVEL_1, -- aura item
      id.Obj.AURA_LUMBERJACK_LEVEL_2, -- aura item
      id.Obj.AURA_QUARRYMAN_LEVEL_1, -- aura item
      id.Obj.AURA_QUARRYMAN_LEVEL_2, -- aura item
      id.Obj.AURA_FIVE_FINGER_DISCOUNT_LEVEL_1, -- aura item
      id.Obj.AURA_FIVE_FINGER_DISCOUNT_LEVEL_2, -- aura item
      id.Obj.AURA_RESOURCEFUL, -- aura item
      id.Obj.AURA_EQUILIBRIUM, -- aura item
      id.Obj.AURA_INSPIRATION, -- aura item
      id.Obj.AURA_VAMPIRISM, -- aura item
      id.Obj.AURA_PENANCE, -- aura item
      id.Obj.AURA_WISDOM, -- aura item
      id.Obj.AURA_GREENFINGERS_1, -- aura item
      id.Obj.AURA_GREENFINGERS_2, -- aura item
      id.Obj.AURA_GREENFINGERS_3, -- aura item
      id.Obj.AURA_AEGIS, -- aura item
      id.Obj.AURA_DARKMAGIC, -- aura item
      id.Obj.AURA_REGENERATION, -- aura item
      id.Obj.AURA_ANCESTOR_SPIRITS, -- aura item
      id.Obj.AURA_BERSERKER, -- aura item
      id.Obj.AURA_SAINTLY_1, -- aura item
      id.Obj.AURA_SAINTLY_2, -- aura item
      id.Obj.AURA_SAINTLY_3, -- aura item
      id.Obj.AURA_DEMONIC_1, -- aura item
      id.Obj.AURA_DEMONIC_2, -- aura item
      id.Obj.AURA_DEMONIC_3, -- aura item
      id.Obj.AURA_FIVE_FINGER_DISCOUNT_LEVEL_3, -- aura item
      id.Obj.AURA_QUARRYMAN_LEVEL_3, -- aura item
      id.Obj.AURA_LUMBERJACK_LEVEL_3, -- aura item
      id.Obj.AURA_HALFPOISON_LEVEL_3, -- aura item
      id.Obj.AURA_MAGIC_HITCHANCE_LEVEL_3, -- aura item
      id.Obj.AURA_SHARPSHOOTER_LEVEL_3, -- aura item
      id.Obj.AURA_ANGLER_LEVEL_3, -- aura item
      id.Obj.AURA_REVERENCE_LEVEL_3, -- aura item
      id.Obj.AURA_TRACKER_1, -- aura item
      id.Obj.AURA_TRACKER_2, -- aura item
      id.Obj.AURA_TRACKER_3, -- aura item
      id.Obj.AURA_KNOCKOUT_3, -- aura item
      id.Obj.AURA_INVIGORATE_1, -- aura item
      id.Obj.AURA_INVIGORATE_2, -- aura item
      id.Obj.AURA_INVIGORATE_3, -- aura item
      id.Obj.AURA_INVIGORATE_4, -- aura item
      id.Obj.AURA_HARMONY_1, -- aura item
      id.Obj.AURA_HARMONY_2, -- aura item
      id.Obj.AURA_HARMONY_3, -- aura item
      id.Obj.AURA_HARMONY_4, -- aura item
      id.Obj.AURA_FIVE_FINGER_DISCOUNT_LEVEL_4, -- aura item
      id.Obj.AURA_QUARRYMAN_LEVEL_4, -- aura item
      id.Obj.AURA_LUMBERJACK_LEVEL_4, -- aura item
      id.Obj.AURA_HALFPOISON_LEVEL_4, -- aura item
      id.Obj.AURA_MAGIC_HITCHANCE_LEVEL_4, -- aura item
      id.Obj.AURA_SHARPSHOOTER_LEVEL_4, -- aura item
      id.Obj.AURA_ANGLER_LEVEL_4, -- aura item
      id.Obj.AURA_REVERENCE_LEVEL_4, -- aura item
      id.Obj.AURA_TRACKER_4, -- aura item
      id.Obj.AURA_DEMONIC_4, -- aura item
      id.Obj.AURA_SAINTLY_4, -- aura item
      id.Obj.AURA_GREENFINGERS_4, -- aura item
      id.Obj.AURA_DIVINATION_1, -- aura item
      id.Obj.AURA_DIVINATION_2, -- aura item
      id.Obj.AURA_DIVINATION_3, -- aura item
      id.Obj.AURA_DIVINATION_4, -- aura item
      id.Obj.AURA_DIVINATION_5, -- aura item
      id.Obj.AURA_ANGLER_LEVEL_5, -- aura item
      id.Obj.AURA_LUMBERJACK_LEVEL_5, -- aura item
      id.Obj.AURA_FIVE_FINGER_DISCOUNT_LEVEL_5, -- aura item
      id.Obj.AURA_QUARRYMAN_LEVEL_5, -- aura item
      id.Obj.AURA_TRACKER_5, -- aura item
      id.Obj.AURA_GREENFINGERS_5, -- aura item
      id.Obj.AURA_MULTISKILLER_LEVEL_2, -- aura item
      id.Obj.AURA_MULTISKILLER_LEVEL_3, -- aura item
      id.Obj.AURA_DOUBLEXP, -- aura item
      id.Obj.AURA_MELEE_HITCHANCE, -- aura item
      id.Obj.AURA_MELEE_HITCHANCE_LEVEL_2, -- aura item
      id.Obj.AURA_MELEE_HITCHANCE_LEVEL_3, -- aura item
      id.Obj.AURA_MELEE_HITCHANCE_LEVEL_4, -- aura item
      id.Obj.AURA_BERSERKER_RANGED, -- aura item
      id.Obj.AURA_BERSERKER_MAGIC, -- aura item
      id.Obj.AURA_SLAYER_1, -- aura item
      id.Obj.AURA_SLAYER_2, -- aura item
      id.Obj.AURA_SLAYER_3, -- aura item
      id.Obj.AURA_SLAYER_4, -- aura item
      id.Obj.AURA_SLAYER_5, -- aura item
      id.Obj.AURA_RUNECRAFT_1, -- aura item
      id.Obj.AURA_RUNECRAFT_2, -- aura item
      id.Obj.AURA_RUNECRAFT_3, -- aura item
      id.Obj.AURA_RUNECRAFT_4, -- aura item
      id.Obj.AURA_RUNECRAFT_5, -- aura item
      id.Obj.AURA_COOKING_1, -- aura item
      id.Obj.AURA_COOKING_2, -- aura item
      id.Obj.AURA_COOKING_3, -- aura item
      id.Obj.AURA_COOKING_4, -- aura item
      id.Obj.AURA_COOKING_5, -- aura item
      id.Obj.AURA_MULTISKILLER_LEVEL_4, -- aura item
      id.Obj.AURA_WISDOM_2, -- aura item
      id.Obj.AURA_WISDOM_3, -- aura item
      id.Obj.AURA_ILLUMINATION_WINGS, -- aura item
      id.Obj.AURA_FESTIVE_WINGS, -- aura item
      id.Obj.AURA_SALVATION_WINGS_T1, -- aura item
      id.Obj.AURA_SALVATION_WINGS_T2, -- aura item
      id.Obj.AURA_SALVATION_WINGS_T3, -- aura item
      id.Obj.AURA_SALVATION_WINGS_T4, -- aura item
      id.Obj.AURA_CORRUPTION_WINGS_T1, -- aura item
      id.Obj.AURA_CORRUPTION_WINGS_T2, -- aura item
      id.Obj.AURA_CORRUPTION_WINGS_T3, -- aura item
      id.Obj.AURA_CORRUPTION_WINGS_T4, -- aura item
      id.Obj.AURA_HARMONY_WINGS_T1, -- aura item
      id.Obj.AURA_HARMONY_WINGS_T2, -- aura item
      id.Obj.AURA_HARMONY_WINGS_T3, -- aura item
      id.Obj.AURA_HARMONY_WINGS_T4, -- aura item
      id.Obj.AURA_PRIME -- aura item
    )),
  },
  {
    id = "familiar",
    name = "Familiar",
    members = members(sprites(
      id.Sprite.COMBAT_ICON_BUFF_2 -- Familiar Summoned
    )),
  },
  {
    id = "attack",
    name = "Attack",
    members = members(
      sprites(
        id.Sprite.RS3_ICON_SKILL_BUFF_0 -- stat boosted buff icon
      ),
      items(
        id.Obj._4DOSE1ATTACK, -- attack 4
        id.Obj.BIGPOT_6DOSE1ATTACK, -- attack flask 6
        id.Obj._4DOSE2ATTACK, -- super attack 4
        id.Obj.BIGPOT_6DOSE2ATTACK, -- super attack flask 6
        id.Obj._4DOSE3ATTACK, -- extreme attack 4
        id.Obj.BIGPOT_6DOSE3ATTACK, -- extreme attack flask 6
        id.Obj._6DOSECOMBOATTACK, -- attack combo 6
        id.Obj._6DOSE2COMBOATTACK -- attack combo variant 2, 6
      )
    ),
  },
  {
    id = "strength",
    name = "Strength",
    members = members(
      sprites(
        id.Sprite.RS3_ICON_SKILL_BUFF_1 -- stat boosted buff icon
      ),
      items(
        id.Obj.STRENGTH4, -- strength 4
        id.Obj.BIGPOT_6DOSE1STRENGTH, -- strength flask 6
        id.Obj._4DOSE2STRENGTH, -- super strength 4
        id.Obj.BIGPOT_6DOSE2STRENGTH, -- super strength flask 6
        id.Obj._4DOSE3STRENGTH, -- extreme strength 4
        id.Obj.BIGPOT_6DOSE3STRENGTH, -- extreme strength flask 6
        id.Obj._6DOSECOMBOSTRENGTH, -- strength combo 6
        id.Obj._6DOSE2COMBOSTRENGTH -- strength combo variant 2, 6
      )
    ),
  },
  {
    id = "defence",
    name = "Defence",
    members = members(
      sprites(
        id.Sprite.RS3_ICON_SKILL_BUFF_2 -- stat boosted buff icon
      ),
      items(
        id.Obj._4DOSE1DEFENSE, -- defence 4
        id.Obj.BIGPOT_6DOSE1DEFENCE, -- defence flask 6
        id.Obj._4DOSE2DEFENSE, -- super defence 4
        id.Obj.BIGPOT_6DOSE2DEFENCE, -- super defence flask 6
        id.Obj._4DOSE3DEFENCE, -- extreme defence 4
        id.Obj.BIGPOT_6DOSE3DEFENCE, -- extreme defence flask 6
        id.Obj._6DOSECOMBODEFENCE, -- defence combo 6
        id.Obj._6DOSE2COMBODEFENCE -- defence combo variant 2, 6
      )
    ),
  },
  {
    id = "ranged",
    name = "Ranged",
    members = members(
      sprites(
        id.Sprite.RS3_ICON_SKILL_BUFF_3 -- stat boosted buff icon
      ),
      items(
        id.Obj._4DOSERANGERSPOTION, -- ranging potion 4
        id.Obj.BIGPOT_6DOSERANGERSPOTION, -- ranging flask 6
        id.Obj._4DOSE1RANGERSPOTION, -- ranging potion 4, tier unknown
        id.Obj.BIGPOT_6DOSE1RANGERSPOTION, -- ranging flask 6, tier unknown
        id.Obj._4DOSE2RANGERSPOTION, -- ranging potion 4, tier unknown
        id.Obj.BIGPOT_6DOSE2RANGERSPOTION, -- extreme/super ranging flask 6
        id.Obj._6DOSECOMBORANGING, -- ranging combo 6
        id.Obj._6DOSE2COMBORANGING -- ranging combo variant 2, 6
      )
    ),
  },
  {
    id = "magic",
    name = "Magic",
    members = members(
      sprites(
        id.Sprite.RS3_ICON_SKILL_BUFF_5 -- stat boosted buff icon
      ),
      items(
        id.Obj._4DOSE1MAGIC, -- magic 4
        id.Obj.BIGPOT_6DOSE1MAGIC, -- magic flask 6
        id.Obj._4DOSE0MAGIC, -- magic potion 4, tier unknown
        id.Obj.BIGPOT_6DOSE0MAGIC, -- magic flask 6, tier unknown
        id.Obj._4DOSE2MAGIC, -- magic potion 4, tier unknown
        id.Obj.BIGPOT_6DOSE2MAGIC, -- super/extreme magic flask 6
        id.Obj._6DOSECOMBOMAGIC, -- magic combo 6
        id.Obj._6DOSE2COMBOMAGIC -- magic combo variant 2, 6
      )
    ),
  },
  {
    id = "necromancy",
    name = "Necromancy",
    members = members(
      sprites(
        id.Sprite.BUFF_ICON_NECROMANCY_SKILL -- stat boosted buff icon
      ),
      items(
        id.Obj._4DOSE1NECROMANCY, -- necromancy 4
        id.Obj.BIGPOT_6DOSE1NECROMANCY, -- necromancy flask 6
        id.Obj._4DOSE2NECROMANCY, -- super necromancy 4
        id.Obj.BIGPOT_6DOSE2NECROMANCY, -- super necromancy flask 6
        id.Obj._4DOSE3NECROMANCY, -- extreme necromancy 4
        id.Obj.BIGPOT_6DOSE3NECROMANCY -- extreme necromancy flask 6
      )
    ),
  },
  {
    id = "combat",
    name = "Combat",
    members = members(items(
      id.Obj._4DOSECOMBAT, -- combat potion 4
      id.Obj.BIGPOT_6DOSECOMBAT -- combat flask 6
    )),
  },
  {
    id = "porter",
    name = "Sign of the porter",
    members = members(items(
      id.Obj.DIV_SIGN_PORTER1, -- sign of the porter 1
      id.Obj.DIV_SIGN_PORTER1_ACTIVE, -- sign of the porter 1 active form
      id.Obj.DIV_SIGN_PORTER2, -- sign of the porter 2
      id.Obj.DIV_SIGN_PORTER2_ACTIVE, -- sign of the porter 2 active form
      id.Obj.DIV_SIGN_PORTER3, -- sign of the porter 3
      id.Obj.DIV_SIGN_PORTER3_ACTIVE, -- sign of the porter 3 active form
      id.Obj.DIV_SIGN_PORTER4, -- sign of the porter 4
      id.Obj.DIV_SIGN_PORTER4_ACTIVE, -- sign of the porter 4 active form
      id.Obj.DIV_SIGN_PORTER5, -- sign of the porter 5
      id.Obj.DIV_SIGN_PORTER5_ACTIVE, -- sign of the porter 5 active form
      id.Obj.DIV_SIGN_PORTER6, -- sign of the porter 6
      id.Obj.DIV_SIGN_PORTER6_ACTIVE, -- sign of the porter 6 active form
      id.Obj.DIV_SIGN_PORTER7, -- sign of the porter 7
      id.Obj.DIV_SIGN_PORTER7_ACTIVE -- sign of the porter 7 active form
    )),
  },
  {
    id = "juju",
    name = "Juju",
    members = members(items(
      id.Obj.MINING_POTION4, -- juju mining 4
      id.Obj.BIGPOT_6DOSEMINING, -- juju mining flask 6
      id.Obj.COOKING_POTION4, -- juju cooking 4
      id.Obj.BIGPOT_6DOSECOOKING, -- juju cooking flask 6
      id.Obj.FARMING_POTION4, -- juju farming 4
      id.Obj.BIGPOT_6DOSEFARMING, -- juju farming flask 6
      id.Obj.WOODCUTTING_POTION4, -- juju woodcutting 4
      id.Obj.BIGPOT_6DOSEWOODCUTTING, -- juju woodcutting flask 6
      id.Obj.ADVANCED_FISHING_POTION4, -- juju advanced_fishing 4
      id.Obj.BIGPOT_6DOSEADVANCED_FISHING, -- juju advanced_fishing flask 6
      id.Obj.ADVANCED_HUNTER_POTION4, -- juju advanced_hunter 4
      id.Obj.BIGPOT_6DOSEADVANCED_HUNTER, -- juju advanced_hunter flask 6
      id.Obj.SCENTLESS_POTION4, -- juju scentless 4
      id.Obj.BIGPOT_6DOSESCENTLESS, -- juju scentless flask 6
      id.Obj.SARADOMIN_POTION4, -- juju saradomin 4
      id.Obj.BIGPOT_6DOSESARADOMIN, -- juju saradomin flask 6
      id.Obj.GUTHIX_POTION4, -- juju guthix 4
      id.Obj.BIGPOT_6DOSEGUTHIX, -- juju guthix flask 6
      id.Obj.ZAMORAK_POTION4, -- juju zamorak 4
      id.Obj.BIGPOT_6DOSEZAMORAK, -- juju zamorak flask 6
      id.Obj._4DOSEPERFECTWOODCUTTING, -- perfect juju woodcutting 4
      id.Obj.BIGPOT_6DOSEPERFECTWOODCUTTING, -- perfect juju woodcutting flask 6
      id.Obj._4DOSEPERFECTFARMING, -- perfect juju farming 4
      id.Obj.BIGPOT_6DOSEPERFECTFARMING, -- perfect juju farming flask 6
      id.Obj._4DOSEPERFECTMINING, -- perfect juju mining 4
      id.Obj.BIGPOT_6DOSEPERFECTMINING, -- perfect juju mining flask 6
      id.Obj._4DOSEPERFECTSMITHING, -- perfect juju smithing 4
      id.Obj.BIGPOT_6DOSEPERFECTSMITHING, -- perfect juju smithing flask 6
      id.Obj._4DOSEPERFECTAGILITY, -- perfect juju agility 4
      id.Obj.BIGPOT_6DOSEPERFECTAGILITY, -- perfect juju agility flask 6
      id.Obj._4DOSEPERFECTPRAYER, -- perfect juju prayer 4
      id.Obj.BIGPOT_6DOSEPERFECTPRAYER, -- perfect juju prayer flask 6
      id.Obj._4DOSEPERFECTHERBLORE, -- perfect juju herblore 4
      id.Obj.BIGPOT_6DOSEPERFECTHERBLORE, -- perfect juju herblore flask 6
      id.Obj._4DOSEPERFECTDUNGEONEERING, -- perfect juju dungeoneering 4
      id.Obj.BIGPOT_6DOSEPERFECTDUNGEONEERING, -- perfect juju dungeoneering flask 6
      id.Obj._4DOSEPERFECTFISHING, -- perfect juju fishing 4
      id.Obj.BIGPOT_6DOSEPERFECTFISHING -- perfect juju fishing flask 6
    )),
  },
  {
    id = "perfectPlus",
    name = "Perfect plus",
    members = members(items(
      id.Obj._6DOSECOMBOPERFECTPLUS -- perfect plus 6
    )),
  },
}

-- Each family by id.
families.BY_ID = {}
-- The ids of the families each member keeps up, by member.
local OF = {}
for _, family in ipairs(families.LIST) do
  families.BY_ID[family.id] = family
  for _, member in ipairs(family.members) do
    OF[member] = OF[member] or {}
    table.insert(OF[member], family.id)
  end
end

local NONE = {}

-- The ids of the families member keeps up, empty for none. Read only.
function families.of(member)
  return OF[member] or NONE
end

-- Whether family id is up: whether present, { [member] = anything }, holds one of its members.
function families.up(familyID, present)
  for _, member in ipairs(families.BY_ID[familyID].members) do
    if present[member] ~= nil then
      return true
    end
  end
  return false
end

return families
