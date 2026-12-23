-- The resource bars on the HUD: each src/settings/bardefs bar shown, hidden in place or given no room, as its
-- settings, the weapon in hand and what the player has say, and the box and place of the stack bars group.
local bardefs = require("src/settings/bardefs")
local frames = require("src/track/frames")
local showrules = require("src/track/showrules")

local resourcebars = {}

-- Every stack bar with no stacks and the familiar's bars full, by name, as they show while configuring with no stacks
-- or familiar to read.
local blanks = nil
local function blank(name)
  if blanks == nil then
    local wearing = {}
    for _, spender in ipairs(frames.SPENDERS) do
      wearing[spender.key] = true
    end
    local familiar = { life = 1, lifeMax = 1, points = frames.FAMILIAR_POINTS }
    blanks = frames.resources({ spenders = {}, wearing = wearing, familiar = familiar }, {})
  end
  local def = bardefs.BY_NAME[name]
  return blanks[name] or def.kind == "stacks" and { key = name, count = 0, max = def.max, gold = 0 } or nil
end

-- deps: { elements = the HUD's elements, each bar under its name, saved = src/settings/settings }. Returns { update,
-- away, usesCombat }.
function resourcebars.create(deps)
  local elements, saved = deps.elements, deps.saved
  local bars = {}
  -- The stack bars whose weapon or ammo was not in use at the last update, by name.
  local away = {}
  -- The group's bars at the last update, a new list each time they or their order change.
  local packed = saved.groupedStacks()
  -- The state a style being edited shows with, in place of the weapon in hand's.
  local edited = { configuring = true }

  -- Whether def's bar has something to show for state: for a stack bar one of its styles in hand, its weapon or ammo
  -- in use or stacks it keeps after a swap, and stacks unless it shows at 0, for any other bar its styles and a
  -- familiar where it needs one. While configuring, every bar does but a stack bar of another style.
  local function present(def, bar, model, state)
    if def.kind == "stacks" then
      if model == nil or state.style == nil or model.kept and not (bar.keep and model.count > 0) then
        return false
      end
      if bar.hideEmpty and model.count == 0 and not state.configuring then
        return false
      end
    elseif def.kind == "fill" and def.needs ~= nil and model == nil then
      return false
    end
    if state.configuring then
      return def.kind ~= "stacks" or showrules.hasStyle(bar.rule, state.style)
    end
    return showrules.weaponPasses(bar.rule, state)
  end

  -- What def's bar draws in place of nothing: blank, but for a weapon the player has never worn nil.
  local function standIn(def)
    return (not def.untilWorn or saved.seenBars()[def.name]) and blank(def.name) or nil
  end

  -- Whether def's bar is on: its own setting, and the Resource bars module for every bar but the cast bar, which is
  -- a module of its own.
  local function on(def, bar)
    return bar.on and (def.kind == "cast" or saved.appearance().resourceBars)
  end

  -- Redraws every bar from models, a src/track/frames resources result, for state, a src/track/showrules state, whose
  -- stackStyle is the combat style whose stack bars edit mode shows in place of the one in hand's, or nil. A bar that
  -- is off or not present takes no room and is not in use. One hidden until combat or a target keeps its room.
  -- Returns whether a bar's bounds changed or the group moved, as it does where each style has a place of its own. A
  -- bar in the group is not in use on its own; the group is while one of its bars is, or, with no bars, while
  -- configuring.
  function bars.update(models, state)
    local other = state.stackStyle ~= nil and state.stackStyle ~= state.style
    edited.style = state.stackStyle
    local moved = saved.useStackStyle(state.stackStyle or state.style) or packed ~= saved.groupedStacks()
    packed = saved.groupedStacks()
    local grouped = false
    for _, def in ipairs(bardefs.BARS) do
      local bar, element, model = saved.bars()[def.name], elements[def.name], models[def.name]
      local shows = state
      local alone = def.kind ~= "stacks" or saved.stackAlone(def.name)
      if def.kind == "stacks" then
        away[def.name] = model == nil or model.kept == true
        -- Stacks held say the weapon was worn, as much as wearing it does.
        if def.untilWorn and model ~= nil then
          saved.seeBar(def.name)
        end
        if other then
          shows, model = edited, standIn(def)
        end
      end
      if state.configuring and alone and def.kind ~= "cast" and (model == nil or model.kept) then
        model = standIn(def)
      end
      local here = on(def, bar) and present(def, bar, model, shows)
      element.inUse = here and alone
      grouped = grouped or here and not alone
      local changed
      if not here then
        changed = element.conceal(false)
      elseif model == nil and def.kind == "fill" or not showrules.passes(bar.rule, shows) then
        changed = element.conceal(true)
      else
        changed = element.show(model)
      end
      moved = changed or moved
    end
    local group = elements[bardefs.GROUP]
    local reserve = not grouped and state.configuring == true and saved.appearance().resourceBars
    group.inUse = grouped or reserve
    return group.reserve(reserve) or moved
  end

  -- Whether stack bar name's weapon or ammo was not in use at the last update.
  function bars.away(name)
    return away[name] == true
  end

  -- Whether a bar shows only in combat, so the caller reads whether the player is.
  function bars.usesCombat()
    for _, def in ipairs(bardefs.BARS) do
      local bar = saved.bars()[def.name]
      if on(def, bar) and bar.rule.show == "combat" then
        return true
      end
    end
    return false
  end

  return bars
end

return resourcebars
