-- The search behind the src/aurasearch popup: which sources list a query's matches, and the rows a source lists.
-- Rows are { sprite, name, struct, source, kind, cause, info, subtitle, key }, from src/catalog or src/abilitybook,
-- struct nil for an icon the catalog lacks, kind "buff" or "debuff" for one on you, "target" for one you inflict or
-- "ability", subtitle the line under a weapon special's weapon name and key an ability's cooldown key.
-- Each call takes one kind. Rows of one icon and one name, such as a boss's shared effect, which is a second row for
-- its struct, list once, since picking any of them picks the icon. Pure.
local util = require("src/util")

local search = {}

-- The Buffs page's sources before the bosses, in column order after All: the groups of effects on you, then the
-- styles of those you inflict.
search.GROUPS = {
  "General",
  "Prayers",
  "Curses",
  "Abilities",
  "Magic",
  "Ranged",
  "Melee",
  "Necromancy",
  "Any style",
  "Weapons and items",
}
-- Whether text, which can be nil, holds query, a lowercase string.
local function holds(text, query)
  return text ~= nil and text:lower():find(query, 1, true) ~= nil
end

-- Whether row's effect, source, cause, subtitle or own line holds query, or query is "".
local function matches(row, query)
  return query == ""
    or holds(row.name, query)
    or holds(row.source, query)
    or holds(row.cause, query)
    or holds(row.subtitle, query)
    or holds(row.info, query)
end

-- What a list shows once: an ability's key, or an icon under one name.
local function identity(row)
  return row.key or row.sprite .. ":" .. row.name:lower()
end

-- The catalog with each seen sprite it lacks for kind added to General, or to Any style for a debuff you
-- inflict, as name(sprite) names it with its line, leaving out a sprite with no name.
function search.withSeen(catalog, kind, seen, name)
  local listed = {}
  for _, row in ipairs(catalog) do
    if row.kind == kind then
      listed[row.sprite] = true
    end
  end
  local rows = { table.unpack(catalog) }
  local source = kind == "target" and "Any style" or "General"
  for _, sprite in ipairs(seen) do
    local named, info = name(sprite)
    if not listed[sprite] and named ~= nil and named ~= "" then
      listed[sprite] = true
      rows[#rows + 1] = { sprite = sprite, name = named, info = info, source = source, kind = kind }
    end
  end
  return rows
end

-- { name, count } for All, then each source with a row of kind matching query, ignoring case, in column order:
-- those order lists, then the rest by name.
function search.sources(rows, kind, query, order)
  query = query:lower()
  local counts = {}
  local all = 0
  local listed = {}
  for _, row in ipairs(rows) do
    local id = identity(row)
    if row.kind == kind and matches(row, query) then
      local inSource = row.source .. "\n" .. id
      if not listed[inSource] then
        listed[inSource] = true
        counts[row.source] = (counts[row.source] or 0) + 1
      end
      if not listed[id] then
        listed[id] = true
        all = all + 1
      end
    end
  end
  local out = {}
  for source, count in pairs(counts) do
    out[#out + 1] = { name = source, count = count }
  end
  table.sort(out, function(a, b)
    local ra = util.indexOf(order, a.name) or #order + 1
    local rb = util.indexOf(order, b.name) or #order + 1
    if ra ~= rb then
      return ra < rb
    end
    return a.name < b.name
  end)
  table.insert(out, 1, { name = "All", count = all })
  return out
end

-- The rows of kind that source lists and that match query, ignoring case, sorted by name, each a copy with
-- tracked set to isTracked(row). "All" lists every source.
function search.rows(rows, kind, source, query, isTracked)
  query = query:lower()
  local out = {}
  local listed = {}
  for _, row in ipairs(rows) do
    local id = identity(row)
    local shown = not listed[id] and (source == "All" or row.source == source)
    if row.kind == kind and shown and matches(row, query) then
      listed[id] = true
      local copy = {}
      for field, value in pairs(row) do
        copy[field] = value
      end
      copy.tracked = isTracked(row) == true
      out[#out + 1] = copy
    end
  end
  table.sort(out, function(a, b)
    if a.name ~= b.name then
      return a.name < b.name
    end
    return identity(a) < identity(b)
  end)
  return out
end

return search
