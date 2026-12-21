-- The combat style a buff belongs to, for buff bars coloured by style: from the ability its src/catalog row names,
-- else from a weapons rule that shows it with one style only. Pure.
local catalog = require("src/catalog")
local showrules = require("src/showrules")

local buffstyle = {}

-- The style of an ability struct's skill, by the word after COMBATV2_ABILITY_.
local SKILLS = {
  MAGIC = "magic",
  RANGED = "ranged",
  MELEE = "melee",
  ATTACK = "melee",
  STRENGTH = "melee",
  NECROMANCY = "necromancy",
  DEFENCE = "defensive",
}

-- Each catalog sprite's style, where its struct names one.
local BY_SPRITE = {}
for _, list in ipairs({ catalog.rows, catalog.names }) do
  for _, row in ipairs(list) do
    local skill = row.struct and row.struct:match("^COMBATV2_ABILITY_(%u+)_")
    local found = skill and SKILLS[skill]
    if found ~= nil and BY_SPRITE[row.sprite] == nil then
      BY_SPRITE[row.sprite] = found
    end
  end
end

-- The style of the buff under sprite, "magic", "ranged", "melee", "necromancy" or "defensive", or nil. rule, its
-- src/showrules rule or nil, names the style when the catalog does not and it ticks exactly one.
function buffstyle.of(sprite, rule)
  local found = BY_SPRITE[sprite]
  if found ~= nil or rule == nil or rule.styles == nil then
    return found
  end
  local only = nil
  for _, name in ipairs(showrules.STYLES) do
    if rule.styles[name] then
      if only ~= nil then
        return nil
      end
      only = name
    end
  end
  return only
end

return buffstyle
