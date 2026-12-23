-- The parts of the HUD a profile turns on or off from the Manage profiles page. Each module is a setting the
-- profile already has, such as the damage meter's, or a switch of its own in the appearance. A module that is off
-- draws nothing, and main.lua reads from the client only what the modules on need, as reads says, and holds a game
-- interface transparent only while the module that stands in for it is on, as hides says. Pure.
local modules = {}

-- A module kept in an appearance field.
local function appearance(id, label)
  return {
    id = id,
    label = label,
    get = function(saved)
      return saved.appearance()[id]
    end,
    set = function(saved, on)
      saved.setAppearance(id, on)
    end,
  }
end

-- Each module in the order the page lists it, { id, label, get(saved), set(saved, on) }.
modules.LIST = {
  appearance("playerFrame", "Player frame"),
  appearance("targetFrame", "Target frame"),
  {
    id = "party",
    label = "Party frames",
    get = function(saved)
      return saved.sidebar().on
    end,
    set = function(saved, on)
      saved.setSidebar("on", on)
    end,
  },
  appearance("cooldownBars", "Cooldown bars"),
  appearance("resourceBars", "Resource bars"),
  {
    id = "castBar",
    label = "Cast bar",
    get = function(saved)
      return saved.bars().castbar.on
    end,
    set = function(saved, on)
      saved.setBar("castbar", "on", on)
    end,
  },
  -- On while either the ammo icon or the ammo text is, and a press turns both on or off.
  {
    id = "ammo",
    label = "Ammo icon and text",
    get = function(saved)
      local ammo = saved.ammo()
      return ammo.icon.on or ammo.text.on
    end,
    set = function(saved, on)
      saved.setAmmo("icon", "on", on)
      saved.setAmmo("text", "on", on)
    end,
  },
  appearance("buffRows", "Buff rows"),
  appearance("playerDebuffs", "Player debuffs"),
  appearance("targetDebuffs", "Target debuffs"),
  appearance("missingBuffs", "Missing buffs"),
  appearance("meter", "Damage meter"),
  appearance("nameplates", "Player names"),
  appearance("enemyNames", "Enemy names"),
  appearance("targetPlate", "Target nameplate"),
  appearance("minimapButton", "Minimap button"),
}
modules.BY_ID = {}
for _, module in ipairs(modules.LIST) do
  modules.BY_ID[module.id] = module
end

-- Turns module id on or off for the profile in use, saving only a change.
function modules.set(saved, id, on)
  local module = modules.BY_ID[id]
  if module.get(saved) ~= on then
    module.set(saved, on)
  end
end

-- Fills on, a table the caller keeps, with whether each module is on by id, and returns it.
function modules.state(saved, on)
  for _, module in ipairs(modules.LIST) do
    on[module.id] = module.get(saved) == true
  end
  return on
end

-- Fills into with what the client is read for, from on, a modules.state result, and returns it. groupTarget is
-- whether a custom buff group holds a debuff on the target, and barTarget whether a cooldown bar shows one's time.
function modules.reads(on, into, groupTarget, barTarget)
  local held = on.buffRows and groupTarget or on.cooldownBars and barTarget
  -- The target's nameplate shows only while the target frame has the game's panel hidden.
  local plate = on.targetPlate and on.targetFrame
  -- Lifepoints, prayer and name, which the party grid's own cell and the names over heads use too.
  into.player = on.playerFrame or on.party or on.nameplates
  -- The target's name, which the names over heads leave out while its panel shows it, lifepoints and panel. Whether
  -- there is a target is always read.
  into.target = on.targetFrame or on.targetDebuffs or on.meter or on.enemyNames or held
  -- The target's debuffs and their timers.
  into.effects = on.targetDebuffs or plate or held
  -- Adrenaline, stacks and the familiar. Cooldown icons count stacks too.
  into.resources = on.resourceBars or on.cooldownBars
  -- The action bars' slots, and the ability being channelled.
  into.slots = on.cooldownBars
  into.channel = on.castBar
  into.group = on.party
  -- The game's buff bars, which a cooldown icon shows a buff's time from.
  into.auras = on.buffRows or on.playerDebuffs or on.missingBuffs or on.cooldownBars
  -- The players in view, whom the party grid dims members out of.
  into.players = on.party or on.nameplates
  return into
end

-- Fills into with which game interfaces src/game/gameui holds transparent, from on, a modules.state result, and the
-- appearance's settings for hiding them, look, and returns it: { targetPanel, targetLock, castBar, buffs, debuffs }.
-- Each is held only while the module that stands in for it is on. targetLock is the target panel's padlock, which stays
-- in sight beside RuneUI's nameplate while the panel is not docked to the target, so the player can dock it.
function modules.hides(on, look, into, docked)
  into.targetPanel = look.hideTargetPanel and on.targetFrame
  into.targetLock = docked ~= false or not on.targetPlate
  into.castBar = look.hideCastBar and on.castBar
  into.buffs = look.hideBuffBars and on.buffRows
  into.debuffs = look.hideDebuffBars and on.playerDebuffs
  return into
end

return modules
