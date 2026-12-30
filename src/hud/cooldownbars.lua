-- The cooldown bars on the HUD: one src/elements/cooldownbar element for each saved bar, made when the bar is added
-- and destroyed with it, showing as its rule says and holding only the abilities the player has unlocked or an action
-- bar holds, with the special attacks and items only while an action bar holds them, and Barge on a bar every style
-- shares only with a melee weapon. The elements sit in the HUD's element table under the bars' names, so view.arrange
-- and edit mode place them like any other.
local ammo = require("src/track/ammo")
local cooldowns = require("src/track/cooldowns")
local grows = require("src/lib/grows")
local presets = require("src/data/presets")
local samplefight = require("src/track/samplefight")
local showrules = require("src/track/showrules")
local util = require("src/lib/util")
local view = require("src/elements/view")

local cooldownbars = {}

-- The icons each bar stays wide enough for when it shows fewer. The unit frames hang from Rotation's sides and the
-- resource bars take its width, so it keeps the frames apart and the bars readable from the first ability on. One whose
-- icons run in columns keeps that height for no more than its list.
local LEAST = { rotation = 4 }

-- deps: { elements = the HUD's elements by name, saved = src/settings/settings, on = the src/data/modules table
-- main.lua refills, tracker = src/track/cooldowns tracker, book = src/track/abilitybook, create() returning a new
-- src/elements/cooldownbar in the current look }. Returns { update, step, press, usesCombat, holdsAmmo, hidden }:
-- hidden holds as keys the sprites of the buffs the buff rows leave out, because an icon on a bar whose setting says so
-- shows its time.
function cooldownbars.create(deps)
  local elements, saved, on, tracker, book = deps.elements, deps.saved, deps.on, deps.tracker, deps.book
  -- The bars shown, by name, and the saved bars' version they were matched to.
  local names = {}
  local matched = nil
  local pressed = nil
  -- Each bar's keys the game still has, each once, kept until a bar, the ability books, the combat style or the hands
  -- wielded change.
  local keys = {}
  local keysVersion, keysBook, keysStyle, keysHands = nil, nil, nil, nil
  -- The keys of the bar being drawn that the player has, refilled for each bar.
  local onBars = {}
  -- The models built in one update, by key, so an ability on many bars builds one, and those of the last to fill again.
  local models, spare = {}, {}
  local combat = false
  -- The combat style of the last update, and whether it drew the sample fight.
  local shownStyle, sampled = nil, false

  -- Makes the elements match the saved bars and their settings. Returns whether one came, went or changed its bounds.
  local function match()
    if matched == saved.cooldownBarsVersion() then
      return false
    end
    matched = saved.cooldownBarsVersion()
    local wanted = saved.cooldownBarNames()
    local moved = view.match(elements, names, wanted, deps.create)
    names = wanted
    combat = false
    for _, name in ipairs(names) do
      local record, element = saved.cooldownBar(name), elements[name]
      combat = combat or record.on and record.rule.show == "combat"
      moved = element.configure(record) or moved
      element.press(pressed)
      element.retry()
    end
    return moved
  end

  local function keysOf(name, style, hands)
    local stale = keysVersion ~= matched or keysBook ~= book.version()
    if stale or keysStyle ~= style or keysHands ~= hands then
      keysVersion, keysBook, keysStyle, keysHands = matched, book.version(), style, hands
      keys = {}
    end
    if keys[name] == nil then
      local list, all = {}, saved.shownAbilities(name, style, hands)
      local least, grow, shared = LEAST[name] or 0, saved.cooldownBar(name).grow, saved.cooldownBar(name).shared
      elements[name].least = grows.BY_ID[grow].column and math.min(least, #all) or least
      for _, tileKey in ipairs(all) do
        local key = cooldowns.forHands(tileKey, hands)
        local needs = shared and presets.NEEDS_STYLE[key] or style
        if needs == style and book.available(key) and util.indexOf(list, key) == nil then
          list[#list + 1] = key
        end
      end
      keys[name] = list
    end
    return keys[name]
  end

  -- Fills onBars from a keysOf list, with the abilities the player has not unlocked where reads.sample(key) says which
  -- those are, and returns it. record is the bar's, which can hide what Auto Revolution left on no action bar.
  local function withSlots(list, record, reads)
    local slots, locked = reads.slots, reads.sample
    local hides = reads.auto and record.offBar == "hide" and record.timers.show ~= "bars"
    local count = 0
    for _, key in ipairs(list) do
      local shows = tracker.onBar(key, slots) and not (hides and not tracker.held(key, slots))
      if shows or locked ~= nil and locked(key) ~= nil then
        count = count + 1
        onBars[count] = key
      end
    end
    for i = #onBars, count + 1, -1 do
      onBars[i] = nil
    end
    return onBars
  end

  local bars = { hidden = {} }

  -- Redraws every bar for state, a src/track/showrules state whose style picks each bar's list. reads holds since,
  -- the seconds since the server tick last drawn, slots, stacks, queued, buffs and debuffs as src/track/cooldowns
  -- tiles takes them, ammo, the src/track/ammo model the Ammo in use tile shows, slotOf(model), the slot revolution
  -- presses a tile's ability from or nil, auto, whether the player is in Auto Revolution, global as
  -- src/elements/cooldownbar takes it, and offGlobal(model), whether what a tile shows never waits for that. sample
  -- draws the src/track/samplefight in their place, and says what the player still needs for an ability.
  --
  -- A bar its rule hides keeps its room, and one that is off, as all are with their module, has none. While
  -- configuring, one with no icon to show has the room of one, for edit mode to move it by. Returns whether bounds
  -- changed.
  function bars.update(state, reads)
    local moved = match()
    local swapped, ended = state.style ~= shownStyle, sampled and reads.sample == nil
    shownStyle, sampled = state.style, reads.sample ~= nil
    for key, model in pairs(models) do
      spare[key], models[key] = model, nil
    end
    if bars.holdsAmmo(state.style, state.hands) then
      models[ammo.KEY] = ammo.tile(reads.ammo)
    end
    for sprite in pairs(bars.hidden) do
      bars.hidden[sprite] = nil
    end
    for _, name in ipairs(names) do
      local record, element = saved.cooldownBar(name), elements[name]
      if swapped then
        element.settle()
      end
      -- The sample's locked abilities took tiles that the bar has no use for in play.
      if ended then
        element.release()
      end
      element.roomy = state.configuring == true
      local list = withSlots(keysOf(name, state.style, state.hands), record, reads)
      local changed
      if not (on.cooldownBars and record.on) then
        changed = element.conceal(nil)
      elseif showrules.passes(record.rule, state) then
        local debuffs = state.hasTarget and reads.debuffs or nil
        local tiles = tracker.tiles(list, reads.slots, reads.stacks, reads.queued, models, reads.buffs, debuffs, spare)
        for _, model in ipairs(tiles) do
          model.revolution = reads.slotOf(model)
          model.offBar = reads.auto and not tracker.held(model.key, reads.slots)
          model.offGlobal = reads.global ~= nil and reads.offGlobal(model)
        end
        if reads.sample ~= nil then
          tiles = samplefight.tiles(tiles, reads.sample)
        end
        changed = element.update(tiles, reads.since, reads.global)
        if not record.buffRow then
          for sprite in pairs(element.shownBuffs) do
            bars.hidden[sprite] = true
          end
        end
      else
        changed = element.conceal(#list)
      end
      moved = moved or changed
    end
    return moved
  end

  -- Counts every bar's tiles down, since seconds after the server tick and seconds after the last step.
  function bars.step(since, seconds)
    for _, name in ipairs(names) do
      elements[name].step(since, seconds)
    end
  end

  -- Lights the tiles with keybind until the next press, nil for none.
  function bars.press(keybind)
    pressed = keybind
    for _, name in ipairs(names) do
      elements[name].press(keybind)
    end
  end

  -- Whether a bar holds the Ammo in use tile for style and hands, so the caller reads the ammo in use, from the saved
  -- bars version, style and hands it was last worked out for.
  local ammoHeld, ammoVersion, ammoStyle, ammoHands = false, nil, nil, nil
  function bars.holdsAmmo(style, hands)
    if ammoVersion ~= saved.cooldownBarsVersion() or ammoStyle ~= style or ammoHands ~= hands then
      ammoVersion, ammoStyle, ammoHands = saved.cooldownBarsVersion(), style, hands
      ammoHeld = false
      for _, name in ipairs(saved.cooldownBarNames()) do
        local shown = saved.cooldownBar(name).on and saved.shownAbilities(name, style, hands) or {}
        ammoHeld = ammoHeld or util.indexOf(shown, ammo.KEY) ~= nil
      end
    end
    return ammoHeld
  end

  -- Whether a bar shows only in combat, so the caller reads whether the player is.
  function bars.usesCombat()
    return combat and on.cooldownBars
  end

  return bars
end

return cooldownbars
