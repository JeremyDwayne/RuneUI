-- The debuffs each debuff row tracks by default, and the Buffs page's groups. Pure: settings supplies the
-- saved choices.
local editor = require("src/editor")
local util = require("src/util")

local auralists = {}

local indexOf = util.indexOf

-- The sprites given, in order, without those the client lacks a name for, which resolve to nil.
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

-- Debuffs a player applies to the target and keeps up or times, by sprite, most important first.
auralists.TARGET_DEFAULTS = sprites(
  id.Sprite.AIF_MAGIC_STANDARD_ICONS_63, -- Vulnerability
  id.Sprite.BUFF_ICON_NECROMANCY_INVOKE_DEATH, -- Death Mark
  id.Sprite.BUFF_ICON_NECROMANCY_BLOATED, -- Bloated
  id.Sprite.SPELL_ANCIENT_MAGICKS_ICON_SMOKE_CLOUD, -- Smoke Cloud
  id.Sprite.DEBUFF_ICON_NECROMANCY_HAUNTED, -- Haunted
  id.Sprite.COMBAT_ABILITY_ICON_MELEE_DISMEMBER, -- Dismember
  id.Sprite.COMBAT_ABILITY_ICON_MELEE_SLAUGHTER, -- Slaughter
  id.Sprite.AIF_ATTRIB_ATTACK_ICONS_1_6, -- Slaughter
  id.Sprite.COMBAT_ABILITY_ICON_MELEE_MASSACRE, -- Massacre
  id.Sprite.AIF_ATTRIB_ATTACK_ICONS_1_10, -- Massacre
  id.Sprite.COMBAT_ABILITY_ICON_MAGIC_COMBUST, -- Combust
  id.Sprite.COMBAT_ABILITY_ICON_MAGIC_CORRUPTION_BLAST, -- Corruption Blast
  id.Sprite.COMBAT_ABILITY_ICON_RANGED_CORRUPTION_SHOT, -- Corruption Shot
  id.Sprite.SWORLDS_ICON_01_EXPLOSIVE_72PX, -- Soulfire
  id.Sprite.COMBAT_ICON_BUFF_10, -- Stunned
  id.Sprite.AIF_MAGIC_STANDARD_ICONS_60, -- Bound
  id.Sprite.DEBUFF_ICON_NECROMANCY_SHATTERING_BONES, -- Shattering bones
  id.Sprite.AIF_ATTRIB_STRENGTH_ICONS_1_11, -- Pulverised
  id.Sprite.AIF_MAGIC_STANDARD_ICONS_39, -- Enfeeble
  id.Sprite.DEBUFF_ICON_EGWD_FUL_BOSS_MELEE_SEARED, -- Flamebound Rival
  id.Sprite.COMBAT_ABILITY_ICON_MAGIC_CHAIN_GREATER, -- Greater Chain
  id.Sprite.COMBAT_ABILITY_ICON_MAGIC_CHAIN, -- Chain
  id.Sprite.AIF_ATTRIB_DEFENCE_ICONS_1_7, -- Debilitate
  id.Sprite.DEBUFF_ICON_POISONED, -- Poisoned
  id.Sprite.DEBUFF_ICON_BIK_EVOLVING_TOXIN, -- Evolving Toxin
  id.Sprite.COMBAT_ICON_BUFF_26 -- Punctured
)

