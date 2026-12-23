-- What each tab of the options window's Buffs page lists, and how a change to its icons is saved. An icon is an
-- entry: a buff's or debuff's sprite, or on a custom buff group an ability's key or src/settings/savedauras' debuff
-- entry.
local auralists = require("src/track/auralists")
local editor = require("src/lib/editor")
local savedauras = require("src/settings/savedauras")
local style = require("src/settings/style")
local util = require("src/lib/util")

local bufftabs = {}

-- A tab's icon style: an appearance field and its choices, each with the value it saves, iconsOnly for one that shows
-- only while the row does not show as bars.
local AURA_ICONS =
  { { id = "plain", label = "Plain", value = false }, { id = "bars", label = "With bars", value = true } }
local AURA_ICONS_STYLE = { label = "Buff icons", field = "auraBars", choices = AURA_ICONS, iconsOnly = true }
local DEBUFF_EDGES = {}
for i, choice in ipairs(style.DEBUFF_EDGES) do
  DEBUFF_EDGES[i] = { id = choice.id, label = choice.label, value = choice.id }
end
local DEBUFF_EDGE_STYLE = { label = "Debuff border", field = "debuffEdge", choices = DEBUFF_EDGES }

-- The tabs in list order, each turned on or off by the src/data/modules module it names. Each of its groups lists the
-- entries src/track/auralists files under kind and value, and row names the HUD aura row it shows, whose size it sets
-- and whose + adds to it. find is what the tab's search lists. Display sets the icon style iconStyle and, with gameBar,
-- whether the game's own bars stay hidden, and Display and Labels set one of labelRows at a time, each an aura row with
-- its name in edit mode.
bufftabs.TABS = {
  {
    id = "buffs",
    label = "Buffs on you",
    module = "buffRows",
    find = { kind = "buff", empty = "Find a buff or boss" },
    iconStyle = AURA_ICONS_STYLE,
    gameBar = true,
    labelRows = { { id = "combatBuffs", label = "Combat buffs" }, { id = "upkeepBuffs", label = "Upkeep buffs" } },
    groups = {
      {
        label = "Combat buffs",
        note = "Above the cooldowns row",
        kind = "buff",
        value = "combat",
        row = "combatBuffs",
      },
      {
        label = "Upkeep buffs",
        note = "Below the player frame. K marks Keep up",
        kind = "buff",
        value = "upkeep",
        row = "upkeepBuffs",
      },
      { label = "Hidden", note = "Never shown", kind = "buff", value = "hidden", dim = true },
    },
  },
  {
    id = "player",
    label = "Debuffs on you",
    module = "playerDebuffs",
    find = { kind = "debuff", empty = "Find a debuff or boss" },
    iconStyle = DEBUFF_EDGE_STYLE,
    gameBar = true,
    labelRows = { { id = "playerDebuffs", label = "Player debuffs" } },
    groups = {
      {
        label = "Tracked",
        note = "Shown above the player frame",
        kind = "player",
        value = true,
        row = "playerDebuffs",
      },
      { label = "Not tracked", note = "Seen but not shown", kind = "player", value = false, dim = true },
    },
  },
  {
    id = "target",
    label = "You inflict",
    module = "targetDebuffs",
    find = { kind = "target", empty = "Find a debuff or ability" },
    iconStyle = DEBUFF_EDGE_STYLE,
    labelRows = { { id = "targetDebuffs", label = "Target debuffs" } },
    groups = {
      {
        label = "Tracked",
        note = "Shown above the target frame",
        kind = "target",
        value = true,
        row = "targetDebuffs",
      },
      { label = "Not tracked", note = "Seen but not shown", kind = "target", value = false, dim = true },
    },
  },
}
-- The tab whose groups are the rows an icon can be in, by the kind its settings save under.
bufftabs.BY_KIND = { buffs = bufftabs.TABS[1], player = bufftabs.TABS[2], target = bufftabs.TABS[3] }
-- The icon styles the tabs set between them.
bufftabs.ICON_STYLES = { AURA_ICONS_STYLE, DEBUFF_EDGE_STYLE }
-- The most groups a tab lists.
bufftabs.MAX_GROUPS = 3

