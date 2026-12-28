-- The debuffs each debuff row tracks by default, the row a new buff joins, and what each built-in row holds and leaves
-- out, in order, as the HUD ranks them and the Buffs and debuffs page lists them. Pure: settings supplies the saved
-- choices.
local buffhomes = require("src/data/buffhomes")
local catalog = require("src/data/catalog")
local debuffs = require("src/data/debuffs")
local editor = require("src/lib/editor")
local id = require("src/data/gameids")
local ids = require("src/data/ids")
local util = require("src/lib/util")

local bufflists = {}

local indexOf = util.indexOf

-- The src/data/debuffs the target debuffs row shows by default, by sprite, most important first.
bufflists.TARGET_DEFAULTS = {}
for _, debuff in ipairs(debuffs) do
  if not debuff.untracked then
    table.insert(bufflists.TARGET_DEFAULTS, debuff.sprite)
  end
end

-- Debuffs on the player that call for a reaction, then the cooldowns the game shows as one, by sprite or minus an item
-- id, most important first.
bufflists.PLAYER_DEFAULTS = ids.list(
  id.Sprite.COMBAT_ICON_BUFF_10, -- Stunned
  id.Sprite.AIF_MAGIC_STANDARD_ICONS_60, -- Bound
  id.Sprite.AIF_MAGIC_LUNAR_ICONS_13, -- Frozen
  id.Sprite.INVENTION_ICON_PERKS_ATHEISTS, -- Protection prayers disabled
  id.Sprite.DEBUFF_ICON_COMBAT_ADRENALINE_REDUCED, -- Enervated
  id.Sprite.DEBUFF_ICON_POISONED, -- Poisoned
  id.Sprite.COMBAT_ABILITY_ICON_MELEE_DISMEMBER, -- Bleeding and NPC bleeds
  id.Sprite.DEBUFF_ICON_BLEED, -- Haemorrhage, Afflicted Wound
  id.Sprite.DEBUFF_ICON_BLOOD_KNIGHT_BOSS_SANGUINE_STRIKE,
  id.Sprite.DEBUFF_ICON_BLOOD_KNIGHT_BOSS_EXSANGUINATED,
  id.Sprite.DEBUFF_ICON_BLOOD_KNIGHT_BOSS_ISOLATE,
  id.Sprite.DEBUFF_ICON_EXTREME_VULNERABILITY,
  id.Sprite.EGWD_ICON_BUFF_WEN_BOSS_FREEZING_STACK, -- Freezing Blood
  id.Sprite.REXKINGS_BUFF_ICONS_2, -- Hoary Chill, Frostbite
  id.Sprite.AIF_ATTRIB_MAGIC_ICONS_1_4, -- Flames of Zamorak, Shadow Tear
  id.Sprite.DEBUFF_ICON_EGWD_INFERNUS_CHOKING, -- Choking
  id.Sprite.BUFF_ICON_AMASCUT_BOSS_APMEKEN, -- Apmeken's Burden
  id.Sprite.QUEST_ICON_AMASCUT, -- Inner Darkness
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
  ids.item(id.Obj.HOTM_SLAYER_CREATURE_SLAYERGUIDE), -- Beastmaster Durzag's rage
  id.Sprite.AIF_ATTRIB_RANGED_ICONS_1_16, -- Trapped in mud
  id.Sprite.RS3_ICON_SKILL_BUFF_7, -- Attack Stat Reduced
  id.Sprite.RS3_ICON_SKILL_BUFF_8, -- Strength Stat Reduced
  id.Sprite.RS3_ICON_SKILL_BUFF_9, -- Defence Stat Reduced
  id.Sprite.RS3_ICON_SKILL_BUFF_10, -- Ranged Stat Reduced
  id.Sprite.RS3_ICON_SKILL_BUFF_12, -- Magic Stat Reduced
  id.Sprite.RS3_ICON_SKILL_BUFF_13, -- Stat Reduced
  id.Sprite.DEBUFF_ICON_NECROMANCY_SKILL, -- Necromancy Stat Reduced
  ids.item(id.Obj.DIV_SIGN_LIFE), -- Sign of life, which the debuff bar shows as its item
  id.Sprite.DEBUFF_ICON_RESURRECTION_SICKNESS, -- Resurrection Sickness
  id.Sprite.COMBAT_ICON_BUFF_1, -- Adrenaline potion cooldown
  ids.item(id.Obj.POW_VIAL_EMPTY), -- Powerburst cooldown
  ids.item(id.Obj.ATSEER_EXCALIBUR), -- Enhanced Excalibur's cooldown
  ids.item(id.Obj.NATURE_BOSS_PRAYER_RESTORER) -- Ancient elven ritual shard's cooldown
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
local DEFAULTS = { target = positions(bufflists.TARGET_DEFAULTS), player = positions(bufflists.PLAYER_DEFAULTS) }
local CATEGORIES = { "combat", "upkeep", "hidden" }

-- The row of each src/data/buffhomes buff that has one, by sprite.
local HOMES = {}
for _, buff in ipairs(buffhomes.LIST) do
  HOMES[buff.sprite] = buff.row ~= "hidden" and buff.row or nil
end

-- The row a buff joins when first seen, as a settings category: the one src/data/buffhomes has for it, else byTime, the
-- one its time left gives. A skilling buff, and one src/data/catalog lacks, such as an event's, is hidden unless
-- showsOthers, except one that shows as something the player wears, such as a book, which isWorn(objID) says. With
-- showsOthers a skilling buff joins the upkeep row, whatever its time, since many count charges or a percent.
function bufflists.firstRow(sprite, byTime, showsOthers, isWorn)
  local home, known = HOMES[sprite], catalog.names[sprite]
  if home ~= nil then
    return home
  elseif known ~= nil and known.skilling and showsOthers then
    return "upkeep"
  elseif showsOthers or known ~= nil and not known.skilling or sprite < 0 and isWorn(-sprite) then
    return byTime
  end
  return "hidden"
end

-- Whether a debuff row of kind, "target" or "player", shows sprite. choices: settings' { [tostring(sprite)] =
-- true | false | "seen" }; a sprite seen but never chosen, or never seen, takes its default.
function bufflists.tracked(kind, choices, sprite)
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

