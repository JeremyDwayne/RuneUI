-- Builds display models for the player frame, target frame and resource bar from plain reads.
-- Pure: no client calls, so specs drive it with fake reads from src/adapter's shape.
local util = require("src/util")

local frames = {}

-- Unit frame lifepoints texts, with a sample of each.
frames.LIFEPOINTS = {
  { id = "short", label = "12.2K | 78%" },
  { id = "full", label = "12,242 / 15,695" },
  { id = "amount", label = "12.2K" },
  { id = "percent", label = "78%" },
}

-- Spender resources shown as rows of blocks above the resource bar, read by their VarPlayer name, with the
-- cooldown key of the ability that spends them, the stacks it spends per cast, its cap when nil, and the stacks
-- one block of its row stands for, 1 when nil. Residual souls cap at 3, or 5 with a Soulbound lantern equipped.
-- Necrosis comes 2 stacks at a time, so its row draws 6 blocks for 12 stacks.
frames.SPENDERS = {
  {
    key = "souls",
    var = "COMBATV2_BUFF_NECROMANCY_RESIDUAL_SOUL_STACKS",
    max = 3,
    lanternMax = 5,
    ability = "NECROMANCY_VOLLEY_OF_SOULS",
  },
  {
    key = "necrosis",
    var = "COMBATV2_BUFF_NECROMANCY_NECROSIS_STACKS",
    max = 12,
    ability = "NECROMANCY_FINGER_OF_DEATH",
    perCast = 6,
    perBlock = 2,
  },
}

-- The most special move points a familiar holds, and the bars a familiar gets, top down.
frames.FAMILIAR_POINTS = 60
frames.FAMILIAR_BARS = { "life", "points" }

local function oneDecimal(x)
  if x == math.floor(x) then
    return tostring(math.floor(x))
  end
  return string.format("%.1f", x)
end

local function withCommas(n)
  local reversed = tostring(math.floor(n)):reverse():gsub("(%d%d%d)", "%1,")
  return (reversed:reverse():gsub("^,", ""))
end

frames.withCommas = withCommas

-- Multiplies before dividing so 290 of 1000 reads 29%, not the 28% that 0.29 * 100 floors to.
local function percentText(part, whole)
  return math.floor(util.clamp(part, 0, whole) * 100 / whole) .. "%"
end

-- The max from a native "current/max" label such as "13,362/16,845", or nil.
local function labelMax(label)
  local max = label and label:match("/%s*([%d,]+)")
  return max and tonumber((max:gsub(",", "")))
end

frames.labelMax = labelMax

-- 6,800 below ten thousand, 13.1K and 1.2M above, rounded down so it never overstates.
function frames.formatAmount(n)
  if n >= 1000000 then
    return oneDecimal(math.floor(n / 100000) / 10) .. "M"
  end
  if n >= 10000 then
    return oneDecimal(math.floor(n / 100) / 10) .. "K"
  end
  return withCommas(n)
end

-- A unit frame's value text in a frames.LIFEPOINTS format from its lifepoints, percent text and max, any of
-- which may be nil, formatting only what the format shows. The full format joins lifepoints and max with a
-- slash, or with a bar to the percent when the max is unknown. A format whose part is missing falls back to the
-- parts there are.
local function valueText(format, lifepoints, percent, max)
  if format == "full" and lifepoints ~= nil then
    if max ~= nil then
      return withCommas(lifepoints) .. " / " .. withCommas(max)
    end
    if percent == nil then
      return withCommas(lifepoints)
    end
    return withCommas(lifepoints) .. " | " .. percent
  elseif format == "amount" and lifepoints ~= nil then
    return frames.formatAmount(lifepoints)
  elseif format == "percent" and percent ~= nil then
    return percent
  end
  local amount = lifepoints and frames.formatAmount(lifepoints)
  if amount ~= nil and percent ~= nil then
    return amount .. " | " .. percent
  end
  return amount or percent or ""
end