-- The tab of the saved custom buff group, as a TABS entry with one group.
function bufftabs.custom(group)
  return {
    id = group.name,
    label = group.title,
    custom = true,
    find = { empty = "Find a buff, debuff or boss" },
    labelRows = { { id = group.name, label = group.title } },
    groups = {
      {
        label = group.title,
        note = "Placed in edit mode. K marks Keep up",
        kind = "custom",
        value = group.name,
        row = group.name,
      },
    },
  }
end

-- The entries the group def of a tab lists, from lists, src/track/auralists' groups.
function bufftabs.entries(saved, def, lists)
  if def.kind == "custom" then
    return saved.buffGroup(def.value).sprites
  end
  if def.kind == "buff" then
    return lists[def.value]
  end
  return def.value and lists[def.kind].tracked or lists[def.kind].untracked
end

-- The kind the settings of entry, in the group def, save under, "buffs", "target" or "player", and what they save by:
-- its icon, or an ability's key. A custom group's icon has the settings its own row's has.
function bufftabs.kindOf(def, entry)
  if def.kind == "custom" then
    return savedauras.kindOf(entry)
  end
  return def.kind == "buff" and "buffs" or def.kind, entry
end

-- The value of the BY_KIND group that holds a buff or debuff of kind, sprites being every icon it can show under, or
-- nil for a buff not seen yet.
function bufftabs.rowOf(saved, kind, sprites)
  for _, sprite in ipairs(sprites) do
    if kind ~= "buffs" then
      return auralists.tracked(kind, saved.tracked(kind), sprite)
    end
    local category = saved.auras()[tostring(sprite)]
    if category ~= nil then
      return category == "removed" and "hidden" or category
    end
  end
end

-- Whether the tab shows entry on the HUD: a buff in combat or upkeep, a tracked debuff, or one a custom group holds.
function bufftabs.shows(saved, tab, entry)
  if tab.custom then
    return util.indexOf(saved.buffGroup(tab.id).sprites, entry) ~= nil
  end
  if tab.id == "buffs" then
    local category = saved.auras()[tostring(entry)]
    return category == "combat" or category == "upkeep"
  end
  return auralists.tracked(tab.id, saved.tracked(tab.id), entry)
end

-- Puts entry in the group def or takes it out: hidden for a buff, untracked for a debuff.
function bufftabs.track(saved, def, entry, on)
  if def.kind == "custom" then
    saved.setInBuffGroup(def.value, entry, on)
  elseif def.kind == "buff" then
    -- Off a row a buff goes to Hidden, and off Hidden it is removed, kept off until tracked again.
    local category = def.value
    if not on then
      category = def.value ~= "hidden" and "hidden" or "removed"
    end
    saved.setAuraCategory(entry, category)
  else
    saved.setTracked(def.kind, entry, on)
  end
end

-- Puts the buff or debuff under sprite in def, a group of TABS.
function bufftabs.assign(saved, def, sprite)
  if def.kind == "buff" then
    saved.setAuraCategory(sprite, def.value)
  else
    saved.setTracked(def.kind, sprite, def.value)
  end
end

-- Moves entry within a custom group, whose entries are list, to target.
local function moveCustom(saved, def, entry, list, target)
  local action = editor.dropAction(list, entry, target)
  if action == nil then
    return false
  end
  local order = { table.unpack(list) }
  local from = util.indexOf(order, entry)
  if action.op == "swap" then
    local to = util.indexOf(order, action.other)
    order[from], order[to] = action.other, entry
  else
    table.remove(order, from)
    table.insert(order, math.min(action.index, #order + 1), entry)
  end
  saved.setBuffGroupOrder(def.value, order)
  return true
end

-- Drops entry of the group from on target, a src/lib/editor drop target, in the group to, whose entries are list: it
-- joins that group there, or trades places and groups with the entry it lands on. orders is src/track/auralists'
-- order by kind. Returns whether it moved.
function bufftabs.move(saved, orders, entry, from, to, list, target)
  if from.kind == "custom" then
    return moveCustom(saved, from, entry, list, target)
  end
  local kind = bufftabs.kindOf(from)
  local moved = auralists.drop(orders[kind], list, entry, target)
  if moved == nil then
    return false
  end
  if to ~= from then
    if moved.other ~= nil then
      bufftabs.assign(saved, from, moved.other)
    end
    bufftabs.assign(saved, to, entry)
  end
  saved.setOrder(kind, moved.order)
  return true
end

return bufftabs
