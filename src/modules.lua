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

-- Fills into with what the client is read for, from on, a modules.state result, and returns it:
-- - player: the player's lifepoints, prayer and name, for the player frame, the party grid's own cell and names.
-- - target: the target's name, lifepoints and panel, beyond whether there is one, which the HUD always reads.
-- - effects: the target's debuffs and their timers, which a custom buff group or a cooldown icon may show too.
-- - resources: adrenaline, stacks and the familiar, which cooldown tiles count stacks from too.
-- - slots: the action bars' slots, channel: the ability being channelled, group: the group window.
-- - auras: the game's buff bars, which the buff rows, missing buffs and a cooldown icon's buff time show, and which
--   main.lua reads for the ammo elements too while one shows.
-- - players: the players in view, which the party grid dims members out of and names go over.
-- groupTarget is whether a custom buff group holds a debuff on the target, read while the buff rows are on, and
-- barTarget whether a cooldown bar shows one's time, read while the cooldown bars are.
function modules.reads(on, into, groupTarget, barTarget)
  local held = on.buffRows and groupTarget or on.cooldownBars and barTarget
  into.player = on.playerFrame or on.party or on.nameplates
  into.target = on.targetFrame or on.targetDebuffs or on.meter or held
  into.effects = on.targetDebuffs or held
  into.resources = on.resourceBars or on.cooldownBars
  into.slots = on.cooldownBars
  into.channel = on.castBar
  into.group = on.party
  into.auras = on.buffRows or on.playerDebuffs or on.missingBuffs or on.cooldownBars
  into.players = on.party or on.nameplates
  return into
end

-- Fills into with which game interfaces src/gameui holds transparent, from on, a modules.state result, and the
-- appearance's Hidden interfaces settings, look, and returns it: { targetPanel, castBar, buffs, debuffs }. Each is
-- held only while the module that stands in for it is on.
function modules.hides(on, look, into)
  into.targetPanel = look.hideTargetPanel and on.targetFrame
  into.castBar = look.hideCastBar and on.castBar
  into.buffs = look.hideBuffBars and on.buffRows
  into.debuffs = look.hideBuffBars and on.playerDebuffs
  return into
end

return modules
