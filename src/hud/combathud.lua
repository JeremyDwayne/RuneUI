-- The fight on the HUD: the player, target and boss frames, the combat mode, the resource bars, the cast bar, the
-- cooldown bars and the ammo in use. All of it redraws each server tick from what the client reads. The bars and the
-- combat mode also redraw on the logic tick after a var they show changes, and the bars count down between server
-- ticks. While the guided setup shows its sample fight, the client is read as ever and src/track/samplefight, which
-- stands still, is drawn in place of what it says.
local adapter = require("src/game/adapter")
local ammouse = require("src/hud/ammouse")
local bartips = require("src/hud/bartips")
local bossbar = require("src/game/bossbar")
local bossmodel = require("src/track/bossmodel")
local channel = require("src/track/channel")
local cooldownbars = require("src/hud/cooldownbars")
local frames = require("src/track/frames")
local modewatch = require("src/hud/modewatch")
local resourcebars = require("src/hud/resourcebars")
local samplefight = require("src/track/samplefight")
local view = require("src/elements/view")

local combathud = {}

-- Event.Logic runs 50 times a second, so each of its ticks is 0.02 s.
combathud.LOGIC_SECONDS = 0.02

-- The logic tick after a server tick by which the game has filled the boss bar's icons, which it does up to 4 frames
-- after the tick's first. Read before that, some are missing.
local BOSS_SETTLED = 10

-- The elements whose bars ease to a new fill.
local EASED = { "player", "target", "boss", "resource", "familiarLife", "familiarPoints" }

-- What is drawn or read for a part whose module is off.
local NONE = {}
local NO_FRAME = { hidden = true }
local NO_PLAYER = {}
local NO_DEBUFFS = { sprites = {}, complete = true }
local NO_RESOURCES = { byAbility = {} }

