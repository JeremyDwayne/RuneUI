-- The debuffs on a target that RuneUI reads, times or tracks: one row each, for src/track/targeteffects,
-- src/track/bufflists and src/track/buffmatch. Pure data.
local id = require("src/data/gameids")
local ids = require("src/data/ids")

-- In order of importance, as the target debuffs row shows them. A length is in ticks of 0.6 s: what the debuff's
-- description states, or how long the game was seen to leave it on where that is a tick or two more. One with no
-- length lasts until it is spent or the target dies. Each row's fields, all but sprite optional:
--
-- varbit      its bit on the game's target panel
-- count       the varbit holding its stacks, or countVar the var
-- cause       the ability or spell that applies it, and ticks its length
-- causes      the length each of several gives it, and keep those whose use again does not restart it
-- most        the longest gear makes it
-- cap         its fullest count, at which a new stack renews it unseen
--
-- ability     the cooldown key of an ability that can keep it up, being ready again before it ends
-- item        one whose throw applies it as its cause does, until its cloud clears cloud ticks later
-- untracked   true to leave it out of the row until the player adds it
local debuffs = {
  {
    sprite = id.Sprite.AIF_MAGIC_STANDARD_ICONS_63,
    varbit = "COMBATV2_TARGET_SIDE_PANEL_TARGET_VULNERABILITY",
    cause = "Vulnerability",
    ticks = 102,
    ability = "ITEM_VULNERABILITY_BOMB",
    item = id.Obj.HERB_VULNERABILITY_BOMB,
    cloud = 3,
  },
  -- Death Mark.
  { sprite = id.Sprite.BUFF_ICON_NECROMANCY_INVOKE_DEATH, varbit = "COMBATV2_TARGET_SIDE_PANEL_TARGET_DEATH_MARK" },
  -- 10 hits 3 ticks apart, but the bit clears 35 ticks after a cast at close range.
  {
    sprite = id.Sprite.BUFF_ICON_NECROMANCY_BLOATED,
    varbit = "COMBATV2_TARGET_SIDE_PANEL_TARGET_NECROMANCY_BLOATED",
    cause = "Bloat",
    ticks = 35,
    ability = "NECROMANCY_BLOAT",
  },
  {
    sprite = id.Sprite.SPELL_ANCIENT_MAGICKS_ICON_SMOKE_CLOUD,
    cause = "Smoke Cloud",
    ticks = 201,
    varbit = "COMBATV2_TARGET_SIDE_PANEL_TARGET_MAGIC_SMOKE_CLOUD",
  },
  { sprite = id.Sprite.DEBUFF_ICON_NECROMANCY_HAUNTED, varbit = "COMBATV2_TARGET_SIDE_PANEL_TARGET_HAUNTED" },
  -- Dismember and its two recasts, each a bleed of its own: 8 hits 2 ticks apart, 6 hits 3 apart and 6 hits 4 apart.
  -- A Strength cape or a masterwork spear adds hits to the first.
  { sprite = id.Sprite.COMBAT_ABILITY_ICON_MELEE_DISMEMBER, cause = "Dismember", ticks = 16, most = 30 },
  { sprite = id.Sprite.COMBAT_ABILITY_ICON_MELEE_SLAUGHTER, cause = "Slaughter", ticks = 18, most = 30 },
  { sprite = id.Sprite.AIF_ATTRIB_ATTACK_ICONS_1_6 }, -- The Attack ability the client also calls Slaughter
  { sprite = id.Sprite.COMBAT_ABILITY_ICON_MELEE_MASSACRE, cause = "Massacre", ticks = 24, most = 36 },
  { sprite = id.Sprite.AIF_ATTRIB_ATTACK_ICONS_1_10 }, -- The one it also calls Massacre
  -- 10 hits, 3 ticks apart.
  {
    sprite = id.Sprite.COMBAT_ABILITY_ICON_MAGIC_COMBUST,
    cause = "Combust",
    ticks = 30,
    ability = "MAGIC_COMBUST",
  },
  -- Each 5 hits, 2 ticks apart.
  { sprite = id.Sprite.COMBAT_ABILITY_ICON_MAGIC_CORRUPTION_BLAST, cause = "Corruption Blast", ticks = 10 },
  {
    sprite = id.Sprite.COMBAT_ABILITY_ICON_RANGED_CORRUPTION_SHOT,
    cause = "Corruption Shot",
    ticks = 10,
    varbit = "COMBATV2_TARGET_SIDE_PANEL_TARGET_RANGED_CORRUPTION",
  },
  { sprite = id.Sprite.SWORLDS_ICON_01_EXPLOSIVE_72PX, ticks = 18 }, -- Soulfire: 6 burns, 3 ticks apart
  {
    sprite = id.Sprite.COMBAT_ICON_BUFF_10, -- Stunned
    causes = {
      Backhand = 3,
      Impact = 3,
      ["Binding Shot"] = 2,
      Flurry = 6,
      ["Greater Flurry"] = 6,
      Asphyxiate = 6,
      ["Soul Strike"] = 5,
    },
  },
  -- Bound.
  {
    sprite = id.Sprite.AIF_MAGIC_STANDARD_ICONS_60,
    keep = { Bind = true, Snare = true, Entangle = true },
    causes = {
      Bind = 20,
      Snare = 30,
      Entangle = 40,
      Backhand = 3,
      Impact = 3,
      ["Binding Shot"] = 16,
      Barge = 11,
      ["Greater Barge"] = 11,
      Flurry = 6,
      ["Greater Flurry"] = 6,
      Asphyxiate = 6,
      ["Rapid Fire"] = 10,
      ["Soul Strike"] = 5,
    },
  },
  {
    sprite = id.Sprite.DEBUFF_ICON_NECROMANCY_SHATTERING_BONES,
    varbit = "COMBATV2_TARGET_SIDE_PANEL_TARGET_SHATTERING_BONES",
    countVar = "COMBATV2_TARGET_SIDE_PANEL_TARGET_SHATTERING_BONES_ARMOUR_REDUCTION",
  },
  { sprite = id.Sprite.AIF_ATTRIB_STRENGTH_ICONS_1_11, cause = "Pulverise", ticks = 50 },
  {
    sprite = id.Sprite.AIF_MAGIC_STANDARD_ICONS_39,
    varbit = "COMBATV2_TARGET_SIDE_PANEL_TARGET_ENFEEBLE",
    cause = "Enfeeble",
    ticks = 102,
  },
  { sprite = id.Sprite.DEBUFF_ICON_EGWD_FUL_BOSS_MELEE_SEARED }, -- Flamebound Rival
  { sprite = id.Sprite.COMBAT_ABILITY_ICON_MAGIC_CHAIN_GREATER },
  {
    sprite = id.Sprite.COMBAT_ABILITY_ICON_MAGIC_CHAIN,
    causes = { Chain = 12, ["Greater Chain"] = 12 },
    ticks = 12,
    varbit = "COMBATV2_TARGET_SIDE_PANEL_TARGET_MAGIC_GREATER_CHAIN_PARENT",
  },
  -- Debilitate lasts longer the higher the shield's level.
  { sprite = id.Sprite.AIF_ATTRIB_DEFENCE_ICONS_1_7, cause = "Debilitate", ticks = 13, most = 25 },
  { sprite = id.Sprite.DEBUFF_ICON_POISONED },
  {
    sprite = id.Sprite.DEBUFF_ICON_BIK_EVOLVING_TOXIN,
    count = "COMBATV2_TARGET_SIDE_PANEL_DINARROW_BIK_DEBUFF",
    ticks = 50,
    cap = 150,
  },
  {
    sprite = id.Sprite.COMBAT_ICON_BUFF_26,
    count = "COMBATV2_TARGET_SIDE_PANEL_TARGET_PUNCTURED_STACKS",
    ticks = 50,
    cap = 250,
  }, -- Punctured
  {
    sprite = id.Sprite.AIF_MAGIC_STANDARD_ICONS_59,
    varbit = "COMBATV2_TARGET_SIDE_PANEL_TARGET_CURSE",
    cause = "Curse",
    ticks = 102,
    untracked = true,
  },
  { sprite = id.Sprite.AIF_MAGIC_STANDARD_ICONS_45, cause = "Stagger", ticks = 100, untracked = true },
  {
    sprite = id.Sprite.AIF_MAGIC_STANDARD_ICONS_57,
    untracked = true, -- Confuse
    causes = {
      Confuse = 100,
      ["Smoke Rush"] = 17,
      ["Smoke Burst"] = 17,
      ["Smoke Blitz"] = 17,
      ["Smoke Barrage"] = 17,
    },
  },
  {
    sprite = id.Sprite.AIF_MAGIC_STANDARD_ICONS_58,
    untracked = true, -- Weaken
    causes = {
      Weaken = 100,
      ["Shadow Rush"] = 17,
      ["Shadow Burst"] = 17,
      ["Shadow Blitz"] = 17,
      ["Shadow Barrage"] = 17,
    },
  },
  {
    sprite = id.Sprite.COMBAT_ICON_BUFF_11,
    untracked = true, -- Stun Immune
    varbit = "COMBATV2_TARGET_SIDE_PANEL_TARGET_STUN_IMMUNE",
  },
  {
    sprite = id.Sprite.PRAYER_ICON_CURSES_7,
    untracked = true, -- Sap Magic Attack
    varbit = "COMBATV2_TARGET_SIDE_PANEL_MAGIC_CURSE",
  },
  {
    sprite = id.Sprite.COMBAT_ABILITY_ICON_CONSTITUTION_STORM_SHARDS,
    untracked = true,
    varbit = "COMBATV2_TARGET_SIDE_PANEL_TARGET_STORM_SHARDS",
    count = "COMBATV2_STORM_SHARD_STACKS_TARGET",
  },
  {
    sprite = ids.item(id.Obj.ABYSSALS_ABYSSAL_WHIP_NEW),
    ticks = 15,
    cap = 50,
    untracked = true, -- Abyssal Parasite
    varbit = "COMBATV2_TARGET_SIDE_PANEL_TARGET_ABYSSAL_PARASITE",
    count = "COMBATV2_ABYSSAL_PARASITE_STACKS_TARGET",
  },
  -- Base hit chance increased, which shares its icon with the black stone arrows' debuff.
  {
    sprite = id.Sprite.COMBAT_ICON_BUFF_21,
    count = "COMBATV2_AFFINITY_DEBUFF_STACKS",
    untracked = true,
    causes = { Backstab = 100, Obliterate = 100 },
  },
  {
    sprite = id.Sprite.COMBAT_ICON_BUFF_21,
    untracked = true,
    count = "COMBATV2_TARGET_SIDE_PANEL_TARGET_DUNGEON_ULTHVEN_ARROW_DEBUFF",
  },
}

-- The rows whose sprite or item the client has.
local known = {}
for _, debuff in ipairs(debuffs) do
  if debuff.sprite ~= nil then
    known[#known + 1] = debuff
  end
end

return known