-- reads: { available, name, lifepoints, lifepointsLabel, prayerValue, prayerLabel }. format is one of
-- frames.LIFEPOINTS, short when nil.
function frames.player(reads, format)
  if not reads.available or reads.lifepoints == nil then
    return { hidden = true }
  end
  local model = { hidden = false, name = reads.name or "" }
  local max = labelMax(reads.lifepointsLabel)
  local percent
  if max ~= nil and max > 0 then
    model.fill = util.clamp(reads.lifepoints / max, 0, 1)
    percent = percentText(reads.lifepoints, max)
  else
    max = nil
  end
  model.valueText = valueText(format, reads.lifepoints, percent, max)
  if reads.prayerValue ~= nil then
    -- The low 14 bits hold prayer in tenths of a point.
    local points = math.floor((reads.prayerValue % 16384) / 10)
    local prayerMax = labelMax(reads.prayerLabel)
    model.prayerText = tostring(points)
    if prayerMax ~= nil and prayerMax > 0 then
      model.prayerFill = util.clamp(points / prayerMax, 0, 1)
    end
  end
  return model
end

-- reads: { target = NPCTARGET, name, lifepointsLabel = "6,800", healthPercent = 0..100, debuffs = { spriteID } }
-- The lifepoints come from the native target panel, which can be unloaded while a target is set, so they can be
-- nil with a name and debuffs.
-- format is one of frames.LIFEPOINTS, short when nil.
function frames.target(reads, format)
  if reads.target == nil or reads.target == -1 or reads.lifepointsLabel == "N/A" then
    return { hidden = true }
  end
  local model = { hidden = false, name = reads.name or "", debuffs = reads.debuffs }
  local lifepoints = reads.lifepointsLabel and tonumber((reads.lifepointsLabel:gsub(",", "")))
  local percent
  if reads.healthPercent ~= nil then
    model.fill = util.clamp(reads.healthPercent / 100, 0, 1)
    percent = percentText(reads.healthPercent, 100)
  end
  model.valueText = valueText(format, lifepoints, percent, nil)
  return model
end

-- reads: { adrenaline = SA_ENERGY in tenths of a percent, spenders = { [varName] = count },
--         lantern = whether a Soulbound lantern is equipped, necromancy = whether a Necromancy weapon is worn,
--         familiar = the familiar's { life, lifeMax, points }, nil with none out }
-- familiar in the model is nil, or a bar per FAMILIAR_BARS key with a number, each { key, fill, text }: its
-- lifepoints, such as "Life 9,500 / 11,000", then its special move points, such as "Special 44 / 60".
-- Each spender with stacks gets a row, and every one does while a Necromancy weapon is worn, so the rows and the
-- elements they push stay put between casts. A row's gold counts the stacks in whole casts, notch marks one
-- cast when a row holds more, and perBlock is the stacks one block of the row stands for, 1 when nil. byAbility
-- holds every spender's row, shown or not, by its ability's cooldown key.
-- markers: { threshold = percent, ultimate = percent }
function frames.resource(reads, markers)
  if reads.adrenaline == nil then
    return { hidden = true }
  end
  local fill = util.clamp(reads.adrenaline / 1000, 0, 1)
  local model = {
    hidden = false,
    fill = fill,
    text = percentText(reads.adrenaline, 1000),
    markers = { { at = util.clamp(markers.threshold / 100, 0, 1) }, { at = util.clamp(markers.ultimate / 100, 0, 1) } },
    spenders = {},
    byAbility = {},
  }
  if reads.familiar ~= nil then
    local values = {
      life = { "Life", reads.familiar.life, reads.familiar.lifeMax },
      points = { "Special", reads.familiar.points, frames.FAMILIAR_POINTS },
    }
    model.familiar = {}
    for _, key in ipairs(frames.FAMILIAR_BARS) do
      local label, value, max = table.unpack(values[key])
      if type(value) == "number" and type(max) == "number" and max > 0 then
        value = util.clamp(value, 0, max)
        model.familiar[#model.familiar + 1] = {
          key = key,
          fill = value / max,
          text = label .. " " .. withCommas(value) .. " / " .. withCommas(max),
        }
      end
    end
  end
  for _, spender in ipairs(frames.SPENDERS) do
    local count = reads.spenders[spender.var] or 0
    local max = reads.lantern and spender.lanternMax or spender.max
    local perCast = spender.perCast or max
    count = math.min(count, max)
    local row = {
      key = spender.key,
      count = count,
      max = max,
      gold = count // perCast * perCast,
      notch = perCast < max and perCast or nil,
      perBlock = spender.perBlock,
    }
    model.byAbility[spender.ability] = row
    if count > 0 or reads.necromancy then
      model.spenders[#model.spenders + 1] = row
    end
  end
  return model
end

return frames
