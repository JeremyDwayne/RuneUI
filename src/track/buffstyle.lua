-- The combat style a buff belongs to, for buff bars coloured by style: from the ability or buff its src/data/catalog
-- row names, or the combat style a row gives as its source, else from a weapons rule that shows it with one style
-- only. Pure.
local catalog = require("src/data/catalog")
local cooldowns = require("src/track/cooldowns")
local showrules = require("src/track/showrules")

local buffstyle = {}

-- The structs named by skill, as in COMBATV2_BUFF_MAGIC_, and the skill words of theirs no cooldown key starts with.
local KINDS = { ABILITY = true, BUFF = true, DEBUFF = true, PASSIVE = true }
local SKILLS = { NECRO = "necromancy", DEFENCE = "defensive" }

-- The style a catalog row names through its struct or source, or nil.
local function styleOf(row)
  local kind, skill = (row.struct or ""):match("^COMBATV2_(%u+)_(%u+)_")
  local found = KINDS[kind] and (cooldowns.STYLES[skill] or SKILLS[skill])
  return found or row.source and cooldowns.STYLES[row.source:upper()]
end

-- Each catalog sprite's style, from its first row that names one, else from its tooltip's name.
local BY_SPRITE = {}
for _, row in ipairs(catalog.rows) do
  BY_SPRITE[row.sprite] = BY_SPRITE[row.sprite] or styleOf(row)
end
for sprite, named in pairs(catalog.names) do
  BY_SPRITE[sprite] = BY_SPRITE[sprite] or styleOf(named)
end

-- The style of the buff under sprite, "magic", "ranged", "melee", "necromancy" or "defensive", or nil. rule, its
-- src/track/showrules rule or nil, names the style when the catalog does not and it ticks exactly one.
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