-- Debuffs on the player that call for a reaction, by sprite or minus an item id, most important first.
auralists.PLAYER_DEFAULTS = sprites(
  id.Sprite.COMBAT_ICON_BUFF_10, -- Stunned
  id.Sprite.AIF_MAGIC_STANDARD_ICONS_60, -- Bound
  id.Sprite.AIF_MAGIC_LUNAR_ICONS_13, -- Frozen
  id.Sprite.INVENTION_ICON_PERKS_ATHEISTS, -- Protection prayers disabled
  id.Sprite.DEBUFF_ICON_COMBAT_ADRENALINE_REDUCED, -- Enervated
  id.Sprite.DEBUFF_ICON_POISONED, -- Poisoned
  id.Sprite.COMBAT_ABILITY_ICON_MELEE_DISMEMBER, -- Bleeding and NPC bleeds
  id.Sprite.EGWD_ICON_BUFF_WEN_BOSS_FREEZING_STACK, -- Freezing Blood
  id.Sprite.REXKINGS_BUFF_ICONS_2, -- Hoary Chill, Frostbite
  id.Sprite.AIF_ATTRIB_MAGIC_ICONS_1_4, -- Flames of Zamorak, Shadow Tear
  id.Sprite.DEBUFF_ICON_EGWD_INFERNUS_CHOKING, -- Choking
  id.Sprite.BUFF_ICON_AMASCUT_BOSS_APMEKEN, -- Apmeken's Burden
  id.Sprite.COMBAT_ICON_BUFF_32, -- Corruption, Corrupted
  id.Sprite.COMBAT_ICON_BUFF_15, -- Red virus
  id.Sprite.COMBAT_ICON_BUFF_16, -- Green virus
  id.Sprite.COMBAT_ICON_BUFF_33, -- Blue virus
  id.Sprite.COMBAT_ICON_BUFF_17, -- Telos viruses
  id.Sprite.COMBAT_BUFF_ICON_WATER_BOSS_DRENCHED_27PX, -- Drenched
  id.Sprite.COMBAT_ICON_BUFF_31, -- Searing Pain, Soul drained
  id.Sprite.COMBAT_BUFF_ICON_PURPLE_40PX, -- Blight
  id.Sprite.COMBAT_BUFF_ICON_RED_40PX, -- Withering
  id.Sprite.DEBUFF_ICON_DRAGONFIRE, -- Geothermal Burn
  id.Sprite.REXKINGS_BUFF_ICONS_3, -- Corrosion
  id.Sprite.RS3_RAID1_BOSS_ICONS_0, -- Bitten
  id.Sprite.RS3_RAID1_BOSS_ICONS_1, -- Fatigued
  id.Sprite.RS3_ICON_SKILL_BUFF_7, -- Attack Stat Reduced
  id.Sprite.RS3_ICON_SKILL_BUFF_8, -- Strength Stat Reduced
  id.Sprite.RS3_ICON_SKILL_BUFF_9, -- Defence Stat Reduced
  id.Sprite.RS3_ICON_SKILL_BUFF_10, -- Ranged Stat Reduced
  id.Sprite.RS3_ICON_SKILL_BUFF_12, -- Magic Stat Reduced
  id.Sprite.RS3_ICON_SKILL_BUFF_13, -- Stat Reduced
  id.Sprite.DEBUFF_ICON_NECROMANCY_SKILL, -- Necromancy Stat Reduced
  id.Obj.DIV_SIGN_LIFE and -id.Obj.DIV_SIGN_LIFE, -- Sign of life, which the debuff bar shows as its item
  id.Sprite.DEBUFF_ICON_RESURRECTION_SICKNESS -- Resurrection Sickness
)

-- { [sprite] = position } for a list of sprites.
local function positions(list)
  local out = {}
  for i, sprite in ipairs(list) do
    out[sprite] = i
  end
  return out
end

-- Each debuff kind's defaults as { [sprite] = importance }.
local DEFAULTS = { target = positions(auralists.TARGET_DEFAULTS), player = positions(auralists.PLAYER_DEFAULTS) }
local CATEGORIES = { "combat", "upkeep", "hidden" }

-- Whether a debuff row of kind, "target" or "player", shows sprite. choices: settings' { [tostring(sprite)] =
-- true | false | "seen" }; a sprite seen but never chosen, or never seen, takes its default.
function auralists.tracked(kind, choices, sprite)
  local choice = choices[tostring(sprite)]
  if type(choice) == "boolean" then
    return choice
  end
  return DEFAULTS[kind][sprite] ~= nil
end

