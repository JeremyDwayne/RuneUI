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

-- What an effect is called from text, its struct's name: the name in it, or the first sentence of one that only
-- describes, without the mark it ends on. "Wise - Grants you extra experience." gives "Wise".
local function effectName(text)
  local name = util.plain((icons.split(text)))
  return name:match("^(.-)%. ") or name:gsub("[.:;]$", "")
end

-- An index of what icons are called. catalog holds { names, kinds, structs } as src/data/catalog does, and client
-- { spriteName(sprite), itemName(objID), describe(struct name), structName(struct name) }, each giving a string or nil.
-- effect(kind, sprite) gives the name of the struct the game last showed an icon for, or nil. Returns { info }:
-- info(sprite, kind) gives { name, info }, each nil when nothing supplies it, and the same table on every ask. An icon
-- takes the name of its effect or of its kind, "buffs", "player" or "target", in the catalog, then what the game calls
-- the effect, then any name the catalog has for it, as one asked for with no kind does.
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

  -- The name and description source gives, either of them nil or blank for none.
  local function read(source)
    if type(source) == "number" then
      return label(source)
    elseif type(source) == "string" then
      return effectName(client.structName(source) or ""), client.describe(source)
    elseif source.struct ~= nil then
      return source.name, client.describe(source.struct)
    end
    return source.name, source.info
  end

  function index.info(sprite, kind)
    local struct = kind and effect(kind, sprite)
    local source = struct and catalog.structs[struct]
      or kind and catalog.kinds[kind][sprite]
      or struct
      or catalog.names[sprite]
      or sprite
    local entry = cache[source]
    if entry == nil then
      local name, info = read(source)
      entry = { name = name ~= "" and name or nil, info = info }
      cache[source] = entry
    end
    if entry.name == nil and type(source) == "string" then
      return index.info(sprite)
    end
    return entry
  end

  return index
end

return icons
