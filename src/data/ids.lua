-- Ids several modules share. A name the client lacks reads nil from src/data/gameids, which item and list leave out.
local ids = {}

-- What COMBATV2_MAINHAND_STYLE holds with no main-hand weapon.
ids.BARE_HANDED = 7

-- The keys of cooldown tiles that are no ability of a book: what a weapon special's and an item's start with, the
-- special attack's, the Essence of Finality's, the ammo in use's, that of the one tile for Flurry and Hurricane, and
-- the one cooldown every combat spell shares.
ids.WEAPON_KEY = "WEAPON_"
ids.ITEM_KEY = "ITEM_"
ids.SPECIAL_KEY = "CONSTITUTION_SPECIAL_ATTACK"
ids.ESSENCE_KEY = "CONSTITUTION_ALCHEMICAL_HYDRIX_AMULET"
ids.AMMO_KEY = "AMMO_IN_USE"
ids.FLURRY_HURRICANE_KEY = "MELEE_FLURRY_OR_HURRICANE"
ids.SHARED_SPELL_KEY = "MAGIC_COMBAT_SPELL_SHARED"
-- What the keys of prayers and quick prayers start with, those of curses, and those of the familiar's buttons.
ids.PRAYER_KEY = "PRAYER_"
ids.CURSE_KEY = "CURSE_"
ids.FAMILIAR_KEY = "SUMMONING_"

-- The cooldown keys of abilities whose cooldown has another name than their struct. Dive and Bladed Dive share one.
ids.COOLDOWN_KEYS = {
  MAGIC_DRAGONBREATH = "MAGIC_DRAGON_BREATH",
  MAGIC_MAGMA_TEMPEST_REVOLUTION = "MAGIC_MAGMA_TEMPEST",
  STRENGTH_DISMEMBER = "MELEE_DISMEMBER",
  ATTACK_DIVE = "ATTACK_BLADED_DIVE",
}

-- The abilities cast in stages, by cooldown key, and how many casts the last unlock gives them.
ids.STAGES = { NECROMANCY_SPECTRAL_SCYTHE = 3, MELEE_DISMEMBER = 3 }

-- The abilities with a second charge, by cooldown key, and the unlock var that reads 1 once the player has read its
-- Double codex. Each charge recharges on its own timer: the base var pair ends when the first returns and the _CHARGE2
-- pair when the second does.
ids.CHARGES = {
  MAGIC_SURGE = "DINO_AGILITY_DOUBLE_SURGE_UNLOCKED",
  RANGED_ESCAPE = "DINO_AGILITY_DOUBLE_ESCAPE_UNLOCKED",
}

-- Whether key is that of a combat style's basic attack or a cosmetic override of one, which have no cooldown.
function ids.isBasicAttack(key)
  return key:find("_BASIC_ATTACK", 1, true) ~= nil
end

-- Whether tile key is a weapon special's.
function ids.isWeapon(key)
  return key:sub(1, #ids.WEAPON_KEY) == ids.WEAPON_KEY
end

-- Whether tile key is an item's.
function ids.isItem(key)
  return key:sub(1, #ids.ITEM_KEY) == ids.ITEM_KEY
end

-- Whether tile key is that of a prayer, a curse or quick prayers.
function ids.isPrayer(key)
  return key:sub(1, #ids.PRAYER_KEY) == ids.PRAYER_KEY or key:sub(1, #ids.CURSE_KEY) == ids.CURSE_KEY
end

-- Whether tile key is that of a button of the familiar's, such as Call Follower.
function ids.isFamiliar(key)
  return key:sub(1, #ids.FAMILIAR_KEY) == ids.FAMILIAR_KEY
end

-- The tile key of what the game calls name: start, WEAPON_KEY or ITEM_KEY above, and the name in capitals.
function ids.named(start, name)
  return start .. name:upper():gsub("'", ""):gsub("[^%w]+", "_"):gsub("_$", "")
end

-- The icon of item obj as a buff bar slot showing one reads it, minus the item's id, or nil for nil.
function ids.item(obj)
  return obj and -obj
end

-- The ids given as a list, in order, without the nils.
function ids.list(...)
  local out = {}
  for i = 1, select("#", ...) do
    out[#out + 1] = (select(i, ...))
  end
  return out
end

return ids