-- The sprites of set in display order: by position in saved, then by position in defaults, then by id.
local function ordered(set, saved, defaults)
  local savedAt = positions(saved or {})
  local list = {}
  for sprite in pairs(set) do
    list[#list + 1] = sprite
  end
  local huge = math.huge
  table.sort(list, function(a, b)
    local sa = savedAt[a] or huge
    local sb = savedAt[b] or huge
    if sa ~= sb then
      return sa < sb
    end
    local da = defaults[a] or huge
    local db = defaults[b] or huge
    if da ~= db then
      return da < db
    end
    return a < b
  end)
  return list
end

-- The sprites of order that set holds, in order.
local function filter(order, set)
  local list = {}
  for _, sprite in ipairs(order) do
    if set[sprite] then
      list[#list + 1] = sprite
    end
  end
  return list
end

-- The Buffs page's groups, each a list of sprites in display order. categories: settings' buff rows by
-- tostring(sprite). choices: { target, player }, each settings' tracked choices. orders: { buffs, target,
-- player }, each a kind's saved order, any of them nil. Returns { combat, upkeep, hidden, target = { tracked,
-- untracked }, player = { tracked, untracked }, order = { buffs, target, player } }: a debuff kind lists every
-- sprite seen or on its defaults, and order holds each kind's full display order.
function auralists.groups(categories, choices, orders)
  local groups = { order = {} }
  local members = {}
  local all = {}
  for _, name in ipairs(CATEGORIES) do
    members[name] = {}
  end
  for key, category in pairs(categories) do
    local sprite = tonumber(key)
    if members[category] ~= nil then
      members[category][sprite] = true
      all[sprite] = true
    end
  end
  groups.order.buffs = ordered(all, orders.buffs, {})
  for _, name in ipairs(CATEGORIES) do
    groups[name] = filter(groups.order.buffs, members[name])
  end
  for kind, defaults in pairs(DEFAULTS) do
    local tracked = {}
    local untracked = {}
    local seen = {}
    local function place(sprite)
      seen[sprite] = true
      if auralists.tracked(kind, choices[kind], sprite) then
        tracked[sprite] = true
      else
        untracked[sprite] = true
      end
    end
    for sprite in pairs(defaults) do
      place(sprite)
    end
    for key in pairs(choices[kind]) do
      place(tonumber(key))
    end
    local order = ordered(seen, orders[kind], defaults)
    groups.order[kind] = order
    groups[kind] = { tracked = filter(order, tracked), untracked = filter(order, untracked) }
  end
  return groups
end

-- { buffs, target, player }, each { [sprite] = position } in that kind's display order, from groups(...).
function auralists.ranks(groups)
  return {
    buffs = positions(groups.order.buffs),
    target = positions(groups.order.target),
    player = positions(groups.order.player),
  }
end

-- Dropping sprite on target, a src/editor dropTarget result, in list, the group under the cursor in display
-- order. order is the kind's full display order. Returns { order, other }: the kind's new order, and for a
-- swap the sprite it traded places with, which takes sprite's old group. Returns nil for a drop that leaves
-- sprite where it is or lands on no icon.
function auralists.drop(order, list, sprite, target)
  local action = editor.dropAction(list, sprite, target)
  if action == nil then
    return nil
  end
  local out = {}
  for i, s in ipairs(order) do
    out[i] = s
  end
  if action.op == "swap" then
    local a = indexOf(out, sprite)
    local b = indexOf(out, action.other)
    out[a], out[b] = action.other, sprite
    return { order = out, other = action.other }
  end
  local rest = {}
  for _, s in ipairs(list) do
    if s ~= sprite then
      rest[#rest + 1] = s
    end
  end
  if #rest == 0 then
    return { order = out }
  end
  table.remove(out, indexOf(out, sprite))
  local before = rest[action.index]
  if before ~= nil then
    table.insert(out, indexOf(out, before), sprite)
  else
    table.insert(out, indexOf(out, rest[#rest]) + 1, sprite)
  end
  return { order = out }
end

return auralists
