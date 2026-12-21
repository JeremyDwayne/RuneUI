-- The combat style a buff belongs to, for buff bars coloured by style: from the ability or buff its src/catalog row
-- names, or the combat style a row gives as its source, else from a weapons rule that shows it with one style only.
-- Pure.
local catalog = require("src/catalog")
local showrules = require("src/showrules")

local buffstyle = {}

-- The style of a struct's skill, by the word after COMBATV2_ABILITY_, _BUFF_, _DEBUFF_ or _PASSIVE_, and of a row's
-- source.
local SKILLS = {
  MAGIC = "magic",
  RANGED = "ranged",
  MELEE = "melee",
  ATTACK = "melee",
  STRENGTH = "melee",
  NECROMANCY = "necromancy",
  NECRO = "necromancy",
  DEFENCE = "defensive",
}
local KINDS = { ABILITY = true, BUFF = true, DEBUFF = true, PASSIVE = true }

-- The style a catalog row names through its struct or source, or nil.
local function styleOf(row)
  local kind, skill = (row.struct or ""):match("^COMBATV2_(%u+)_(%u+)_")
  local found = KINDS[kind] and SKILLS[skill]
  return found or row.source and SKILLS[row.source:upper()]
end

-- Each catalog sprite's style, where a row names one.
local BY_SPRITE = {}
for _, list in ipairs({ catalog.rows, catalog.names }) do
  for _, row in ipairs(list) do
    local found = styleOf(row)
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
