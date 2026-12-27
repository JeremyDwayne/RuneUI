-- Names buff and debuff icons for tooltips and the Buffs and debuffs page. An icon takes its src/data/catalog name, or
-- the game's name for the effect its bar showed it for. With neither, an item icon, minus its item id, takes the item's
-- name, and a sprite a label made from its config name, such as "Ancient Magicks 31", which rarely says what it is. A
-- blank name is none. The description is the game's own, read from the struct on the first ask, or the catalog's line
-- for an icon with no struct. Pure: src/game/adapter supplies the client lookups.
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

-- The most words an item's effect has in its name. One with more only describes.
local MOST_WORDS = 5

-- What an effect is called from text, its struct's name, and whether that is a sentence: the name in it, without the
-- mark or "Active" it ends on, or the first sentence of one that only describes. "Wise - Grants you extra experience."
-- gives "Wise".
local function effectName(text)
  local name = util.plain((icons.split((text:gsub("<col=%x+>", "")))))
  name = name:match("^(.-)%. ") or name:gsub("[.:;]$", "")
  if select(2, name:gsub("%S+", "")) > MOST_WORDS then
    return name, true
  end
  return (name:gsub(" [Aa]ctive$", "")), false
end

-- An index of what icons are called. catalog is src/data/catalog's { names, kinds, structs }, and client
-- { spriteName(sprite), itemName(objID), describe(struct name), structName(struct name) }, each a string or nil.
-- effect(kind, sprite) gives the struct name of the effect the game last showed an icon for, or nil. Returns { info }:
-- info(sprite, kind) gives { name, info, unit }, unit being a catalog row's, each nil for none, the same table each
-- time. The name is the effect's, in the catalog or else the game, then the catalog's for the icon as that kind,
-- "buffs", "player" or "target", then the item's, then the game's sentence for the effect, then the catalog's for any
-- kind.
function icons.index(catalog, client, effect)
  -- What info gives, by where it came from: a catalog entry, a struct's name or an icon's own sprite.
  local cache = {}
  local index = {}

  local function label(sprite)
    if sprite < 0 then
      local item = client.itemName(-sprite)
      return item and (item:gsub(" %(%d+%)$", "")) or nil
    end
    return icons.spriteLabel(client.spriteName(sprite) or "")
  end

  -- The name and description source gives, either of them nil or blank for none, and whether the name is a sentence.
  local function read(source)
    if type(source) == "number" then
      return label(source)
    elseif type(source) == "string" then
      local name, sentence = effectName(client.structName(source) or "")
      return name, client.describe(source), sentence
    elseif source.struct ~= nil then
      return source.name, client.describe(source.struct)
    end
    return source.name, source.info
  end

  -- What source gives, read on the first ask.
  local function entryOf(source)
    local entry = cache[source]
    if entry == nil then
      local name, info, sentence = read(source)
      local unit = type(source) == "table" and source.unit or nil
      entry = { name = name ~= "" and name or nil, info = info, sentence = sentence, unit = unit }
      cache[source] = entry
    end
    return entry
  end

  function index.info(sprite, kind)
    local struct = kind and effect(kind, sprite)
    local shown = struct and entryOf(catalog.structs[struct] or struct)
    if shown and shown.name ~= nil and not shown.sentence then
      return shown
    end
    local known = kind and catalog.kinds[kind][sprite]
    if known then
      return entryOf(known)
    end
    local own = entryOf(catalog.names[sprite] or sprite)
    local described = shown and shown.name ~= nil and (sprite > 0 or own.name == nil)
    return described and shown or own
  end

  return index
end

return icons
