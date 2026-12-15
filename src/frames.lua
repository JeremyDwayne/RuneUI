-- Builds display models for the player frame, target frame and resource bar from plain reads.
-- Pure: no client calls, so specs drive it with fake reads from src/adapter's shape.

local frames = {}

-- Unit frame lifepoints texts, with a sample of each.
frames.LIFEPOINTS = {
  { id = "short", label = "12.2K | 78%" },
  { id = "full", label = "12,242 / 15,695" },
  { id = "amount", label = "12.2K" },
  { id = "percent", label = "78%" },
}

-- Spender resources shown as rows of blocks above the resource bar while a weapon of their combat style is worn,
-- read by their VarPlayer name, with the cooldown key of the ability that spends them when one does, the stacks
-- it spends per cast, its cap when nil, and the stacks one block of its row stands for, 1 when nil. Residual
-- souls cap at 3, or 5 with a Soulbound lantern equipped. Necrosis comes 2 stacks at a time, so its row draws 6
-- blocks for 12 stacks. Bloodlust builds to 4 stacks and empowers the next Flurry, Hurricane or Assault.
frames.SPENDERS = {
  {
    key = "souls",
    style = "necromancy",
    var = "COMBATV2_BUFF_NECROMANCY_RESIDUAL_SOUL_STACKS",
    max = 3,
    lanternMax = 5,
    ability = "NECROMANCY_VOLLEY_OF_SOULS",
  },
  {
    key = "necrosis",
    style = "necromancy",
    var = "COMBATV2_BUFF_NECROMANCY_NECROSIS_STACKS",
    max = 12,
    ability = "NECROMANCY_FINGER_OF_DEATH",
    perCast = 6,
    perBlock = 2,
  },
  {
    key = "bloodlust",
    style = "melee",
    var = "COMBATV2_BUFF_MELEE_BLOODLUST_STACKS",
    max = 4,
  },
}

-- The vars the player frame, target frame and resource bar are drawn from that the game sends changes of.
frames.VARS = {
  LIFEPOINTS = true,
  PRAYER_POINTS_VAR = true,
  SA_ENERGY = true,
  NPCTARGET = true,
  COMBATV2_TARGET_SIDE_PANEL_HEALTH = true,
}
for _, spender in ipairs(frames.SPENDERS) do
  frames.VARS[spender.var] = true
end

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
  return math.floor(clamp(part, 0, whole) * 100 / whole) .. "%"
end

-- Adrenaline's base maximum in tenths of a percent.
local ADRENALINE_BASE = 1000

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
    model.fill = clamp(reads.lifepoints / max, 0, 1)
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
      model.prayerFill = clamp(points / prayerMax, 0, 1)
    end
  end
  return model
end

-- reads: { target = NPCTARGET, name, lifepointsLabel = "6,800", healthPercent = 0..100, debuffs = { spriteID } }
-- The lifepoints come from the native target panel, which can be unloaded while a target is set, so they can be
-- nil with a name and debuffs. The model's id tells one target from the next.
-- format is one of frames.LIFEPOINTS, short when nil.
function frames.target(reads, format)
  if reads.target == nil or reads.target == -1 or reads.lifepointsLabel == "N/A" then
    return { hidden = true }
  end
  local model = { hidden = false, id = reads.target, name = reads.name or "", debuffs = reads.debuffs }
  local lifepoints = reads.lifepointsLabel and tonumber((reads.lifepointsLabel:gsub(",", "")))
  local percent
  if reads.healthPercent ~= nil then
    model.fill = clamp(reads.healthPercent / 100, 0, 1)
    percent = percentText(reads.healthPercent, 100)
  end
  model.valueText = valueText(format, lifepoints, percent, nil)
  return model
end

-- reads: { adrenaline = SA_ENERGY in tenths of a percent, spenders = { [varName] = count },
--         lantern = whether a Soulbound lantern is equipped, style = the worn weapon's src/cooldowns combat style,
--         familiar = the familiar's { life, lifeMax, points }, nil with none out }
-- The bar fills against 100% and stays full above it, as the game's own bar does when effects such as Heightened
-- Senses raise the maximum, and its text is the game's percent, such as "120%".
-- familiar in the model is nil, or a bar per FAMILIAR_BARS key with a number, each { key, fill, text }: its
-- lifepoints, then its special move points of FAMILIAR_POINTS, each with its percent as text, such as "73%".
-- Each spender gets a row while a weapon of its style is worn, empty or not, so the rows and the elements they
-- push stay put between casts, and none shows while another style is worn. A row's gold counts the stacks in
-- whole casts, notch marks one cast when a row holds more, and perBlock is the stacks one block of the row
-- stands for, 1 when nil. byAbility holds every spender's row, shown or not, by its ability's cooldown key.
-- markers: { threshold = percent, ultimate = percent }
function frames.resource(reads, markers)
  if reads.adrenaline == nil then
    return { hidden = true }
  end
  local model = {
    hidden = false,
    fill = clamp(reads.adrenaline / ADRENALINE_BASE, 0, 1),
    text = math.max(0, reads.adrenaline) // 10 .. "%",
    markers = {
      { at = clamp(markers.threshold / 100, 0, 1) },
      { at = clamp(markers.ultimate / 100, 0, 1) },
    },
    spenders = {},
    byAbility = {},
  }
  if reads.familiar ~= nil then
    local values = {
      life = { reads.familiar.life, reads.familiar.lifeMax },
      points = { reads.familiar.points, frames.FAMILIAR_POINTS },
    }
    model.familiar = {}
    for _, key in ipairs(frames.FAMILIAR_BARS) do
      local value, max = values[key][1], values[key][2]
      if type(value) == "number" and type(max) == "number" and max > 0 then
        local full = clamp(value, 0, max) / max
        model.familiar[#model.familiar + 1] = {
          key = key,
          fill = full,
          text = string.format("%d%%", math.floor(full * 100 + 0.5)),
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
    if spender.ability ~= nil then
      model.byAbility[spender.ability] = row
    end
    if reads.style == spender.style then
      model.spenders[#model.spenders + 1] = row
    end
  end
  return model
end

return frames
