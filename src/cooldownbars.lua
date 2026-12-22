-- The cooldown bars on the HUD: one src/cooldowngroup element for each saved bar, made when the bar is added and
-- destroyed with it, showing as its rule says and holding only the abilities the player has unlocked, with the special
-- attacks and items only while an action bar holds them. The elements sit in the HUD's element table under the bars'
-- names, so view.arrange and edit mode place them like any other.
local ammo = require("src/ammo")
local savedgroups = require("src/savedgroups")
local showrules = require("src/showrules")
local spirits = require("src/spirits")
local util = require("src/util")

local cooldownbars = {}

-- The abilities each bar stays wide enough for while they are locked. The unit frames hang from Rotation's sides and
-- the adrenaline and cast bars take its width, so it keeps the frames apart from the first ability on.
local LEAST = { rotation = 4 }

-- deps: { elements = the HUD's elements by name, saved = src/settings, tracker = src/cooldowns tracker, book =
-- src/abilitybook, create() returning a new src/cooldowngroup in the current look }. Returns { update, step, press,
-- usesCombat, holdsAmmo, hidden }: hidden holds as keys the sprites of the buffs the buff rows leave out, because an
-- icon on a bar whose setting says so shows its time.
function cooldownbars.create(deps)
  local elements, saved, tracker, book = deps.elements, deps.saved, deps.tracker, deps.book
  -- The bars shown, by name, and the saved bars' version they were matched to.
  local names = {}
  local matched = nil
  local pressed = nil
  -- Each bar's keys the game still has and the player has unlocked, kept until a bar, the ability books, what is
  -- unlocked or the combat style changes.
  local keys = {}
  local keysVersion, keysBook, keysLocks, keysStyle, keysHands = nil, nil, nil, nil, nil
  -- The keys of the bar being drawn that show with the action bars' slots, refilled for each bar.
  local onBars = {}
  -- The models built in one update, by key, so an ability on many bars builds one.
  local models = {}
  local combat = false
  -- The combat style of the last update.
  local shownStyle = nil

  -- Makes the elements match the saved bars. Returns whether one went.
  local function match()
    if matched == saved.groupsVersion() then
      return false
    end
    local went = false
    matched = saved.groupsVersion()
    for _, name in ipairs(names) do
      if saved.group(name) == nil then
        elements[name].destroy()
        elements[name] = nil
        went = true
      end
    end
    names = saved.groupNames()
    combat = false
    for _, name in ipairs(names) do
      combat = combat or saved.group(name).rule.show == "combat"
      if elements[name] == nil then
        elements[name] = deps.create()
        elements[name].press(pressed)
      end
      elements[name].retry()
    end
    return went
  end

  local function keysOf(name, style, hands)
    local locks = book.lockVersion()
    local stale = keysVersion ~= matched or keysBook ~= book.version() or keysLocks ~= locks
    if stale or keysStyle ~= style or keysHands ~= hands then
      keysVersion, keysBook, keysLocks, keysStyle, keysHands = matched, book.version(), locks, style, hands
      keys = {}
    end
    if keys[name] == nil then
      local list, held = {}, saved.shownKeys(name, style, hands)
      elements[name].least = math.min(LEAST[name] or 0, #held)
      for _, key in ipairs(held) do
        if book.available(key) and book.unlocked(key) then
          list[#list + 1] = key
        end
      end
      keys[name] = list
    end
    return keys[name]
  end

  -- Fills onBars from a keysOf list and returns it.
  local function withSlots(list, slots)
    local count = 0
    for _, key in ipairs(list) do
      if tracker.onBar(key, slots) then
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

  -- Redraws every bar for state, a src/showrules state whose style picks each bar's list, since seconds after the
  -- server tick. slots, stacks, queuedIcon and buffs are as src/cooldowns tiles takes them, inUse is the src/ammo model
  -- the Ammo in use tile shows, or nil, global the global cooldown as src/cooldowngroup takes it, and debuffs(sprite)
  -- the target's debuffs as src/cooldowns tiles takes them. A bar its rule hides keeps its room, unless the rule is
  -- never. Every bar hides with no room while the Cooldown bars module is off. Returns whether a bar's bounds changed.
  function bars.update(state, slots, stacks, queuedIcon, since, buffs, inUse, global, debuffs)
    local moved = match()
    local shown = saved.appearance().cooldownBars
    local swapped = state.style ~= shownStyle
    shownStyle = state.style
    for key in pairs(models) do
      models[key] = nil
    end
    if bars.holdsAmmo(state.style, state.hands) then
      models[ammo.KEY] = ammo.tile(inUse)
    end
    for sprite in pairs(bars.hidden) do
      bars.hidden[sprite] = nil
    end
    for _, name in ipairs(names) do
      local group, element = saved.group(name), elements[name]
      if swapped then
        element.settle()
      end
      if element.configure(group, saved.tileColours()) then
        moved = true
      end
      local list = withSlots(keysOf(name, state.style, state.hands), slots)
      local changed
      if not shown then
        changed = element.conceal(nil)
      elseif showrules.passes(group.rule, state) then
        local tiles = tracker.tiles(list, slots, stacks, queuedIcon, models, buffs, debuffs)
        changed = element.update(tiles, since, global)
        if not group.buffRow then
          for sprite in pairs(element.shownBuffs) do
            -- The spirits' tracker stays in its row, as an icon shows no count of the spirits up.
            bars.hidden[sprite] = sprite ~= spirits.ARMY or nil
          end
        end
      else
        changed = element.conceal(group.rule.show ~= "never" and #list or nil)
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
    if ammoVersion ~= saved.groupsVersion() or ammoStyle ~= style or ammoHands ~= hands then
      ammoVersion, ammoStyle, ammoHands = saved.groupsVersion(), style, hands
      ammoHeld = false
      for _, name in ipairs(saved.groupNames()) do
        ammoHeld = ammoHeld or util.indexOf(saved.shownKeys(name, style, hands) or {}, ammo.KEY) ~= nil
      end
    end
    return ammoHeld
  end

  -- Whether a bar shows only in combat, so the caller reads whether the player is.
  function bars.usesCombat()
    return combat and saved.appearance().cooldownBars
  end

  return bars
end

-- Whether name is a cooldown bar's element name.
function cooldownbars.isBar(name)
  for _, group in ipairs(savedgroups.GROUPS) do
    if group.name == name then
      return true
    end
  end
  return savedgroups.customNumber(name) ~= nil
end

return cooldownbars
