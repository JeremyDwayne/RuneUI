-- The buffs and debuffs on the HUD: the rows for combat buffs, upkeep buffs and the debuffs on the player and the
-- target, and the custom buff groups. While the guided setup shows its sample fight, both draw src/track/samplefight in
-- place of what the game's bars hold, which are read and saved as ever.
local adapter = require("src/game/adapter")
local auralists = require("src/track/auralists")
local auras = require("src/track/auras")
local aurarows = require("src/data/aurarows")
local buffgroups = require("src/hud/buffgroups")
local buffstyle = require("src/track/buffstyle")
local samplefight = require("src/track/samplefight")
local savedauras = require("src/settings/savedauras")
local showrules = require("src/track/showrules")
local view = require("src/elements/view")

local buffhud = {}

local NONE = {}
-- The buff bars' reads while no module wants them.
local NO_READS = { buffs = {}, debuffs = {} }

-- The colour of a buff's bar while its row colours bars per buff or by combat style: the buff's own, saved under
-- entry where a custom group holds it by an ability key, else by style its style's, else nil for the row's colour.
local function barColour(saved, sprite, colourBy, entry)
  local own = saved.auraColour(entry or sprite)
  if own ~= nil or colourBy ~= "style" then
    return own
  end
  local style = buffstyle.of(sprite, saved.auraRule(savedauras.kindOf(entry or sprite)))
  return style and saved.styleColour(style)
end

-- Adds a row to elements for each of src/data/aurarows, on hud. deps: { saved = src/settings/settings, on and wants =
-- the src/data/modules tables main.lua refills, elements = the HUD's elements by name, tooltip = src/ui/tooltip,
-- info(sprite) naming an icon, abilities = src/hud/abilities, combat = src/hud/combathud, buffs = a src/track/auras
-- tracker, effects = a src/track/targeteffects tracker, plate = src/hud/targetplate, state = main.lua's { sample },
-- rules() = what src/track/showrules checks against, adopt(element) readying one made after load }. Returns the
-- functions below, with groups = src/hud/buffgroups.
function buffhud.create(hud, deps)
  local saved, on, wants, elements = deps.saved, deps.on, deps.wants, deps.elements
  local buffs, effects, combat, unlocked = deps.buffs, deps.effects, deps.combat, deps.abilities.unlocks
  local rules = nil
  -- What holds the sample fight's buffs and debuffs, and the tracker the rows and groups draw: it or the player's own.
  local sampled = auras.tracker()
  sampled.onTick(samplefight.AURAS)
  local drawn = buffs

  local function row(style)
    return view.auraRow(hud, style, deps.tooltip, deps.info, function(...)
      return barColour(saved, ...)
    end, function(sprite, entry)
      return saved.auraIcon(entry or sprite)
    end)
  end
  for _, entry in ipairs(aurarows) do
    elements[entry.name] = row(entry)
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
    -- A buff whose time a cooldown icon shows leaves the rows when that icon's bar says so, and one hidden from the
    -- rows keeps its missing tile only on the custom group that holds it.
    shows = function(kind, sprite)
      if kind == "buffs" then
        local grouped = on.buffRows and saved.auras()[tostring(sprite)] == "hidden" and saved.inBuffGroup(sprite)
        if combat.hidden[sprite] or grouped then
          return false
        end
      end
      return showrules.weaponPasses(saved.auraRule(kind, sprite), rules)
    end,
    rank = rank,
  }

  -- Where the custom groups find what they hold, and which of it to show, by the settings the rows' icons have.
  local sources = {
    shows = function(entry)
      return showrules.weaponPasses(saved.auraRule(savedauras.kindOf(entry)), rules)
    end,
    missing = function(entry)
      if not on.missingBuffs then
        return nil
      end
      if type(entry) == "string" then
        local sprite = deps.abilities.tracker.buffSprites(entry)[1]
        return sprite and auras.missing(sprite)
      end
      return drawn.down(entry) and auras.missing(entry) or nil
    end,
    buff = function(sprite)
      return drawn.buff(sprite)
    end,
    ability = function(key)
      return deps.abilities.tracker.buff(key, drawn.buff)
    end,
    player = function(sprite)
      return drawn.debuff(sprite)
    end,
    target = function(sprite)
      if drawn == sampled then
        return sampled.targetDebuff(sprite, samplefight.DEBUFFS, samplefight.DEBUFF_TIMERS)
      end
      return combat.targetDebuff(sprite)
    end,
  }

  local s = { groups = groups }

  -- Reads the game's buff and debuff bars while something shows what they hold, and gives them to take, a function of
  -- the tracker, saving each icon seen for the Buffs page, which saves only a new one.
  local function read(take)
    local reads = (wants.auras or combat.readsBuffs()) and adapter.auraReads() or NO_READS
    for _, found in ipairs(take(reads)) do
      saved.learnAura(found.sprite, found.category)
      saved.seeBuff(found.sprite)
    end
    for _, debuff in ipairs(reads.debuffs) do
      saved.seeDebuff("player", debuff.sprite)
    end
  end

  -- Runs once a server tick, before update.
  function s.read()
    read(buffs.onTick)
  end

  -- Runs before update when the game fills a slot between those reads.
  function s.refill()
    read(buffs.refill)
  end

  -- Redraws each row and each custom group, and empties each row whose module is off. Returns whether a row's bounds
  -- changed.
  function s.update()
    local asBars = saved.appearance().auraBars
    local onTarget = combat.onTarget()
    drawn = deps.state.sample and sampled or buffs
    drawn.setConjures(unlocked.spirits())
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
    if deps.state.sample then
      onTarget, timers, counts = samplefight.DEBUFFS, samplefight.DEBUFF_TIMERS, nil
      filters.seen = samplefight.FAMILIES
    end
    local rows = drawn.rows(saved.auras(), onTarget, filters, timers, counts)
    for _, entry in ipairs(aurarows) do
      local name = entry.name
      -- The upkeep row also shows for the missing buffs alone.
      local shown = on[entry.module] or entry.kept == true and on.missingBuffs
      elements[name].inUse = shown
      moved = elements[name].update(shown and rows[name] or NONE, asBars, saved.auraTimers(name)) or moved
    end
    -- The nameplate is over a real target.
    deps.plate.debuffs(deps.state.sample and NONE or rows.targetDebuffs, asBars, saved.auraTimers("targetDebuffs"))
    return groups.update(sources, asBars, on.buffRows) or moved
  end

  -- Drains the timer bars, each logic tick, since seconds after the server tick and seconds after the last.
  function s.step(since, seconds)
    for _, entry in ipairs(aurarows) do
      elements[entry.name].step(since, seconds)
    end
    groups.step(since, seconds)
  end

  return s
end

return buffhud
