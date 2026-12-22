-- The buffs and debuffs on the HUD: the rows for combat buffs, upkeep buffs and the debuffs on the player and the
-- target, and the custom buff groups.
local adapter = require("src/adapter")
local auralists = require("src/auralists")
local buffgroups = require("src/buffgroups")
local buffstyle = require("src/buffstyle")
local showrules = require("src/showrules")
local spirits = require("src/spirits")
local view = require("src/view")

local buffhud = {}

local NONE = {}
-- The buff bars' reads while no module wants them.
local NO_READS = { buffs = {}, debuffs = {} }

-- The src/modules module each row shows under. The upkeep row also shows under Missing buffs, holding only the
-- missing tiles while the Buff rows module is off.
local ROW_MODULES = {
  combatBuffs = "buffRows",
  upkeepBuffs = "buffRows",
  playerDebuffs = "playerDebuffs",
  targetDebuffs = "targetDebuffs",
}

-- The colour of a buff's bar while its row colours bars per buff or by combat style: the buff's own, saved under
-- entry where a custom group holds it by an ability key, else by style its style's, else nil for the row's colour.
local function barColour(saved, sprite, colourBy, entry)
  local own = saved.auraColour(entry or sprite)
  if own ~= nil or colourBy ~= "style" then
    return own
  end
  local style = buffstyle.of(sprite, saved.auraRule("buffs", sprite))
  return style and saved.styleColour(style)
end

-- Adds a row to elements for each of view.AURA_STYLES, on hud. deps: { saved = src/settings, on and wants = the
-- src/modules tables main.lua refills, elements = the HUD's elements by name, tooltip = src/tooltip, info(sprite)
-- naming an icon, abilities = src/abilities, combat = src/combathud, buffs = a src/auras tracker, effects = a
-- src/targeteffects tracker, rules() = what src/showrules checks against, adopt(element) readying one made after load
-- }. Returns the functions below, with groups = src/buffgroups.
function buffhud.create(hud, deps)
  local saved, on, wants, elements = deps.saved, deps.on, deps.wants, deps.elements
  local buffs, effects, combat, book = deps.buffs, deps.effects, deps.combat, deps.abilities.book
  local rules = nil

  local function row(style)
    return view.auraRow(hud, style, deps.tooltip, deps.info, function(...)
      return barColour(saved, ...)
    end)
  end
  for name, style in pairs(view.AURA_STYLES) do
    elements[name] = row(style)
  end
  -- Each made as it gets its first buff.
  local groups = buffgroups.create({
    elements = elements,
    saved = saved,
    create = function(name, record)
      return deps.adopt(row({ name = name, align = "left", kind = "Buff", own = record }))
    end,
  })

  -- Each kind's sorted order as { [sprite] = position }, rebuilt only after a saved choice changes.
  local ranks = nil
  local ranksVersion = nil
  local function rank(kind)
    if ranksVersion ~= saved.auraVersion() then
      local choices = { target = saved.tracked("target"), player = saved.tracked("player") }
      ranks = auralists.ranks(auralists.groups(saved.auras(), choices, saved.orders()))
      ranksVersion = saved.auraVersion()
    end
    return ranks[kind]
  end

  -- What the rows show: tracked debuffs in their sorted order, the buffs while the Buff rows module is on, and Keep
  -- up and missing family tiles. update refills the rest.
  local filters = {
    tracked = function(kind, sprite)
      return auralists.tracked(kind, saved.tracked(kind), sprite)
    end,
    -- A buff whose time a cooldown icon shows leaves the rows when that icon's bar says so.
    shows = function(kind, sprite)
      return not (kind == "buffs" and combat.hidden[sprite])
        and showrules.weaponPasses(saved.auraRule(kind, sprite), rules)
    end,
    rank = rank,
  }

  -- Where the custom groups find what they hold.
  local sources = {
    buff = buffs.buff,
    ability = function(key)
      return deps.abilities.tracker.buff(key, buffs.buff)
    end,
    player = buffs.debuff,
    target = combat.targetDebuff,
  }

  local s = { groups = groups }

  -- Reads the game's buff and debuff bars while something shows what they hold, saving each icon seen for the Buffs
  -- page, which saves only a new one. Runs once a server tick, before update.
  function s.read()
    local reads = (wants.auras or combat.readsBuffs()) and adapter.auraReads() or NO_READS
    for _, found in ipairs(buffs.onTick(reads)) do
      saved.learnAura(found.sprite, found.category)
      saved.seeBuff(found.sprite)
    end
    for _, read in ipairs(reads.debuffs) do
      saved.seeDebuff("player", read.sprite)
    end
  end

  -- Redraws each row and each custom group, and empties each row whose module is off. Returns whether a row's bounds
  -- changed.
  function s.update()
    local asBars = saved.appearance().auraBars
    local onTarget = combat.onTarget()
    local conjures = 0
    for _, spirit in ipairs(spirits.LIST) do
      conjures = conjures + (book.unlocked(spirit.conjure) and 1 or 0)
    end
    buffs.setConjures(conjures)
    filters.buffs = on.buffRows
    filters.keepUp = on.missingBuffs and saved.keepUp() or NONE
    filters.missing = on.missingBuffs and saved.missingBuffs() or nil
    filters.seen = saved.seenFamilies()
    rules = deps.rules()
    for _, sprite in ipairs(onTarget) do
      saved.seeDebuff("target", sprite)
    end
    local moved = false
    local timers, counts = effects.timers(), effects.debuffs().stacks
    for name, models in pairs(buffs.rows(saved.auras(), onTarget, filters, timers, counts)) do
      local shown = on[ROW_MODULES[name]] or name == "upkeepBuffs" and on.missingBuffs
      elements[name].inUse = shown
      moved = elements[name].update(shown and models or NONE, asBars, saved.auraTimers(name)) or moved
    end
    return groups.update(sources, asBars, on.buffRows) or moved
  end

  -- Drains the timer bars, each logic tick, since seconds after the server tick and seconds after the last.
  function s.step(since, seconds)
    for name in pairs(view.AURA_STYLES) do
      elements[name].step(since, seconds)
    end
    groups.step(since)
  end

  return s
end

return buffhud
