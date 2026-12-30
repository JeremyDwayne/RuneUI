-- The switches of the HUD's modules and of the parts under them, each a setting the profile in use has. A part shows
-- while its own switch and that of the module it is under are both on, so turning a module off leaves its parts'
-- switches as they were. What is off draws nothing, and main.lua reads from the client only what is on needs, as reads
-- says, and holds a game interface transparent only while what stands in for it is on, as hides says. Pure.
local abilitybooks = require("src/data/abilitybooks")

local modules = {}

-- A switch kept in an appearance field, under module, or a module's own for nil.
local function appearance(id, under)
  return {
    id = id,
    under = under,
    get = function(saved)
      return saved.appearance()[id]
    end,
    set = function(saved, on)
      saved.setAppearance(id, on)
    end,
  }
end

-- Each switch as { id, under, get(saved), set(saved, on) }, a module before the parts under it.
modules.LIST = {
  appearance("unitFrames"),
  appearance("playerFrame", "unitFrames"),
  appearance("targetFrame", "unitFrames"),
  appearance("bossFrame", "unitFrames"),
  appearance("combatMode", "unitFrames"),
  {
    id = "party",
    get = function(saved)
      return saved.sidebar().on
    end,
    set = function(saved, on)
      saved.setSidebar("on", on)
    end,
  },
  appearance("cooldownBars"),
  {
    id = "extraAction",
    under = "cooldownBars",
    get = function(saved)
      return saved.appearance().labels.extraAction.on
    end,
    set = function(saved, on)
      saved.setElementLabel("extraAction", "on", on)
    end,
  },
  appearance("resourceBars"),
  {
    id = "castBar",
    under = "resourceBars",
    get = function(saved)
      return saved.resourceBars().castbar.on
    end,
    set = function(saved, on)
      saved.setResourceBar("castbar", "on", on)
    end,
  },
  appearance("buffRows"),
  appearance("combatBuffs", "buffRows"),
  appearance("upkeepBuffs", "buffRows"),
  appearance("playerDebuffs", "buffRows"),
  appearance("targetDebuffs", "buffRows"),
  appearance("plates"),
  appearance("nameplates", "plates"),
  appearance("enemyNames", "plates"),
  appearance("targetPlate", "plates"),
  appearance("meter"),
  appearance("minimapButton"),
  appearance("filterBooks"),
}
for _, page in ipairs(abilitybooks.PAGES) do
  table.insert(modules.LIST, appearance(page.field, "filterBooks"))
end
modules.BY_ID = {}
for _, module in ipairs(modules.LIST) do
  modules.BY_ID[module.id] = module
end

-- Turns the switch called id on or off for the profile in use, saving only a change.
function modules.set(saved, id, on)
  local module = modules.BY_ID[id]
  if module.get(saved) ~= on then
    module.set(saved, on)
  end
end

-- Has what the switch called id turns on show, with the module it is under, or turns off that switch alone.
function modules.show(saved, id, on)
  local under = modules.BY_ID[id].under
  if on and under ~= nil then
    modules.set(saved, under, true)
  end
  modules.set(saved, id, on)
end

-- Whether what the switch called id turns on shows: it and the module it is under are on.
function modules.shows(saved, id)
  local module = modules.BY_ID[id]
  return module.get(saved) == true and (module.under == nil or modules.BY_ID[module.under].get(saved) == true)
end

-- Fills on, a table the caller keeps, with whether each switch's part shows by id, and returns it. The rest it holds:
--
-- runningBuffs                  whether a built-in row shows the buffs of its kind as they run, in place of the game's
--                               own buff bar: Combat, or Upkeep unless it shows only missing buffs
-- anyCooldownBar, anyAddedRow   whether one of the bars or rows the player can add is on, with its module
-- anyResourceBar                whether a resource bar other than the cast bar is
function modules.state(saved, on)
  for _, module in ipairs(modules.LIST) do
    on[module.id] = modules.shows(saved, module.id)
  end
  on.runningBuffs = on.combatBuffs or on.upkeepBuffs and saved.buffTimers("upkeepBuffs").shown ~= "missing"
  on.anyCooldownBar = on.cooldownBars and saved.anyCooldownBar()
  on.anyAddedRow = on.buffRows and saved.anyAddedBuffRow()
  on.anyResourceBar = on.resourceBars and saved.anyResourceBar()
  return on
end

-- Fills into with what the client is read for, from on, a modules.state result, and returns it. rowTarget is whether a
-- buff row the player added holds a debuff on the target, and barTarget whether a cooldown bar shows one's time.
function modules.reads(on, into, rowTarget, barTarget)
  local iconShowsIt = on.buffRows and rowTarget or on.cooldownBars and barTarget
  -- Lifepoints, prayer and name, which the party grid's own cell and the names over heads use too.
  into.player = on.playerFrame or on.party or on.nameplates
  -- The target's name, which the names over heads leave out while its panel shows it, lifepoints and panel. Whether
  -- there is a target is always read.
  into.target = on.targetFrame or on.targetPlate or on.targetDebuffs or on.meter or on.enemyNames or iconShowsIt
  -- The target's debuffs and their timers.
  into.effects = on.targetDebuffs or on.targetPlate or iconShowsIt
  -- Adrenaline, stacks and the familiar. Cooldown icons count stacks too.
  into.resources = on.anyResourceBar or on.anyCooldownBar
  -- The action bars' slots, and the ability being channelled.
  into.slots = on.anyCooldownBar
  into.channel = on.castBar
  -- The game's group window, whose members' names show over their heads at any distance.
  into.group = on.party or on.nameplates
  -- The game's buff bars, which a cooldown icon and the extra action button show a buff's time from.
  into.buffs = on.combatBuffs or on.upkeepBuffs or on.playerDebuffs or on.anyAddedRow
  into.buffs = into.buffs or on.anyCooldownBar or on.extraAction
  -- The players in view, whom the party grid dims members out of.
  into.players = on.party or on.nameplates
  -- The NPCs in view, whose names show over their heads and one of which the target's nameplate stands over.
  into.npcs = on.enemyNames or on.targetPlate
  return into
end

-- Fills into with which game interfaces src/game/gameui holds transparent, from on, a modules.state result, and the
-- appearance's settings for hiding them, look, and returns it: { targetPanel, targetLock, bossBar, bossTimer,
-- castBar, buffs, debuffs }.
-- Each is held only while what stands in for it is on, for the target's panel its frame or its nameplate. targetLock is
-- the panel's padlock, which stays in sight beside RuneUI's nameplate while the panel is not docked to the target, so
-- the player can dock it. timerStays says whether the boss timer stays as it is, as while it shows a button in the
-- time's place.
function modules.hides(on, look, into, docked, timerStays)
  into.targetPanel = look.hideTargetPanel and (on.targetFrame or on.targetPlate)
  into.targetLock = docked ~= false or not on.targetPlate
  into.bossBar = look.hideBossBar and on.bossFrame
  into.bossTimer = look.hideBossTimer and on.bossFrame and look.labels.bossTimer.on and not timerStays
  into.castBar = look.hideCastBar and on.castBar
  into.buffs = look.hideBuffBars and on.runningBuffs
  into.debuffs = look.hideDebuffBars and on.playerDebuffs
  return into
end

return modules