-- hud is the layer cooldown bars are added on. deps: { saved = src/settings/settings, on and wants = the
-- src/data/modules tables main.lua refills, elements = the HUD's elements by name, tooltip = src/ui/tooltip,
-- abilities = src/hud/abilities, buffs = a src/track/bufftimes tracker, effects = a src/track/targeteffects tracker,
-- plate = src/hud/targetplate, followDeath = what src/hud/targetdeath returns, state = main.lua's { hasTarget, hasBoss,
-- sample }, whose first two this sets, rules() = what src/track/showrules checks against, adopt(element) readying one
-- made after load, look() = the src/settings/style look }.
function combathud.create(hud, deps)
  local saved, on, wants, elements = deps.saved, deps.on, deps.wants, deps.elements
  local tracker, buffs, effects, state = deps.abilities.tracker, deps.buffs, deps.effects, deps.state
  local cast = channel.tracker(adapter.iconStruct)
  local bars = cooldownbars.create({
    elements = elements,
    saved = saved,
    on = on,
    tracker = tracker,
    book = deps.abilities.book,
    create = function()
      -- The icon is looked up on each call, as a profile switch replaces it.
      return deps.adopt(view.cooldownBar(hud, deps.tooltip, function(model)
        return adapter.abilityInfo(tracker.structOf(model.acting or model.key, model.icon))
      end, function(key)
        return saved.tileIcon(key)
      end))
    end,
  })
  local resources = resourcebars.create({ elements = elements, saved = saved, on = on })
  local ammo = ammouse.create({
    elements = elements,
    saved = saved,
    on = on,
    tracker = tracker,
    buffs = buffs,
    holdsAmmo = bars.holdsAmmo,
    state = state,
  })
  local mode = modewatch.create({ on = on, elements = elements, tracker = tracker })
  -- Logic ticks since the last server tick, and the action bar slots and stacks read on it.
  local logicTicks = 0
  local slots = {}
  local stacks = nil
  -- The debuffs on the target from the last redraw, and whether they are sure to be its own.
  local onTarget = NONE
  local settled = false
  -- Whether a var the bars show has changed since they were last drawn, and whether the stacks, ammo or spell a
  -- cooldown icon shows have.
  local barsChanged = false
  local iconsChanged = false
  -- What each enemy had at 100%, for src/track/frames' target, and what the boss's bar has shown.
  local fullHealth, bosses = {}, bossmodel.create()
  -- The models last drawn, which the tooltips read.
  local drawn = { bars = NO_RESOURCES }

  -- These vars send no change until they next differ, so their values at load seed the trackers.
  cast.seed(adapter.playerVar)
  effects.seed(adapter.playerVar)
  -- A varbit's change arrives under its base var's name.
  frames.watch(adapter.varbit)

  -- What keeps the model of its element itself.
  local keepers = { ammoIcon = ammo, ammoText = ammo, combatMode = mode }
  local tips = bartips.create({
    elements = elements,
    tooltip = deps.tooltip,
    model = function(name)
      return keepers[name] and keepers[name].model or drawn[name] or drawn.bars[name]
    end,
    look = deps.look,
  })

  -- Draws the sample fight's channel, or the player's own, on the cast bar.
  local function showCast()
    if state.sample then
      drawn.castbar = samplefight.CASTS[tracker.style() or samplefight.STYLE]
    else
      drawn.castbar = cast.model()
    end
    elements.castbar.update(drawn.castbar)
  end

  -- readsBuffs is whether something here shows what the game's buff and debuff bars hold.
  local s = { hidden = bars.hidden, readsBuffs = ammo.shown }

  -- Whether the resource bar called name had nothing to show at the last redraw, as the cast bar has between casts.
  function s.barAway(name)
    if name == "castbar" then
      return drawn.castbar == nil
    end
    return resources.away(name)
  end

  -- What the player still needs for the ability with key, as src/track/unlocks says it, or nil once it is unlocked or
  -- while an action bar holds it. The action bars are read only while a cooldown bar is on.
  function s.needsFor(key)
    return not tracker.onBar(key, slots) and deps.abilities.unlocks.needsFor(key) or nil
  end

  -- The src/track/bufftimes model of the debuff sprite on the target, or nil, which a cooldown icon and an added buff
  -- row show.
  function s.targetDebuff(sprite)
    return buffs.targetDebuff(sprite, onTarget, effects.timers(), effects.debuffs().stacks)
  end

  function s.onTarget()
    return onTarget
  end

  -- Whether a bar's show rule asks whether the player is in combat.
  function s.usesCombat()
    return bars.usesCombat() or resources.usesCombat()
  end

  -- The global cooldown running, { remaining, length, start }, the sample fight's, or nil.
  local global = {}
  local function globalCooldown()
    if state.sample then
      return samplefight.GLOBAL
    end
    global.remaining, global.length, global.start = tracker.globalCooldown()
    return global.remaining ~= nil and global or nil
  end

  -- Shows each cooldown bar's tiles for the worn weapon's style, with the queued ability's tile marked, each running
  -- buff's time and the ammo in use as last read, and the global cooldown over each ready tile and on its bar.
  -- Returns whether a bar's bounds changed.
  local barReads = { buffs = buffs.buff, slotOf = mode.slotOf }
  function s.updateCooldowns()
    local running = globalCooldown()
    barReads.since = logicTicks * combathud.LOGIC_SECONDS
    barReads.slots, barReads.stacks, barReads.ammo = slots, stacks, ammo.model
    barReads.queued = adapter.slotSprite(tracker.queued())
    barReads.global = running
    barReads.debuffs = settled and s.targetDebuff or nil
    barReads.sample = state.sample and s.needsFor or nil
    elements.globalbar.setGlobal(barReads.since, running and running.remaining, running and running.length)
    return bars.update(deps.rules(), barReads)
  end

  -- Redraws the player frame, target frame, resource bars and ammo from the client, the target with a
  -- src/track/targeteffects debuffs() result, reading only what the modules on want. Returns whether an element's
  -- bounds changed or the player frame went off or on, which moves the upkeep buffs, then the player and target reads
  -- and the target model.
  local function updateBars(debuffs)
    local appearance = saved.appearance()
    local playerReads = wants.player and adapter.playerReads() or NO_PLAYER
    local playerShown = state.sample and samplefight.PLAYER or playerReads
    local moved = elements.player.inUse ~= on.playerFrame
    elements.player.inUse = on.playerFrame
    drawn.player = on.playerFrame and frames.player(playerShown, appearance.playerLifepoints, appearance.prayerText)
      or NO_FRAME
    elements.player.update(drawn.player)
    local targetReads = adapter.targetReads(wants.effects and debuffs or NO_DEBUFFS, not wants.target)
    local target = frames.target(targetReads, appearance.targetLifepoints, fullHealth)
    elements.target.inUse = on.targetFrame
    local targetShown = target
    if state.sample then
      targetShown = frames.target(samplefight.TARGET, appearance.targetLifepoints)
    end
    drawn.target = on.targetFrame and targetShown or NO_FRAME
    elements.target.update(drawn.target)
    deps.plate.update(target)
    state.hasTarget = not target.hidden
    ammo.read()
    local models = NO_RESOURCES
    if wants.resources then
      local reads = samplefight.HUD_RESOURCES
      if not state.sample then
        reads = adapter.resourceReads(frames.SPENDERS)
        reads.ammo = ammo.rows()
      end
      models = frames.resources(reads, saved.markers())
    end
    stacks = models.byAbility
    drawn.bars = models
    local rules = deps.rules()
    moved = resources.update(models, rules) or moved
    moved = ammo.draw(rules) or moved
    return moved, playerReads, targetReads, target
  end

  -- Shows what the game's boss bar says, or the sample fight's boss, on the boss frame. Runs with the server tick's
  -- redraw, by when its vars are in, and BOSS_SETTLED logic ticks after it with filled, for the icons. Returns whether
  -- the frame's bounds changed.
  local function updateBoss(filled)
    local reads = on.bossFrame and (state.sample and samplefight.BOSS or bossbar.read(filled)) or nil
    local model = bosses.update(reads, saved.appearance().bossLifepoints)
    state.hasBoss, elements.boss.inUse = reads ~= nil, on.bossFrame
    drawn.boss = model.main
    return elements.boss.update(model)
  end

  function s.onVar(name, old, new)
    if frames.VARS[name] and old ~= new then
      barsChanged = true
      iconsChanged = iconsChanged or frames.ICON_VARS[name] == true
    end
    if name == "COMBATV2_MAINHAND_STYLE" or name == "COMBATV2_OFFHAND_STYLE" then
      adapter.gearChanged()
      barsChanged, iconsChanged = true, true
    end
    if mode.onVar(name, old, new) or old ~= new and ammo.onVar(name) and s.readsBuffs() then
      barsChanged, iconsChanged = true, true
    end
    cast.onVar(name, old, new)
    effects.onVar(name, old, new)
  end

  -- Starts the server tick the countdowns run from.
  function s.tick()
    logicTicks = 0
    if wants.channel then
      cast.onTick()
    end
    if wants.effects then
      effects.onTick(adapter.iconStruct)
      effects.onPack(adapter.packCount)
    end
  end

  -- Redraws everything here from the client. Returns the player's reads, the target's name, nil with none, and
  -- whether an element's bounds changed.
  function s.update()
    barsChanged = false
    local moved, playerReads, targetReads, target = updateBars(effects.debuffs())
    moved = updateBoss() or moved
    moved = mode.update(true) or moved
    deps.followDeath(target)
    if wants.effects then
      effects.observe(targetReads.target, target.debuffs or NONE)
    end
    onTarget = wants.effects and target.debuffs or NONE
    settled = effects.settled()
    -- This redraw covers any change waiting for the next logic tick.
    cast.changed()
    tracker.changed()
    if wants.channel then
      showCast()
    end
    slots = wants.slots and adapter.barSlots() or NONE
    moved = s.updateCooldowns() or moved
    return playerReads, state.hasTarget and target.name ~= "" and target.name or nil, moved
  end

  -- Shows a channel, cooldown or queue change on the logic tick after its vars arrive, and counts down every logic
  -- tick: the cast bar, cooling tiles, the global cooldown and the queued tile's border, and eases the health,
  -- prayer, adrenaline and familiar bars to their new fills. Makes no client call while none of it runs, but for one
  -- more read of a boss's bar in each server tick. The sample fight stays at the start of its tick. Returns the seconds
  -- since the server tick and whether an element's bounds changed.
  function s.step()
    local seconds = combathud.LOGIC_SECONDS
    logicTicks = state.sample and 0 or logicTicks + 1
    if not state.sample then
      if wants.channel and cast.changed() then
        showCast()
      end
      elements.castbar.step(seconds)
    end
    local moved = tracker.changed() and s.updateCooldowns()
    if state.hasBoss and logicTicks == BOSS_SETTLED then
      moved = updateBoss(true) or moved
    end
    local since = logicTicks * seconds
    elements.globalbar.step(since)
    for _, name in ipairs(EASED) do
      elements[name].ease(seconds)
    end
    deps.plate.step(since, seconds)
    bars.step(since, seconds)
    return since, moved
  end

  -- Redraws the cooldown bars once the game's buffs are read between server ticks, before the buff rows, which leave
  -- out those a cooldown icon shows. The ammo in use and its stacks follow in redrawChanged. Returns whether an
  -- element's bounds changed.
  function s.buffsChanged()
    if s.readsBuffs() then
      barsChanged, iconsChanged = true, true
    end
    return s.updateCooldowns()
  end

  -- Redraws the bars on the logic tick after a var they show changes. A server tick's changes arrive right after its
  -- ServerLogic, so the redraw there alone would show them a tick late. The debuff rows keep to the server tick.
  -- Returns whether an element's bounds changed.
  function s.redrawChanged()
    if not barsChanged then
      return false
    end
    barsChanged = false
    local had = state.hasTarget
    local moved = updateBars(NO_DEBUFFS)
    moved = mode.update(false) or moved
    -- A cooldown bar can show only with a target.
    local stale = iconsChanged or state.hasTarget ~= had
    iconsChanged = false
    -- The debuffs read on the server tick are not a new target's.
    settled = settled and state.hasTarget == had
    return stale and s.updateCooldowns() or moved
  end

  -- Lights the cooldown tiles bound to label, the key held or just tapped, or nil.
  s.press = bars.press
  s.updateTips = tips.update
  s.onLogin = mode.refresh

  return s
end

return combathud
