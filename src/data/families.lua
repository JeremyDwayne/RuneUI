-- Buff families a profile can keep up, such as Overload or Antifire. A family is up while any of its members shows on
-- the game's buff bar, so an elder overload salve keeps up Overload, Prayer renewal, Antifire and Antipoison at once.
-- A buff bar slot shows an effect's own sprite or an item, so each family's members are its effect's sprite and the
-- potions, flasks and mixes that give it, picked by the client's item names, each at its full dose. Pure.
local id = require("src/data/gameids")
local ids = require("src/data/ids")

local families = {}

-- Every family in the order its missing tiles show. The loop below gives each its members, as src/game/adapter reads
-- a slot: a sprite id, or minus an item id.
families.LIST = {
  {
    id = "overload",
    name = "Overload",
    sprite = id.Sprite.COMBAT_ICON_BUFF_0,
    items = ids.list(
      id.Obj._4DOSEOVERLOAD,
      id.Obj.BIGPOT_6DOSEOVERLOAD,
      id.Obj._6DOSECOMBOOVERLOAD,
      id.Obj._6DOSECOMBOSUPREMEOVERLOAD,
      id.Obj._6DOSE2COMBOSUPREMEOVERLOAD,
      id.Obj._6DOSECOMBOELDEROVERLOAD,
      id.Obj._6DOSE2COMBOELDEROVERLOAD,
      id.Obj._6DOSECOMBORENEWOVERLOAD,
      id.Obj._6DOSECOMBOANTIFIREOVERLOAD,
      id.Obj._6DOSECOMBOAGGROOVERLOAD,
      id.Obj._6DOSECOMBORENEWAGGROOVERLOAD
    ),
  },
  {
    id = "prayerRenewal",
    name = "Prayer renewal",
    sprite = id.Sprite.COMBATV2_PRAYER_RESTORE_ICON,
    items = ids.list(
      id.Obj._4DOSEPRAYERRENEW,
      id.Obj.BIGPOT_6DOSEPRAYERRENEW,
      id.Obj._6DOSECOMBOPRAYERRENEW,
      id.Obj._6DOSECOMBORENEWANTIFIRE,
      id.Obj._6DOSECOMBORENEWOVERLOAD,
      id.Obj._6DOSECOMBORENEWAGGROOVERLOAD,
      id.Obj._6DOSECOMBOELDEROVERLOAD,
      id.Obj._6DOSE2COMBOELDEROVERLOAD
    ),
  },
  {
    id = "weaponPoison",
    name = "Weapon poison",
    sprite = id.Sprite.BUFF_ICON_WEAPON_POISON,
    items = ids.list(
      id.Obj._4DOSEWEAPONPOISON,
      id.Obj.BIGPOT_6DOSEWEAPONPOISON,
      id.Obj._4DOSEWEAPONPOISONPLUS,
      id.Obj.BIGPOT_6DOSEWEAPONPOISONPLUS,
      id.Obj._4DOSEWEAPONPOISONPLUSPLUS,
      id.Obj.BIGPOT_6DOSEWEAPONPOISONPLUSPLUS,
      id.Obj._4DOSEWEAPONPOISONPLUSPLUSPLUS,
      id.Obj.BIGPOT_6DOSEWEAPONPOISONPLUSPLUSPLUS
    ),
  },
  {
    id = "antifire",
    name = "Antifire",
    sprite = id.Sprite.BUFF_ICON_ANTI_DRAGONFIRE,
    items = ids.list(
      id.Obj._4DOSE1ANTIDRAGON,
      id.Obj.BIGPOT_6DOSE1ANTIDRAGON,
      id.Obj._4DOSE2ANTIDRAGON,
      id.Obj.BIGPOT_6DOSE2ANTIDRAGON,
      id.Obj._4DOSEEXTENDED2ANTIDRAGON,
      id.Obj.BIGPOT_6DOSEEXTENDED2ANTIDRAGON,
      id.Obj._6DOSECOMBOANTIDRAGON,
      id.Obj._6DOSECOMBORENEWANTIFIRE,
      id.Obj._6DOSECOMBOANTIFIREOVERLOAD,
      id.Obj._6DOSECOMBOELDEROVERLOAD,
      id.Obj._6DOSE2COMBOELDEROVERLOAD
    ),
  },
  {
    id = "antisanguine",
    name = "Antisanguine",
    items = ids.list(id.Obj._4DOSEANTISANGUINE, id.Obj.BIGPOT_6DOSEANTISANGUINE),
  },
  {
    id = "antipoison",
    name = "Antipoison",
    sprite = id.Sprite.BUFF_ICON_ANTI_POISON,
    items = ids.list(
      id.Obj._4DOSEANTIPOISON,
      id.Obj.BIGPOT_6DOSEANTIPOISON,
      id.Obj._4DOSE2ANTIPOISON,
      id.Obj.BIGPOT_6DOSE2ANTIPOISON,
      id.Obj.ANTIDOTEPLUS4,
      id.Obj.BIGPOT_6DOSEANTIDOTEPLUS,
      id.Obj.ANTIDOTEPLUSPLUS4,
      id.Obj.BIGPOT_6DOSEANTIDOTEPLUSPLUS,
      id.Obj._6DOSECOMBOELDEROVERLOAD,
      id.Obj._6DOSE2COMBOELDEROVERLOAD,
      id.Obj.SANFEW_SALVE_4_DOSE,
      id.Obj.BIGPOT_6DOSESANFEW_SALVE
    ),
  },
  {
    id = "familiar",
    name = "Familiar",
    sprite = id.Sprite.COMBAT_ICON_BUFF_2,
    items = {},
  },
  {
    id = "attack",
    name = "Attack",
    sprite = id.Sprite.RS3_ICON_SKILL_BUFF_0,
    items = ids.list(
      id.Obj._4DOSE1ATTACK,
      id.Obj.BIGPOT_6DOSE1ATTACK,
      id.Obj._4DOSE2ATTACK,
      id.Obj.BIGPOT_6DOSE2ATTACK,
      id.Obj._4DOSE3ATTACK,
      id.Obj.BIGPOT_6DOSE3ATTACK,
      id.Obj._6DOSECOMBOATTACK,
      id.Obj._6DOSE2COMBOATTACK
    ),
  },
  {
    id = "strength",
    name = "Strength",
    sprite = id.Sprite.RS3_ICON_SKILL_BUFF_1,
    items = ids.list(
      id.Obj.STRENGTH4,
      id.Obj.BIGPOT_6DOSE1STRENGTH,
      id.Obj._4DOSE2STRENGTH,
      id.Obj.BIGPOT_6DOSE2STRENGTH,
      id.Obj._4DOSE3STRENGTH,
      id.Obj.BIGPOT_6DOSE3STRENGTH,
      id.Obj._6DOSECOMBOSTRENGTH,
      id.Obj._6DOSE2COMBOSTRENGTH
    ),
  },
  {
    id = "defence",
    name = "Defence",
    sprite = id.Sprite.RS3_ICON_SKILL_BUFF_2,
    items = ids.list(
      id.Obj._4DOSE1DEFENSE,
      id.Obj.BIGPOT_6DOSE1DEFENCE,
      id.Obj._4DOSE2DEFENSE,
      id.Obj.BIGPOT_6DOSE2DEFENCE,
      id.Obj._4DOSE3DEFENCE,
      id.Obj.BIGPOT_6DOSE3DEFENCE,
      id.Obj._6DOSECOMBODEFENCE,
      id.Obj._6DOSE2COMBODEFENCE
    ),
  },
  {
    id = "ranged",
    name = "Ranged",
    sprite = id.Sprite.RS3_ICON_SKILL_BUFF_3,
    items = ids.list(
      id.Obj._4DOSERANGERSPOTION,
      id.Obj.BIGPOT_6DOSERANGERSPOTION,
      id.Obj._4DOSE1RANGERSPOTION,
      id.Obj.BIGPOT_6DOSE1RANGERSPOTION,
      id.Obj._4DOSE2RANGERSPOTION,
      id.Obj.BIGPOT_6DOSE2RANGERSPOTION,
      id.Obj._6DOSECOMBORANGING,
      id.Obj._6DOSE2COMBORANGING
    ),
  },
  {
    id = "magic",
    name = "Magic",
    sprite = id.Sprite.RS3_ICON_SKILL_BUFF_5,
    items = ids.list(
      id.Obj._4DOSE1MAGIC,
      id.Obj.BIGPOT_6DOSE1MAGIC,
      id.Obj._4DOSE0MAGIC,
      id.Obj.BIGPOT_6DOSE0MAGIC,
      id.Obj._4DOSE2MAGIC,
      id.Obj.BIGPOT_6DOSE2MAGIC,
      id.Obj._6DOSECOMBOMAGIC,
      id.Obj._6DOSE2COMBOMAGIC
    ),
  },
  {
    id = "necromancy",
    name = "Necromancy",
    sprite = id.Sprite.BUFF_ICON_NECROMANCY_SKILL,
    items = ids.list(
      id.Obj._4DOSE1NECROMANCY,
      id.Obj.BIGPOT_6DOSE1NECROMANCY,
      id.Obj._4DOSE2NECROMANCY,
      id.Obj.BIGPOT_6DOSE2NECROMANCY,
      id.Obj._4DOSE3NECROMANCY,
      id.Obj.BIGPOT_6DOSE3NECROMANCY
    ),
  },
  {
    id = "combat",
    name = "Combat",
    items = ids.list(id.Obj._4DOSECOMBAT, id.Obj.BIGPOT_6DOSECOMBAT),
  },
}

-- Each family by id.
families.BY_ID = {}
-- The ids of the families each member keeps up, by member.
local OF = {}
for _, family in ipairs(families.LIST) do
  families.BY_ID[family.id] = family
  family.members = ids.list(family.sprite)
  for _, obj in ipairs(family.items) do
    table.insert(family.members, ids.item(obj))
  end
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
