-- Builds what the boss frame draws from what src/game/bossbar reads: which value fills the bar, its text, and the icons
-- numbered in the order things happened. Pure.
local bossicons = require("src/data/bossicons")
local frames = require("src/track/frames")

local bossmodel = {}

-- The values that can fill the bar, the first that is above 0 taking it, as the game has it: a shield, then another
-- bar such as one that shows how close a phase is, then the boss's own health.
local FILLS = { "shield", "secondary", "health" }
-- What the game says of the mages of Nex: Angel of Death, by the order they died in.
local FALLEN = { "The first to fall.", "The second to fall.", "The third to fall.", "The last to fall." }

-- The least of a bar that one with anything left shows, as the game's does, so that its colour stays in sight.
local SLIVER = 0.01

-- How full a bar at value of max is, or nil for one with no most.
local function share(value, max)
  return max > 0 and clamp(value / max, value > 0 and SLIVER or 0, 1) or nil
end

-- The model of a bar as src/elements/unitframe takes it, holding value of max, from what the game shows on it, part.
-- trails is whether damage leaves a trail on it.
-- One with no most shows no fill or number, and one whose number the game leaves off has only the fill.
local function barModel(id, part, value, max, format, hidesNumber, trails)
  local model = {
    hidden = false,
    id = id,
    name = part.name or "",
    valueText = "",
    colour = part.colour,
    missing = part.missing,
    marks = part.marks,
    trails = trails,
    fill = share(value, max),
  }
  model.left = model.fill
  if model.fill and not hidesNumber then
    model.lifepoints, model.max, model.percent = value, max, frames.percentText(value, max)
    model.valueText = frames.lifepointsText(format, value, model.percent, max)
  end
  return model
end

-- Numbers the runes charged since the last read, in the order they were. order holds each one's by its place in
-- bossicons.RUNES. One that turns grey again loses its own. Of runes charged before RuneUI saw them only a lone one was
-- certainly the first, so more take none.
local function orderRunes(order, charged, seen)
  local held, last, new = 0, 0, {}
  for i in ipairs(bossicons.RUNES) do
    if not charged[i] then
      order[i] = nil
    elseif order[i] == nil then
      new[#new + 1] = i
    else
      held, last = held + 1, math.max(last, order[i] or 0)
    end
  end
  for n, i in ipairs(new) do
    order[i] = (seen or #new == 1) and math.max(held, last) + n or false
  end
end

-- The model while no boss bar shows: timer alone, or nothing when that is nil too.
local function barless(timer)
  return timer and { hidden = false, bars = {}, icons = {}, timer = timer } or { hidden = true }
end

-- Builds the models of one boss frame. create() returns { update(reads, format, timer) }, which gives what the frame
-- shows for reads, a src/game/bossbar read or nil, with lifepoints as a frames.LIFEPOINTS format, and timer, a
-- src/game/bosstimer read or nil. A model is { hidden, main, second, bars, phase, enrage, icons, timer }: main, nil
-- while the timer shows alone, second, nil for none, and each of bars as src/elements/unitframe takes one, and icons
-- as { sprite, label, order, name, info }, the last two only where the icon alone does not say what it is.
function bossmodel.create()
  -- The boss last seen, and the order Zamorak's runes were charged in.
  local struct = nil
  local order = {}
  -- Whether his runes were in the last read.
  local runesSeen = false
  -- The icon models of the last read that had icons, and whether the boss waits for its second server tick.
  local icons, appearing = {}, false

  local function iconModels(list)
    local out, charged = {}, {}
    local mages, rune = 0, 0
    local runes = {}
    for i, icon in ipairs(list) do
      local model = { sprite = icon.sprite, label = icon.label }
      out[i] = model
      if bossicons.MAGES[icon.sprite] then
        mages = mages + 1
        model.order, model.name, model.info = mages, bossicons.MAGES[icon.sprite], FALLEN[mages]
      end
      for at = rune + 1, #bossicons.RUNES do
        local entry = bossicons.RUNES[at]
        if icon.sprite == entry.grey or icon.sprite == entry.charged then
          rune, runes[at] = at, model
          charged[at] = icon.sprite == entry.charged
          model.name, model.info = entry.name, entry.info
          break
        end
      end
    end
    orderRunes(order, charged, runesSeen)
    runesSeen = rune > 0
    for at, model in pairs(runes) do
      model.order = order[at] or nil
    end
    return out
  end

  local b = {}

  -- Reads without icons keep the last ones. A boss that appears is hidden for its first server tick, since the game
  -- sets its values over two while its own bar fades in.
  function b.update(reads, format, timer)
    if reads == nil then
      struct = nil
      return barless(timer)
    end
    -- Only a server tick's first read has no icons.
    local first = reads.icons == nil
    if reads.struct ~= struct then
      appearing = first and struct == nil
      struct, order, runesSeen, icons = reads.struct, {}, false, {}
    elseif first then
      appearing = false
    end
    if not first then
      icons = iconModels(reads.icons)
    end
    if appearing then
      return barless(timer)
    end
    local at = #FILLS
    for i, name in ipairs(FILLS) do
      if reads[name].value > 0 and reads[name].max > 0 then
        at = i
        break
      end
    end
    local filling = reads[FILLS[at]]
    -- A bar that changes what it shows, the most of it or its text's format is another, so that its fill jumps, nothing
    -- trails it and its text gets room of its own.
    local id = ("%d %d %d %s"):format(struct, at, filling.max, format)
    local second = reads.second
    local bars = {}
    for i, bar in ipairs(reads.bars) do
      bars[i] = barModel(id, { name = bar.text, colour = bar.colour }, bar.value, bar.max, format, true)
    end
    local main = barModel(id, reads.main, filling.value, filling.max, format, reads.hidesNumber, true)
    main.colour = filling.colour
    -- The marks stand for the boss's health, whatever fills its bar.
    main.left = share(reads.health.value, reads.health.max)
    return {
      hidden = false,
      main = main,
      second = second and barModel(struct, second, second.value, second.max, format, reads.hidesNumber, true) or nil,
      bars = bars,
      phase = reads.phase,
      enrage = reads.enrage,
      icons = icons,
      timer = timer,
    }
  end

  return b
end

return bossmodel
