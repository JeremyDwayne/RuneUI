-- Where each combat buff starts: on Combat buffs when it is short and worth reacting to, on Upkeep buffs when it is
-- kept running through a fight, or hidden when another part of the HUD shows it or it never changes. A buff not listed
-- here is filed by its time when the game first shows it. Pure data: a buff is its sprite, or minus an item's id where
-- the buff bar shows the item, and a name the client lacks is left out.
local id = require("src/data/gameids")
local ids = require("src/data/ids")
local spirits = require("src/data/spirits")

local item = ids.item
local buffhomes = {}

-- Every buff listed, each { sprite, row, boost }, in the order the rows show them. row is "combat", "upkeep" or
-- "hidden", and boost marks what an overload gives as well.
buffhomes.LIST = {}
local function add(row, sprites, boost)
  for _, sprite in ipairs(sprites) do
    table.insert(buffhomes.LIST, { sprite = sprite, row = row, boost = boost })
  end
end

-- Gear, weapon specials and abilities that no cooldown icon shows.
add(
  "combat",
  ids.list(
    item(id.Obj.NECRO_RASIAL_ARMGUARD_T95), -- Death Essence
    item(id.Obj.EGWD_BIK_CRITICAL_ARROW_5), -- Feasting Spores
    item(id.Obj.EGWD_JAS_BOSS_MAGIC_WEAPON_NEW), -- Instability
    id.Sprite.BUFF_ICON_ANCIENT_MAGICKS_EXSANGUINATE, -- Blood Tithe
    id.Sprite.BUFF_ICON_ANCIENT_MAGICKS_INCITE_FEAR, -- Glacial Embrace
    id.Sprite.COMBAT_ABILITY_ICON_DEFENCE_STOP_ATTACK, -- Cease
    id.Sprite.BUFF_ICON_BALANCE_BY_FORCE,
    id.Sprite.BUFF_ICON_NECROMANCY_NECRO_RASIAL_ARMGUARD_T95_INACTIVE, -- Death Spark
    id.Sprite.BUFF_ICON_COMBAT_ADRENALINE_CRIT, -- Critical adrenaline
    id.Sprite.BUFF_ICON_NECROMANCY_NECRO_DEVOURER_ARMGUARD_T95_INACTIVE, -- Soul Reave
    item(id.Obj.NECRO_DEVOURER_ARMGUARD_T95), -- Soul Crush
    id.Sprite.BUFF_ICON_NECROMANCY_LORD_OF_BONES,
    id.Sprite.BUFF_ICON_NECROMANCY_INVOKE_ARISEN_FLESH,
    id.Sprite.BUFF_ICON_EGWD_JAS_BOSS_MAGIC_SURGING_STORM,
    id.Sprite.SWORLDS_ICON_02_COMBUSTION_72PX, -- Conflagrate
    id.Sprite.COMBAT_ABILITY_ICON_MAGIC_RUNIC_CHARGE, -- Anima Charged
    id.Sprite.AIF_ATTRIB_MAGIC_ICONS_1_8, -- Blast Infused
    item(id.Obj.MAH5_ARMADYL_BATTLESTAFF), -- Tempest of Armadyl
    id.Sprite.BUFF_ICON_WEN_ICY_CHILL,
    id.Sprite.BUFF_ICON_WEN_PRECISION, -- Icy Precision
    id.Sprite.COMBAT_ABILITY_ICON_RANGED_MUTATED_DAZING_SHOT, -- Splintering Arrows
    id.Sprite.BUFF_ICON_BLOOD_KNIGHT_CROSSBOW, -- Crimson Salvo
    item(id.Obj.SLAYER_CORRUPT_SHIELDBOW), -- Dark Burn
    item(id.Obj.DMBH_WEAPON_RANGED_NEW), -- Locate
    id.Sprite.COMBAT_ABILITY_ICON_MUTATED_BARGE, -- Greater Barge
    id.Sprite.COMBAT_ABILITY_ICON_MUTATED_FURY, -- Greater Fury
    id.Sprite.AIF_ATTRIB_DEFENCE_ICONS_1_2, -- Endless Assault
    id.Sprite.WEN_BOSS_ICON_MECHANIC_MINIONS_128PX, -- Primordial Ice
    id.Sprite.WEN_BOSS_ICON_MECHANIC_DAMAGE_128PX, -- Frostblades
    id.Sprite.DEBUFF_ICON_EGWD_FUL_BOSS_MELEE_SEARED, -- Flamebound Rival
    item(id.Obj.EGWD_ZAMORAK_BOSS_MELEE_SET_TOP), -- Havoc
    item(id.Obj.GWD2_SOLO_MELEE_WEAPON_NEW), -- Blackhole
    item(id.Obj.MELEE_DEVOURER_HALBERD_T95), -- Sunfall Slam
    item(id.Obj.DMBH_WEAPON_MELEE_NEW), -- Gravitate
    item(id.Obj.DRAGON_BATTLEAXE), -- Rampage
    item(id.Obj.MENAPHOS_SLAYER_GLOVES_USED), -- Gloves of Passage
    item(id.Obj.EGWD_BIK_MAGIC_BODY_NEW), -- Fungal Shield
    id.Sprite.DEBUFF_ICON_RAID_REBIRTH_ANCHORED, -- Essence Corruption
    id.Sprite.BUFF_ICON_COMBAT_ADRENALINE_INCREASED, -- Essence Corruption's adrenaline
    id.Sprite.ABILITY_ICON_LIMITLESS,
    id.Sprite.ABILITY_ICON_INGENUITY,
    id.Sprite.INVENTION_ICON_PERKS_ARMOUR_DEVOTED,
    id.Sprite.INVENTION_ICON_PERKS_ARMOUR_ADV_DEVOTION
  )
)
-- Potions that last seconds.
add(
  "combat",
  ids.list(
    item(id.Obj._4DOSE_POW_ADRENALINE), -- Adrenaline renewal
    item(id.Obj._4DOSE_POW_DOUBLE_LIFEPOINTS), -- Powerburst of vitality
    item(id.Obj._4DOSE_POW_SPECIAL_MOVES), -- Powerburst of feats
    item(id.Obj._4DOSE_POW_MOVEMENT) -- Powerburst of acceleration
  )
)

