-- The buffs and debuffs on the HUD: the rows for combat buffs, upkeep buffs and the debuffs on the player and the
-- target, and the custom buff groups. While the guided setup shows its sample fight, both draw src/track/samplefight in
-- place of what the game's bars hold, which are read and saved as ever.
local adapter = require("src/game/adapter")
local auralists = require("src/track/auralists")
local auras = require("src/track/auras")
local aurarows = require("src/data/aurarows")
local buffgroups = require("src/hud/buffgroups")
local samplefight = require("src/track/samplefight")
local savedauras = require("src/settings/savedauras")
local showrules = require("src/track/showrules")
local view = require("src/elements/view")

local buffhud = {}

local NONE = {}
-- The buff bars' reads while no module wants them.
local NO_READS = { buffs = {}, debuffs = {} }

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
      return saved.auraBarColour(...)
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

  -- What the rows show: tracked debuffs in their sorted order, the buffs, and Keep up and missing family tiles. update
  -- refills the rest.
  local filters = {
    tracked = function(kind, sprite)
      return auralists.tracked(kind, saved.tracked(kind), sprite)
    end,
    -- A buff whose time a cooldown icon shows leaves the rows when that icon's bar says so, and one hidden from the
    -- rows keeps its missing tile only on the custom group that holds it.
    shows = function(kind, sprite)
      if kind == "buffs" then
        local grouped = saved.auras()[tostring(sprite)] == "hidden" and saved.inBuffGroup(sprite)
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

  -- Reads the game's buff and debuff bars while something shows what they hold, saving each icon seen for the Buffs
  -- page, which saves only a new one. Runs before update, once a server tick, and with between when the game fills a
  -- slot after that.
  function s.read(between)
    local reads = (wants.auras or combat.readsBuffs()) and adapter.auraReads() or NO_READS
    for _, found in ipairs(buffs.onTick(reads, between)) do
      saved.learnAura(found.sprite, found.category)
      saved.seeBuff(found.sprite)
    end
    for _, debuff in ipairs(reads.debuffs) do
      saved.seeDebuff("player", debuff.sprite)
    end
  end

  -- Redraws each row and each custom group, and empties each row that is off. Returns whether a row's bounds changed.
  function s.update()
    local onTarget = combat.onTarget()
    drawn = deps.state.sample and sampled or buffs
    drawn.setConjures(unlocked.spirits())
    filters.upkeep = on.upkeepBuffs and saved.auraTimers("upkeepBuffs").shown or "active"
    filters.keepUp = saved.keepUp()
    filters.missing = saved.missingBuffs()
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
      elements[name].inUse = on[name]
      moved = elements[name].update(on[name] and rows[name] or NONE, saved.auraTimers(name)) or moved
    end
    -- The nameplate is over a real target.
    deps.plate.debuffs(deps.state.sample and NONE or rows.targetDebuffs, saved.auraTimers("targetDebuffs"))
    return groups.update(sources, on.buffRows) or moved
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
