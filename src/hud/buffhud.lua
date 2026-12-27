-- The buffs and debuffs on the HUD: the rows for combat buffs, upkeep buffs and the debuffs on the player and the
-- target, and the rows the player added. While the guided setup shows its sample fight, they draw src/track/samplefight
-- in place of what the game's bars hold, which are read and saved as ever.
local adapter = require("src/game/adapter")
local addedbuffrows = require("src/hud/addedbuffrows")
local bufflists = require("src/track/bufflists")
local buffrows = require("src/data/buffrows")
local bufftimes = require("src/track/bufftimes")
local samplefight = require("src/track/samplefight")
local savedbuffs = require("src/settings/savedbuffs")
local showrules = require("src/track/showrules")
local view = require("src/elements/view")

local buffhud = {}

local NONE = {}
-- The buff bars' reads while no module wants them.
local NO_READS = { buffs = {}, debuffs = {} }

-- Whether the player can wear item objID.
local function isWorn(objID)
  local _, worn = adapter.readItem(objID)
  return worn == true
end

-- Adds a row to elements for each of src/data/buffrows, on hud. deps: { saved = src/settings/settings, on and wants =
-- the src/data/modules tables main.lua refills, elements = the HUD's elements by name, tooltip = src/ui/tooltip,
-- info(sprite, kind) naming an icon, abilities = src/hud/abilities, combat = src/hud/combathud, buffs = a
-- src/track/bufftimes tracker, effects = a src/track/targeteffects tracker, plate = src/hud/targetplate, state =
-- main.lua's { sample }, rules() = what src/track/showrules checks against, adopt(element) readying one made after
-- load }. Returns the functions below, with added = src/hud/addedbuffrows.
function buffhud.create(hud, deps)
  local saved, on, wants, elements = deps.saved, deps.on, deps.wants, deps.elements
  local buffs, effects, combat, unlocked = deps.buffs, deps.effects, deps.combat, deps.abilities.unlocks
  local rules = nil
  -- What holds the sample fight's buffs and debuffs, and the tracker the rows draw: it or the player's own.
  local sampled = bufftimes.tracker()
  sampled.onTick(samplefight.BUFF_READS)
  local drawn = buffs

  local function row(style)
    return view.buffRow(hud, style, deps.tooltip, deps.info, function(...)
      return saved.buffTimerColour(...)
    end, function(sprite, entry)
      return saved.buffIcon(entry or sprite)
    end)
  end
  for _, entry in ipairs(buffrows) do
    elements[entry.name] = row(entry)
  end
  -- Each made as it gets its first buff.
  local added = addedbuffrows.create({
    elements = elements,
    saved = saved,
    create = function(name, record)
      return deps.adopt(row({ name = name, align = "left", kind = "Buff", added = record }))
    end,
  })

  -- Each kind's sorted order as { [sprite] = position }, rebuilt only after a saved choice changes.
  local ranks = nil
  local ranksVersion = nil
  local function rank(kind)
    if ranksVersion ~= saved.buffsVersion() then
      local choices = { target = saved.tracked("target"), player = saved.tracked("player") }
      ranks = bufflists.ranks(bufflists.build(saved.buffCategories(), choices, saved.orders()))
      ranksVersion = saved.buffsVersion()
    end
    return ranks[kind]
  end

  -- What the rows show: tracked debuffs in their sorted order, the buffs, and Keep up and missing family tiles. update
  -- refills the rest.
  local filters = {
    tracked = function(kind, sprite)
      return bufflists.tracked(kind, saved.tracked(kind), sprite)
    end,
    -- A buff whose time a cooldown icon shows leaves the rows when that icon's bar says so, and one on the Hidden tab,
    -- or taken off it, keeps its missing tile only in the added row that holds it.
    shows = function(kind, sprite)
      if kind == "buffs" then
        local category = saved.buffCategories()[tostring(sprite)]
        local elsewhere = (category == "hidden" or category == "removed") and saved.inAddedBuffRow(sprite)
        if combat.hidden[sprite] or elsewhere then
          return false
        end
      end
      return showrules.weaponPasses(saved.buffRule(kind, sprite), rules)
    end,
    rank = rank,
  }

  -- Where the added rows find what they hold, and which of it to show, by the settings the built-in rows' icons have.
  local find = {
    shows = function(entry)
      return showrules.weaponPasses(saved.buffRule(savedbuffs.kindOf(entry)), rules)
    end,
    missing = function(entry)
      if type(entry) == "string" then
        local sprite = deps.abilities.tracker.buffSprites(entry)[1]
        return sprite and bufftimes.missingTile(sprite)
      end
      return drawn.down(entry) and bufftimes.missingTile(entry) or nil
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

  -- Saves which effect found, a buff or debuff that bar began to show, is there as, since effects share icons, and
  -- tells the tracker whether its label holds a count. Asks the client once each time one appears.
  local function learn(kind, bar, found)
    local struct, isCount = adapter.slotEffect(bar, found.slot)
    if isCount then
      buffs.setCount(bar, found.sprite)
    end
    if struct ~= nil then
      saved.setBuffEffect(kind, found.sprite, struct)
    end
  end

  local s = { added = added }

  -- Reads the game's buff and debuff bars while something shows what they hold, saving each icon seen for the Buffs
  -- page, which saves only a new one, and what it is called. Runs before update, once a server tick, and with between
  -- when the game fills a slot after that.
  function s.read(between)
    local reads = (wants.buffs or combat.readsBuffs()) and adapter.buffReads() or NO_READS
    local newBuffs, newDebuffs = buffs.onTick(reads, between)
    for _, found in ipairs(newBuffs) do
      if saved.buffCategories()[tostring(found.sprite)] == nil then
        local first = bufflists.firstRow(found.sprite, found.category, saved.showsOtherBuffs(), isWorn)
        saved.setBuffCategory(found.sprite, first)
      end
      saved.seeBuff(found.sprite)
      learn("buffs", "buffs", found)
    end
    for _, found in ipairs(newDebuffs) do
      learn("player", "debuffs", found)
    end
    for _, debuff in ipairs(reads.debuffs) do
      saved.seeDebuff("player", debuff.sprite)
    end
  end

  -- Redraws each row, and empties each one that is off. Returns whether a row's bounds changed.
  function s.update()
    local onTarget = combat.onTarget()
    drawn = deps.state.sample and sampled or buffs
    drawn.setConjures(unlocked.spirits())
    filters.upkeep = on.upkeepBuffs and saved.buffTimers("upkeepBuffs").shown or "active"
    filters.keepUp = saved.keepUp()
    filters.families = saved.keptFamilies()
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
    local rows = drawn.rows(saved.buffCategories(), onTarget, filters, timers, counts)
    for _, entry in ipairs(buffrows) do
      local name = entry.name
      elements[name].inUse = on[name]
      moved = elements[name].update(on[name] and rows[name] or NONE, saved.buffTimers(name)) or moved
    end
    -- The nameplate is over a real target.
    deps.plate.debuffs(deps.state.sample and NONE or rows.targetDebuffs, saved.buffTimers("targetDebuffs"))
    return added.update(find, on.buffRows) or moved
  end

  -- Drains the timer bars, each logic tick, since seconds after the server tick and seconds after the last.
  function s.step(since, seconds)
    for _, entry in ipairs(buffrows) do
      elements[entry.name].step(since, seconds)
    end
    added.step(since, seconds)
  end

  return s
end

return buffhud
