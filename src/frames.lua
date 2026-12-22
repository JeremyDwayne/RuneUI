-- Builds display models for the player frame, target frame and resource bars from plain reads.
-- Pure: no client calls, so specs drive it with fake reads from src/adapter's shape.

local frames = {}

-- Unit frame lifepoints texts, with a sample of each.
frames.LIFEPOINTS = {
  { id = "short", label = "12.2K | 78%" },
  { id = "full", label = "12,242 / 15,695" },
  { id = "amount", label = "12.2K" },
  { id = "percent", label = "78%" },
}

-- What the prayer label shows.
frames.PRAYER = { { id = "points", label = "Points" }, { id = "percent", label = "Percent" } }

-- Stacks that show on a bar of their own, by its src/bardefs name, read by their VarPlayer name, with the cooldown key
-- of the ability that spends them when one does, the stacks it spends per cast, its cap when nil, and the stacks one
-- block of the bar stands for, 1 when nil. Only stacks an ability spends turn gold. Residual souls cap at 3, or 5 with
-- a Soulbound lantern equipped. Necrosis comes 2 stacks at a time, so its bar draws 6 blocks for 12 stacks. Bloodlust
-- builds to 4 stacks, or 8 while Berserk runs, and empowers the next Flurry, Hurricane or Assault. A bar for a weapon's
-- stacks has its weapon worn while a worn weapon's name holds one of weapons. goldAt is the count that turns a bar
-- gold, and goldFull says a full one does. The Bow of the Last Guardian fills at 7, or 3 while Balance by Force runs,
-- as balanceVar says, and once full its next hit is buffed, as the Omni guard's Death Spark is at 5 and the Devourer's
-- Guard's Soul Reave at 4. Primordial Ice builds to 10 with a dark ice or Leng weapon, for Icy Tempest to spend.
-- Essence Corruption builds to 100 and gives more at each of its marks.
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
  {
    key = "bloodlust",
    var = "COMBATV2_BUFF_MELEE_BLOODLUST_STACKS",
    max = 4,
    berserkMax = 8,
  },
  {
    key = "bow",
    var = "COMBATV2_BUFF_PERFECT_EQUILIBRIUM_STACKS",
    max = 7,
    balanceMax = 3,
    balanceVar = "COMBATV2_BUFF_BALANCE_BY_FORCE_ACTIVE",
    weapons = { "bow of the last guardian" },
    goldFull = true,
  },
  {
    key = "sparks",
    var = "COMBATV2_BUFF_NECRO_RASIAL_ARMGUARD_T95_PASSIVE_STACKS",
    max = 5,
    weapons = { "omni guard" },
    goldFull = true,
  },
  {
    key = "reave",
    var = "COMBATV2_BUFF_NECRO_DEVOURER_ARMGUARD_T95_PASSIVE_STACKS",
    max = 4,
    weapons = { "devourer's guard" },
    goldFull = true,
  },
  {
    key = "ice",
    var = "COMBATV2_BUFF_PRIMORDIAL_ICE_STACKS",
    max = 10,
    weapons = { "dark ice shard", "dark ice sliver", "of leng" },
    goldFull = true,
  },
  {
    key = "corruption",
    var = "COMBATV2_BUFF_MAGIC_DEVOURER_T95_PASSIVE_STACKS",
    max = 100,
    perBlock = 10,
    marks = { 10, 25 },
    goldAt = 25,
    weapons = { "roar of awakening", "ode to deceit" },
  },
}

-- The stacks a cooldown icon shows, by var name.
frames.ICON_VARS = {}
-- The vars the player frame, target frame and resource bars are drawn from that the game sends changes of.
frames.VARS = {
  LIFEPOINTS = true,
  PRAYER_POINTS_VAR = true,
  SA_ENERGY = true,
  NPCTARGET = true,
  COMBATV2_TARGET_SIDE_PANEL_HEALTH = true,
  COMBATV2_BUFF_MELEE_BERSERK_ACTIVE = true,
}
for _, spender in ipairs(frames.SPENDERS) do
  frames.VARS[spender.var] = true
  frames.ICON_VARS[spender.var] = spender.ability ~= nil or nil
  if spender.balanceVar ~= nil then
    frames.VARS[spender.balanceVar] = true
  end
end

-- Watches the base var of each of those that is a varbit, whose change arrives under that name. varbit(name) is
-- src/adapter's.
function frames.watch(varbit)
  for _, spender in ipairs(frames.SPENDERS) do
    for _, name in ipairs({ spender.var, spender.balanceVar }) do
      local found = varbit(name)
      if found ~= nil then
        frames.VARS[found.base] = true
      end
    end
  end
end

-- The most special move points a familiar holds.
frames.FAMILIAR_POINTS = 60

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

