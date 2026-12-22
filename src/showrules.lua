-- When a cooldown bar, resource bar, buff or debuff shows: always, in combat or with a target, and with which
-- combat styles and hands. A rule is { show, styles, hands }: show a SHOWS id, styles a set of combat styles or
-- nil for every style, and hands a HANDS id. Pure.
local util = require("src/util")

local showrules = {}

showrules.STYLES = { "necromancy", "magic", "ranged", "melee" }
showrules.STYLE_LABELS = { necromancy = "Necromancy", magic = "Magic", ranged = "Ranged", melee = "Melee" }
showrules.SHOWS = {
  { id = "always", label = "Always" },
  { id = "combat", label = "In combat" },
  { id = "target", label = "With a target" },
  { id = "never", label = "Never" },
}
showrules.HANDS = {
  { id = "any", label = "Any" },
  { id = "two", label = "Two-handed" },
  { id = "dual", label = "Dual wield" },
}

local function idIn(list, value)
  for _, entry in ipairs(list) do
    if entry.id == value then
      return value
    end
  end
end

-- The styles a saved set holds, or nil when it is not a set or holds all of them.
local function readStyles(saved)
  if type(saved) ~= "table" then
    return nil
  end
  local styles, count = {}, 0
  for _, style in ipairs(showrules.STYLES) do
    if saved[style] == true then
      styles[style] = true
      count = count + 1
    end
  end
  return count < #showrules.STYLES and styles or nil
end

-- A new rule from a saved one, with anything missing or malformed showing always.
function showrules.read(saved)
  saved = util.tableOr(saved)
  return {
    show = idIn(showrules.SHOWS, saved.show) or "always",
    styles = readStyles(saved.styles),
    hands = idIn(showrules.HANDS, saved.hands) or "any",
  }
end

-- Whether rule shows with every style and any hands whenever its show allows.
function showrules.anyWeapon(rule)
  return rule.styles == nil and rule.hands == "any"
end

-- Whether rule shows with style ticked.
function showrules.hasStyle(rule, style)
  return rule.styles == nil or rule.styles[style] == true
end

-- A new rule with style ticked or not.
function showrules.withStyle(rule, style, on)
  local styles = {}
  for _, each in ipairs(showrules.STYLES) do
    styles[each] = showrules.hasStyle(rule, each)
  end
  styles[style] = on
  return showrules.read({ show = rule.show, styles = styles, hands = rule.hands })
end

-- A new rule with field, "show" or "hands", set to value.
function showrules.with(rule, field, value)
  local changed = { show = rule.show, styles = rule.styles, hands = rule.hands }
  changed[field] = value
  return showrules.read(changed)
end

local function labelOf(list, value)
  for _, entry in ipairs(list) do
    if entry.id == value then
      return entry.label
    end
  end
end

-- The styles rule ticks by name, such as "Magic, Melee", or nil with every style ticked.
function showrules.styleNames(rule)
  if rule.styles == nil then
    return nil
  end
  local names = {}
  for _, style in ipairs(showrules.STYLES) do
    if rule.styles[style] then
      names[#names + 1] = showrules.STYLE_LABELS[style]
    end
  end
  return #names == 0 and "No style" or #names == 1 and names[1] .. " only" or table.concat(names, ", ")
end

-- A few words on when rule shows, such as "In combat" or "Magic only", or nil when it always does.
function showrules.summary(rule)
  if rule.show ~= "always" then
    return labelOf(showrules.SHOWS, rule.show)
  end
  return showrules.styleNames(rule) or rule.hands ~= "any" and labelOf(showrules.HANDS, rule.hands) or nil
end

-- Whether two rules show at the same times.
function showrules.same(a, b)
  if a.show ~= b.show or a.hands ~= b.hands then
    return false
  end
  for _, style in ipairs(showrules.STYLES) do
    if showrules.hasStyle(a, style) ~= showrules.hasStyle(b, style) then
      return false
    end
  end
  return true
end

-- Whether the weapon worn passes rule. state is { style, hands }: the combat style and "two", "dual" or "one", each
-- nil until known, which passes.
function showrules.weaponPasses(rule, state)
  if state.style ~= nil and not showrules.hasStyle(rule, state.style) then
    return false
  end
  return rule.hands == "any" or state.hands == nil or state.hands == rule.hands
end

-- Whether rule shows now. state adds { inCombat, hasTarget, configuring } to the weapon: inCombat is nil until
-- known, which passes, and while configuring, with the options window or edit mode open, all but a never rule show.
function showrules.passes(rule, state)
  if rule.show == "never" then
    return false
  end
  if state.configuring then
    return true
  end
  if rule.show == "combat" and state.inCombat == false or rule.show == "target" and not state.hasTarget then
    return false
  end
  return showrules.weaponPasses(rule, state)
end

return showrules
