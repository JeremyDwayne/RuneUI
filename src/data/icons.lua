-- Names buff and debuff icons for tooltips and the Buffs and debuffs page. An icon takes its src/data/catalog name, an
-- item icon, minus its item id, the item's name, and any other sprite a label made from its sprite config name. A blank
-- name is none. The description is the game's own, read from the catalog's struct on the first ask, or the catalog's
-- line for an icon with no struct. Pure: src/game/adapter supplies the client lookups.
local util = require("src/lib/util")

local icons = {}

-- Combat style words that spriteLabel drops from the start of a label.
local STYLES = {
  ATTACK = true,
  COMBAT = true,
  CONSTITUTION = true,
  DEFENCE = true,
  MAGIC = true,
  MELEE = true,
  NECROMANCY = true,
  RANGED = true,
  STRENGTH = true,
}

-- A sprite config name as a title case label of the words after its first ICON, or nil when nothing is
-- left: DEBUFF_ICON_NECROMANCY_HAUNTED becomes "Haunted" and SPELL_ANCIENT_MAGICKS_ICON_SMOKE_CLOUD
-- becomes "Smoke Cloud".
function icons.spriteLabel(configName)
  local rest = configName:match("_ICON_(.*)$") or configName
  local words = {}
  for word in rest:gmatch("[^_]+") do
    if #words > 0 or not STYLES[word] then
      words[#words + 1] = util.sentence(word)
    end
  end
  return #words > 0 and table.concat(words, " ") or nil
end

-- A struct name of the form "Name<br>text", "Name - text" or "Name: text" as the name and the text, or the
-- whole name alone: "Drenched - Each stack slows you." gives "Drenched" and "Each stack slows you.". The text
-- starts with a capital. A colon splits only before text of four words or more, so "Imbue: Shadows" stays whole.
-- A <nbsp> tag reads as a space.
function icons.split(name)
  name = name:gsub("<nbsp>", " ")
  local short, rest = name:match("^(.-)<br>(.+)$")
  if short ~= nil then
    while rest:sub(1, 4) == "<br>" do
      rest = rest:sub(5)
    end
  else
    short, rest = name:match("^(.-) %- (.+)$")
  end
  if short == nil then
    short, rest = name:match("^(.-): (.+)$")
    if short ~= nil and select(2, rest:gsub("%S+", "")) < 4 then
      short = nil
    end
  end
  if short == nil or short == "" or rest == "" then
    return name
  end
  return short, (rest:gsub("^%l", string.upper))
end

-- names: the catalog's names, { [sprite] = { name, struct, info } }. client: { spriteName(sprite), itemName(objID),
-- describe(struct name) }, each returning a string or nil. Returns { info }: info(sprite) gives { name, info }, each
-- nil when nothing supplies it, and the same table on every ask.
function icons.index(names, client)
  local cache = {}
  local index = {}

  function index.info(sprite)
    local entry = cache[sprite]
    if entry ~= nil then
      return entry
    end
    entry = {}
    local known = names[sprite]
    if known ~= nil then
      entry.name = known.name
      if known.struct ~= nil then
        entry.info = client.describe(known.struct)
      else
        entry.info = known.info
      end
    elseif sprite < 0 then
      local item = client.itemName(-sprite)
      entry.name = item and (item:gsub(" %(%d+%)$", "")) or nil
    else
      entry.name = icons.spriteLabel(client.spriteName(sprite) or "")
    end
    if entry.name == "" then
      entry.name = nil
    end
    cache[sprite] = entry
    return entry
  end

  return index
end

return icons
