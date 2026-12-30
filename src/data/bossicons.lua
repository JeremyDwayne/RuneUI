-- The icons the game shows with its boss bar to say what the boss is doing. Some mean something else there than on the
-- player's buff bars, and one the client lacks is left out. Pure.
local catalog = require("src/data/catalog")
local id = require("src/data/gameids")

local bossicons = {}

-- What a tooltip calls each icon, by sprite, as src/data/catalog names are, and by those where an icon is not here.
bossicons.NAMES = {}
for sprite, entry in pairs(catalog.names) do
  bossicons.NAMES[sprite] = entry
end

local function name(sprite, words, struct, info)
  if sprite ~= nil then
    bossicons.NAMES[sprite] = { name = words, struct = struct, info = info }
  end
end

-- As name, for an effect src/data/catalog names by its struct.
local function effect(sprite, struct)
  if sprite ~= nil then
    bossicons.NAMES[sprite] = catalog.structs[struct]
  end
end

-- Gregorovic.
name(id.Sprite.AIF_ATTRIB_ATTACK_ICONS_1_7, "Mania", "COMBATV2_BOSS_BUFF_SLISKE_MANIA")
name(id.Sprite.DEBUFF_ICON_POISONED, "Delirium", "COMBATV2_BOSS_BUFF_SLISKE_DELIRIUM")
name(id.Sprite.AIF_ATTRIB_STRENGTH_ICONS_1_9, "Rage", "COMBATV2_BOSS_BUFF_SLISKE_RAGE")
-- Nex: Angel of Death. The game's own icon for this is a Zaros symbol it first had for an event.
effect(id.Sprite.EASTER2015_DISTRACTION_ZAROS_SYMBOL, "COMBATV2_BOSS_BUFF_NEX2_DAMAGE_BUFF")
-- Araxxor and Araxxi.
effect(id.Sprite.AIF_CLAN_AVATAR_BUFF_ICONS_17, "COMBATV2_BOSS_BUFF_SB_ADDS")
effect(id.Sprite.AIF_CLAN_AVATAR_BUFF_ICONS_9, "COMBATV2_BOSS_BUFF_SB_ACID")
effect(id.Sprite.AIF_CLAN_AVATAR_BUFF_ICONS_0, "COMBATV2_BOSS_BUFF_SB_HEAL")
-- Beastmaster Durzag.
name(id.Sprite.RS3_ICON_SKILL_BUFF_0, "Accuracy", nil, "The closer Durzag's pets are, the more accurate he is.")
name(id.Sprite.AIF_ATTRIB_DEFENCE_ICONS_1_8, "Attack speed")
name(id.Sprite.RS3_RAID1_BOSS_ICONS_0, "Pet killed")
name(id.Sprite.RS3_RAID1_BOSS_ICONS_1, "Pet killed")
-- Yakamaru.
name(id.Sprite.COMBAT_BUFF_ICON_WATER_BOSS_SICKENED_32PX, "Sickened")
name(id.Sprite.COMBAT_BUFF_ICON_WATER_BOSS_TENTACLE_32PX, "Tentacles")
name(id.Sprite.COMBAT_BUFF_ICON_WATER_BOSS_SHARKNADO_32PX, "Sharknado")
name(id.Sprite.COMBAT_BUFF_ICON_WATER_BOSS_DAMPEN_32PX, "Dampen")
name(id.Sprite.COMBAT_BUFF_ICON_WATER_BOSS_NO_STUN_32PX, "No stun")
-- Raksha.
name(id.Sprite.ORTHEN_BOSS_ICON_BUFF_INCOMING_DAMAGE, "Shadow infused hide", "COMBATV2_BOSS_BUFF_DINO_INCOMING_DAMAGE")
name(id.Sprite.ORTHEN_BOSS_ICON_BUFF_OUTGOING_DAMAGE, "Shadow infused power", "COMBATV2_BOSS_BUFF_DINO_OUTGOING_DAMAGE")
name(id.Sprite.ORTHEN_BOSS_ICON_BUFF_SIPHONED_ENERGY, "Siphoned energy", "COMBATV2_BOSS_BUFF_DINO_SIPHONED_ENERGY")
-- The Ghrazi Blood Knights and Zamorak's Cerberus.
name(id.Sprite.RS3_ICON_SKILL_BUFF_2, "Close Formation", "COMBATV2_BUFF_BLOOD_KNIGHT_BOSS_CLOSE_FORMATION")
name(
  id.Sprite.DEBUFF_ICON_BLOOD_KNIGHT_BOSS_BLOOD_BOUND,
  "Sanguine Influence",
  "COMBATV2_BUFF_BLOOD_KNIGHT_TEMP_ENRAGE"
)
name(
  id.Sprite.INVENTION_ICON_PERKS_COMBAT_ENRAGING,
  "Smouldering Hide",
  "COMBATV2_EGWD_ZAMORAK_BOSS_CERBERUS_DEFENSIVE_BUFF"
)
-- The Sanctum of Rebirth.
name(
  id.Sprite.BOSS_BUFF_ICON_RAID_REBIRTH_DEVOURERS_CORRUPTION,
  "Devourer's Corruption",
  "COMBATV2_BOSS_BUFF_DEVOURERS_CORRUPTION"
)

