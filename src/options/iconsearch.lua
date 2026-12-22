-- The search in src/options/iconeditor over every icon a tile can take: the abilities' and spells', the buffs' and
-- debuffs', and the named items src/game/adapter reads. Pure.
local search = require("src/options/search")

local iconsearch = {}

-- Fewest characters a query needs before items match, and the most items it lists.
local ITEMS_FROM = 3
local MOST_ITEMS = 200

-- The icons whose name holds query, in lower case, or what a nickname such as sgb stands for, those whose name starts
-- with it first: { sprite, name, kind } with kind "Ability", "Buff", "Debuff" or "Item", each sprite once. abilities
-- are src/track/abilitybook rows, buffs src/data/catalog rows and items a src/options/itemindex index or nil. An
-- empty query lists every ability and buff.
function iconsearch.find(query, abilities, buffs, items)
  query = search.NICKNAMES[query] or query
  local first, rest, seen = {}, {}, {}
  local function add(sprite, name, kind)
    local at = name:lower():find(query, 1, true)
    if at ~= nil and sprite ~= nil and not seen[sprite] then
      seen[sprite] = true
      local list = at == 1 and first or rest
      list[#list + 1] = { sprite = sprite, name = name, kind = kind }
    end
  end
  for _, row in ipairs(abilities) do
    add(row.sprite, row.name, "Ability")
    for _, form in ipairs(row.forms or {}) do
      add(form.icon, form.name, "Ability")
    end
  end
  for _, row in ipairs(buffs) do
    add(row.sprite, row.name, row.kind == "buff" and "Buff" or "Debuff")
  end
  if items ~= nil and #query >= ITEMS_FROM then
    for _, item in ipairs(items.find(query, MOST_ITEMS)) do
      add(-item.id, item.name, "Item")
    end
  end
  return table.move(rest, 1, #rest, #first + 1, first)
end

return iconsearch