-- Potions.
add(
  "upkeep",
  ids.list(
    item(id.Obj._6DOSECOMBOELDEROVERLOAD),
    item(id.Obj._6DOSECOMBOSUPREMEOVERLOAD),
    id.Sprite.COMBAT_ICON_BUFF_0 -- Overloaded
  )
)
add(
  "upkeep",
  ids.list(
    id.Sprite.RS3_ICON_SKILL_BUFF_0, -- Attack
    id.Sprite.RS3_ICON_SKILL_BUFF_1, -- Strength
    id.Sprite.RS3_ICON_SKILL_BUFF_2, -- Defence
    id.Sprite.RS3_ICON_SKILL_BUFF_3, -- Ranged
    id.Sprite.RS3_ICON_SKILL_BUFF_5, -- Magic
    id.Sprite.BUFF_ICON_NECROMANCY_SKILL,
    id.Sprite.COMBATV2_PRAYER_RESTORE_ICON, -- Prayer renewal
    id.Sprite.BUFF_ICON_ANTI_POISON
  ),
  true
)
add(
  "upkeep",
  ids.list(
    id.Sprite.BUFF_ICON_ANTI_DRAGONFIRE,
    id.Sprite.BUFF_ICON_WEAPON_POISON,
    item(id.Obj._4DOSEANTISANGUINE),
    item(id.Obj._3DOSEWILDERNESS_AGGRESSION_POTION),
    item(id.Obj._4DOSELORERENEW) -- Summoning renewal
  )
)
-- Abilities and spells kept up.
add(
  "upkeep",
  ids.list(
    id.Sprite.BUFF_ICON_NECROMANCY_BONE_SHIELD,
    id.Sprite.BUFF_ICON_NECROMANCY_DARKNESS,
    id.Sprite.BUFF_ICON_SPELL_STANDARD_COMBAT_TEMPORAL_ANOMALY,
    id.Sprite.BUFF_ICON_ANCIENT_MAGICKS_VAMPYRISM,
    id.Sprite.BUFF_ICON_SPELL_STANDARD_COMBAT_PENANCE,
    id.Sprite.BUFF_ICON_ANCIENT_MAGICKS_ANIMATE_DEAD
  )
)
-- Off-hand books while they are switched on.
add(
  "upkeep",
  ids.list(
    item(id.Obj.NATURE_BOSS_PRAYER_RESTORE_BOOK), -- Erethdor's grimoire
    item(id.Obj.EGWD_WEN_BOOK),
    item(id.Obj.ELIDINIS_BOSS_ELIDINIS_BOOK),
    item(id.Obj.RAID_REBIRTH1_AMASCUT_BOOK),
    item(id.Obj.EGWD_FUL_BOOK),
    item(id.Obj.EGWD_BIK_BOOK),
    item(id.Obj.EGWD_JAS_BOOK)
  )
)
-- Incense sticks, powders and a bonfire.
add(
  "upkeep",
  ids.list(
    item(id.Obj.INCENSE_STICKS_LANTADYME),
    item(id.Obj.INCENSE_STICKS_KWUARM),
    item(id.Obj.INCENSE_STICKS_SPIRIT),
    item(id.Obj.INCENSE_STICKS_TORSTOL),
    item(id.Obj.INCENSE_STICKS_RANARR),
    item(id.Obj.INCENSE_STICKS_IRIT),
    item(id.Obj.INCENSE_STICKS_FELLSTALK),
    item(id.Obj.INCENSE_STICKS_DWARF),
    item(id.Obj.INCENSE_STICKS_SNAPDRAGON),
    item(id.Obj.INCENSE_STICKS_MARRENTILL),
    item(id.Obj.DUEL_ARENA_REMOVAL_SCARAB_POWDER_GOLDEN), -- Penance
    item(id.Obj.DUEL_ARENA_REMOVAL_SCARAB_POWDER_GREEN), -- Protection
    item(id.Obj.DUEL_ARENA_REMOVAL_SCARAB_POWDER_BLACK), -- Defence
    item(id.Obj.DUEL_ARENA_REMOVAL_SCARAB_POWDER_BLUE), -- Item protection
    id.Sprite.COLOUR_SKILL_FIREMAKING_PAINTED -- Bonfire
  )
)