-- The mages of Nex: Angel of Death by icon, which the game lists in the order they died.
bossicons.MAGES = {}
for mage, sprite in pairs({
  Cruor = id.Sprite.MAGIC_ICON_ANCIENT_MAGICKS_22,
  Glacies = id.Sprite.MAGIC_ICON_ANCIENT_MAGICKS_18,
  Umbra = id.Sprite.MAGIC_ICON_ANCIENT_MAGICKS_14,
  Fumus = id.Sprite.MAGIC_ICON_ANCIENT_MAGICKS_10,
}) do
  bossicons.MAGES[sprite] = mage
end

-- Zamorak's runes in the order the game shows them, each { grey, charged, name, info }: an icon until its pad is
-- charged, another from then on, and what the game says it gives him and the player. Two share icons, so only their
-- place tells them apart.
bossicons.RUNES = {}
local function rune(grey, charged, hex, edict, info)
  local entry = { grey = grey, charged = charged, name = "Hex: " .. hex .. ", edict: " .. edict, info = info }
  bossicons.RUNES[#bossicons.RUNES + 1] = entry
end
rune(
  id.Sprite.BUFF_ICON_EGW_ZAMORAK_RUNE_B_GREY,
  id.Sprite.BUFF_ICON_EGW_ZAMORAK_RUNE_B,
  "Twinshot",
  "Anima Flow",
  "His attacks hit a second time, or your basic abilities give more adrenaline."
)
rune(
  id.Sprite.BUFF_ICON_EGW_ZAMORAK_RUNE_E_GREY,
  id.Sprite.BUFF_ICON_EGW_ZAMORAK_RUNE_E,
  "Smite",
  "Haste",
  "He kills targets low on lifepoints, or your cooldowns are shorter."
)
rune(
  id.Sprite.BUFF_ICON_EGW_ZAMORAK_RUNE_H_GREY,
  id.Sprite.BUFF_ICON_EGW_ZAMORAK_RUNE_H,
  "Coven",
  "Inner Chaos",
  "His coven joins him, or you deal and take more damage near a hexed rune."
)
rune(
  id.Sprite.BUFF_ICON_EGW_ZAMORAK_RUNE_A_GREY,
  id.Sprite.BUFF_ICON_EGW_ZAMORAK_RUNE_A,
  "Disintegrate",
  "Guardian's Triumph",
  "His attacks go through shields, or your ultimates strengthen your next basic ability."
)
rune(
  id.Sprite.BUFF_ICON_EGW_ZAMORAK_RUNE_V_GREY,
  id.Sprite.BUFF_ICON_EGW_ZAMORAK_RUNE_V,
  "Chaos Traps",
  "Sword of Edicts",
  "He puts traps across the arena, or you deal and take less damage near the sword."
)
rune(
  id.Sprite.BUFF_ICON_EGW_ZAMORAK_RUNE_E_GREY,
  id.Sprite.BUFF_ICON_EGW_ZAMORAK_RUNE_E,
  "Affliction",
  "Balance of Power",
  "His targets heal for less, or you deal more damage while low on lifepoints."
)

return bossicons