-- What the built-in rows hold and leave out, each a list of sprites in display order: { combat, upkeep, hidden, target
-- = { tracked, untracked }, player = { tracked, untracked }, order = { buffs, target, player } }. A kind of debuff
-- lists every sprite seen or on its defaults, and order holds each kind's full display order.
--
-- - categories is settings' buffCategories.
-- - choices is { target, player }, settings' tracked of each.
-- - orders is settings' orders, { buffs, target, player }, any of them nil.
function bufflists.build(categories, choices, orders)
  local lists = { order = {} }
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
  lists.order.buffs = ordered(all, orders.buffs, {})
  for _, name in ipairs(CATEGORIES) do
    lists[name] = filter(lists.order.buffs, members[name])
  end
  for kind, defaults in pairs(DEFAULTS) do
    local seen = {}
    for sprite in pairs(defaults) do
      seen[sprite] = true
    end
    for key in pairs(choices[kind]) do
      seen[tonumber(key)] = true
    end
    local order, tracked, untracked = ordered(seen, orders[kind], defaults), {}, {}
    for _, sprite in ipairs(order) do
      local list = bufflists.tracked(kind, choices[kind], sprite) and tracked or untracked
      list[#list + 1] = sprite
    end
    lists.order[kind], lists[kind] = order, { tracked = tracked, untracked = untracked }
  end
  return lists
end

-- { buffs, target, player }, each { [sprite] = position } in that kind's display order, from a bufflists.build result.
function bufflists.ranks(lists)
  return {
    buffs = positions(lists.order.buffs),
    target = positions(lists.order.target),
    player = positions(lists.order.player),
  }
end

-- Dropping sprite on target, a src/lib/editor dropTarget result, in list, the one under the cursor in display order.
-- order is the kind's full display order. Returns { order, other }: the kind's new order, and for a swap the sprite it
-- traded places with, which takes sprite's old list. Returns nil for a drop that leaves sprite where it is or lands on
-- no icon.
function bufflists.drop(order, list, sprite, target)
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

return bufflists