-- What a frame, a resource bar or the ammo elements show.
add(
  "hidden",
  ids.list(
    id.Sprite.COMBAT_ICON_BUFF_2, -- Familiar summoned
    spirits.ARMY,
    id.Sprite.BUFF_ICON_MELEE_BLOODLUST,
    id.Sprite.BUFF_ICON_MELEE_BLOODLUST_INACTIVE,
    id.Sprite.BUFF_ICON_NECROMANCY_NECROSIS,
    id.Sprite.BUFF_ICON_NECROMANCY_RESIDUAL_SOUL,
    id.Sprite.BUFF_ICON_EGW_GUTHIX_RUNE_H, -- Perfect Equilibrium
    id.Sprite.BUFF_ICON_EGW_GUTHIX_RUNE_H_GREY,
    item(id.Obj.EGWD_BIK_CRITICAL_ARROW),
    item(id.Obj.DINARROW_FUL),
    item(id.Obj.DINARROW_WEN),
    item(id.Obj.DINARROW_BIK),
    item(id.Obj.ATELF_QUIVER_EASY) -- Quiver ammo
  )
)
for _, spirit in ipairs(spirits.LIST) do
  add("hidden", ids.list(spirit.buff))
end
-- What works by itself the whole time.
add(
  "hidden",
  ids.list(
    id.Sprite.INVENTION_ICON_PERKS_WEAPONS_AFTERSHOCK,
    id.Sprite.INVENTION_ICON_PERKS_COMBAT_CRACKLING,
    id.Sprite.INVENTION_ICON_PERKS_GENOCIDAL,
    id.Sprite.COMBAT_ICON_BUFF_6 -- Reaper necklace
  )
)

return buffhomes
