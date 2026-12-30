-- Finds abilities, buffs, debuffs, items, pictures, windows and settings by name, for src/options/finder. A row is {
-- name, source, key or sprite }: source is the group that lists it, and key or sprite what picking it picks. Its cause,
-- subtitle and info, when it has them, are searched too, and its order is its place in its group, if not by name. A
-- query also finds what a nickname, or a g before an ability's name, stands for. Pure.
local util = require("src/lib/util")

local search = {}

-- The group that lists every row.
search.ALL = "All"
-- The groups of buffs and debuffs, before the bosses.
search.GROUPS = {
  "Potions",
  "Incense and powders",
  "Books",
  "Abilities",
  "Necromancy",
  "Magic",
  "Ranged",
  "Melee",
  "Defensives",
  "Any style",
  "General",
  "Cooldowns",
  "Weapons and items",
  "Perks and relics",
  "Familiars",
  "Prayers",
  "Curses",
  "Items",
  "Skilling",
}
-- The short names players use, each with the name it stands for.
local NICKNAMES = {
  ags = "armadyl godsword",
  bgs = "bandos godsword",
  bolg = "bow of the last guardian",
  ecb = "eldritch crossbow",
  eof = "essence of finality",
  fsoa = "fractured staff of armadyl",
  ingen = "ingenuity of the humans",
  sgb = "seren godbow",
  sgs = "saradomin godsword",
  zgs = "zamorak godsword",
}
-- Fewest characters a query needs before rows marked findOnly, such as an ability's lesser form, match.
search.FIND_ONLY = 3
-- The most items a query lists.
search.MOST_ITEMS = 200

-- The name query, in lower case, stands for: a nickname's, or for g and a word the greater ability's, such as gconc for
-- Greater Concentrated Blast. Any other query stands for itself.
local function meaningOf(query)
  local greater = #query >= 4 and query:sub(1, 1) == "g" and query:sub(1, 7) ~= "greater"
  return NICKNAMES[query] or greater and "greater " .. query:sub(2) or query
end

-- Returns says(text), whether text holds each word of query or the name it stands for, all in lower case.
function search.matcher(query)
  local meaning, words = meaningOf(query), {}
  for word in query:gmatch("%S+") do
    words[#words + 1] = word
  end
  return function(text)
    if text:find(meaning, 1, true) ~= nil then
      return true
    end
    for _, word in ipairs(words) do
      if text:find(word, 1, true) == nil then
        return false
      end
    end
    return true
  end
end

-- All that a query can find row by, in lower case.
local function textOf(row)
  local cause, subtitle, info = row.cause or "", row.subtitle or "", row.info or ""
  return (row.name .. "\n" .. row.source .. "\n" .. cause .. "\n" .. subtitle .. "\n" .. info):lower()
end

-- What a list shows once: an ability or an icon under one name, since picking any row of an icon picks the icon.
local function identity(row)
  return (row.key or row.sprite) .. ":" .. row.name:lower()
end

-- The rows that say each word of query, or the name it stands for, ignoring case. Each is there once for every source
-- it has: those whose name starts with the query first, then by name, and of one name those with an order first.
function search.find(rows, query)
  query = query:lower()
  local says, found, ids, starts = search.matcher(query), {}, {}, {}
  for _, row in ipairs(rows) do
    if (not row.findOnly or #query >= search.FIND_ONLY) and says(textOf(row)) then
      local place = row.order and ("%04d"):format(row.order) or row.source
      local id = row.name .. "\n" .. identity(row) .. "\n" .. place
      if starts[id] == nil then
        found[#found + 1] = row
        ids[row], starts[id] = id, row.name:lower():sub(1, #query) == query
      end
    end
  end
  table.sort(found, function(a, b)
    a, b = ids[a], ids[b]
    if starts[a] ~= starts[b] then
      return starts[a]
    end
    return a < b
  end)
  return found
end

local function byOrder(a, b)
  return a.order < b.order
end

-- The rows of found, as search.find gives them, that group lists, each once.
function search.inGroup(found, group)
  local rows, listed = {}, {}
  for _, row in ipairs(found) do
    local id = (group == search.ALL or group == row.source) and identity(row)
    if id and not listed[id] then
      listed[id] = true
      rows[#rows + 1] = row
    end
  end
  if group ~= search.ALL and rows[1] ~= nil and rows[1].order ~= nil then
    table.sort(rows, byOrder)
  end
  return rows
end

-- The groups that list any of found, as { name, count }: All, then those of order, then the rest by name.
function search.groups(found, order)
  local names, listed = {}, {}
  for _, row in ipairs(found) do
    if not listed[row.source] then
      listed[row.source] = true
      names[#names + 1] = row.source
    end
  end
  table.sort(names, function(a, b)
    local first, second = util.indexOf(order, a) or #order + 1, util.indexOf(order, b) or #order + 1
    if first ~= second then
      return first < second
    end
    return a < b
  end)
  table.insert(names, 1, search.ALL)
  local groups = {}
  for i, name in ipairs(names) do
    groups[i] = { name = name, count = #search.inGroup(found, name) }
  end
  return groups
end

-- The rows of kind in catalog, with one for each sprite of seen they lack, under General, or Any style for a debuff you
-- inflict. info(sprite) names it with its line, and one with no name is left out.
function search.withSeen(catalog, kind, seen, info)
  local rows, listed = {}, {}
  for _, row in ipairs(catalog) do
    if row.kind == kind then
      listed[row.sprite] = true
      rows[#rows + 1] = row
    end
  end
  local source = kind == "target" and "Any style" or "General"
  for _, sprite in ipairs(seen) do
    local about = info(sprite)
    if not listed[sprite] and about.name ~= nil and about.name ~= "" then
      rows[#rows + 1] = { sprite = sprite, name = about.name, info = about.info, source = source, kind = kind }
    end
  end
  return rows
end

return search