frames.percentText = percentText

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
-- frames.LIFEPOINTS, short when nil, and prayerFormat one of frames.PRAYER, points when nil or while the most prayer
-- does not read. Beside what the frame draws, the model holds lifepoints, max, percent, prayer and prayerMax for its
-- tooltip, each nil while unread.
function frames.player(reads, format, prayerFormat)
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
  model.lifepoints, model.max, model.percent = reads.lifepoints, max, percent
  if reads.prayerValue ~= nil then
    -- The client counts prayer in tenths of a point.
    local points = math.floor(reads.prayerValue / 10)
    local prayerMax = labelMax(reads.prayerLabel)
    model.prayerText = tostring(points)
    model.prayer, model.prayerMax = points, prayerMax
    if prayerMax ~= nil and prayerMax > 0 then
      model.prayerFill = clamp(points / prayerMax, 0, 1)
      if prayerFormat == "percent" then
        model.prayerText = percentText(points, prayerMax)
      end
    end
  end
  return model
end

-- reads: { target = NPCTARGET, name, lifepointsLabel = "6,800", healthPercent = 0..100, debuffs = { spriteID } }
-- The lifepoints come from the native target panel, which can be unloaded while a target is set, so they can be
-- nil with a name and debuffs. The model's id tells one target from the next, and lifepoints and percent are its
-- tooltip's.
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
  model.lifepoints, model.percent = lifepoints, percent
  return model
end

-- A familiar bar's model for value of max, its percent as text, such as "73%", or nil when either is unread.
local function familiarBar(value, max)
  if type(value) ~= "number" or type(max) ~= "number" or max <= 0 then
    return nil
  end
  local fill = clamp(value, 0, max) / max
  return { fill = fill, text = string.format("%d%%", math.floor(fill * 100 + 0.5)) }
end

local NO_ROWS = {}

-- The resource bars' models by src/bardefs name, nil for one with nothing to show.
-- reads: { adrenaline = SA_ENERGY in tenths of a percent, spenders = { [varName] = count },
--         lantern = whether a Soulbound lantern is equipped, familiar = the familiar's { life, lifeMax, points }, nil
--         with none out, wearing = { [spender key] = true } for each weapon a spender needs that is worn, balance =
--         whether Balance by Force runs, ammo = src/ammo rows, nil while no ammo bar is on }
-- markers: { threshold = percent, ultimate = percent }
-- resource is { fill, text, markers }: it fills against 100% and stays full above it, as the game's own bar does when
-- effects such as Heightened Senses raise the maximum, and its text is the game's percent, such as "120%". familiarLife
-- and familiarPoints are { fill, text }. Each stack bar is { key, count, max, gold, notch, marks, perBlock, words, text
-- }: gold counts the stacks in whole casts, or every stack once a full bar buffs the next hit, marks lists the counts
-- it marks, notch marks one cast when the bar holds more, perBlock is the stacks one block stands for, 1 when nil,
-- words say what the next hit or cast gains, name shows before the count, and text, such as an ammo's "Icy 7s", in
-- place of both. timer says what a row that drains with time shows, "buff" or "cooldown". kept marks a
-- weapon's bar while the weapon is not worn, which is nil once it holds no stacks, and an ammo's while other ammo is in
-- use. byAbility holds each by the cooldown key of the ability that spends it.
function frames.resources(reads, markers)
  local models = { byAbility = {} }
  if reads.adrenaline ~= nil then
    models.resource = {
      fill = clamp(reads.adrenaline / ADRENALINE_BASE, 0, 1),
      text = math.max(0, reads.adrenaline) // 10 .. "%",
      markers = {
        { at = clamp(markers.threshold / 100, 0, 1) },
        { at = clamp(markers.ultimate / 100, 0, 1) },
      },
    }
  end
  if reads.familiar ~= nil then
    models.familiarLife = familiarBar(reads.familiar.life, reads.familiar.lifeMax)
    models.familiarPoints = familiarBar(reads.familiar.points, frames.FAMILIAR_POINTS)
  end
  for _, spender in ipairs(frames.SPENDERS) do
    local held = reads.spenders[spender.var] or 0
    local worn = spender.weapons == nil or reads.wearing ~= nil and reads.wearing[spender.key] == true
    if worn or held > 0 then
      local max = reads.lantern and spender.lanternMax or spender.max
      if spender.berserkMax ~= nil and (reads.berserk or held > max) then
        max = spender.berserkMax
      end
      if spender.balanceMax ~= nil and reads.balance then
        max = spender.balanceMax
      end
      local perCast = spender.perCast or max
      local count = math.min(held, max)
      local row = {
        key = spender.key,
        count = count,
        max = max,
        gold = spender.ability and count // perCast * perCast or 0,
        notch = perCast < max and perCast or nil,
        marks = spender.marks,
        perBlock = spender.perBlock,
        kept = not worn or nil,
      }
      if count >= (spender.goldAt or spender.goldFull and max or math.huge) then
        row.gold = count
      end
      models[spender.key] = row
      if spender.ability ~= nil then
        models.byAbility[spender.ability] = row
      end
    end
  end
  for name, row in pairs(reads.ammo or NO_ROWS) do
    models[name] = row
  end
  return models
end

return frames
