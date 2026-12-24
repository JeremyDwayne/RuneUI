-- Builds display models for the player frame, target frame and resource bars from plain reads.
-- Pure: no client calls, so specs drive it with fake reads from src/game/adapter's shape.

local frames = {}

-- Unit frame lifepoints texts, with a sample of each.
frames.LIFEPOINTS = {
  { id = "short", label = "12.2K | 78%" },
  { id = "full", label = "12,242 / 15,695" },
  { id = "max", label = "12.2K / 15.6K" },
  { id = "amount", label = "12.2K" },
  { id = "percent", label = "78%" },
}

-- Those with room beside the name on the target's nameplate.
frames.PLATE_LIFEPOINTS = {}
for _, format in ipairs(frames.LIFEPOINTS) do
  if format.id ~= "full" then
    frames.PLATE_LIFEPOINTS[#frames.PLATE_LIFEPOINTS + 1] = format
  end
end

-- What the prayer label shows.
frames.PRAYER = { { id = "points", label = "Points" }, { id = "percent", label = "Percent" } }

-- Stacks that show on a bar of their own, by its src/settings/bardefs name as key, read from var, a VarPlayer name.
-- - max is the cap. perCast is what one cast of ability, a cooldown key, spends, max when nil. Whole casts turn gold.
-- - perBlock is the stacks one block of the bar stands for, 1 when nil.
-- - weapons lists the names a worn weapon's holds for its bar to show.
-- - goldFull turns a full bar gold, and goldAt one from that count, where the next hit or cast is empowered.
frames.SPENDERS = {
  {
    key = "souls",
    var = "COMBATV2_BUFF_NECROMANCY_RESIDUAL_SOUL_STACKS",
    max = 3,
    -- With a Soulbound lantern worn.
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
    -- While Berserk runs.
    berserkMax = 8,
  },
  {
    key = "bow",
    var = "COMBATV2_BUFF_PERFECT_EQUILIBRIUM_STACKS",
    max = 7,
    -- While Balance by Force runs, as balanceVar says.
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
    -- Counts at which the weapon gives more.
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
-- src/game/adapter's.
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

-- 6,800: n with its commas.
function frames.withCommas(n)
  local reversed = tostring(math.floor(n)):reverse():gsub("(%d%d%d)", "%1,")
  return (reversed:reverse():gsub("^,", ""))
end

-- Multiplies before dividing so 290 of 1000 reads 29%, not the 28% that 0.29 * 100 floors to.
function frames.percentText(part, whole)
  return math.floor(clamp(part, 0, whole) * 100 / whole) .. "%"
end

-- Adrenaline's base maximum in tenths of a percent.
local ADRENALINE_BASE = 1000

-- The max from a native "current/max" label such as "13,362/16,845", or nil.
function frames.labelMax(label)
  local max = label and label:match("/%s*([%d,]+)")
  return max and tonumber((max:gsub(",", "")))
end

-- 6,800 below ten thousand, 13.1K and 1.2M above, rounded down so it never overstates.
function frames.formatAmount(n)
  if n >= 1000000 then
    return oneDecimal(math.floor(n / 100000) / 10) .. "M"
  end
  if n >= 10000 then
    return oneDecimal(math.floor(n / 100) / 10) .. "K"
  end
  return frames.withCommas(n)
end

-- amount and percent, either of which may be nil, with a bar between, and the percent first with percentFirst.
local function beside(amount, percent, percentFirst)
  if amount == nil or percent == nil then
    return amount or percent or ""
  end
  return percentFirst and percent .. " | " .. amount or amount .. " | " .. percent
end

-- A unit frame's or nameplate's value text in a frames.LIFEPOINTS format from its lifepoints, percent text and max, any
-- of which may be nil, formatting only what the format shows. The full format joins lifepoints and max with a slash, or
-- with a bar to the percent when the max is unknown. A format whose part is missing falls back to the parts there are.
-- percentFirst puts a percent beside the lifepoints before them.
function frames.lifepointsText(format, lifepoints, percent, max, percentFirst)
  if format == "full" and lifepoints ~= nil then
    if max ~= nil then
      return frames.withCommas(lifepoints) .. " / " .. frames.withCommas(max)
    end
    return beside(frames.withCommas(lifepoints), percent, percentFirst)
  elseif format == "max" and lifepoints ~= nil and max ~= nil then
    return frames.formatAmount(lifepoints) .. " / " .. frames.formatAmount(max)
  elseif format == "amount" and lifepoints ~= nil then
    return frames.formatAmount(lifepoints)
  elseif format == "percent" and percent ~= nil then
    return percent
  end
  return beside(lifepoints and frames.formatAmount(lifepoints), percent, percentFirst)
end

-- reads: { available, name, lifepoints, lifepointsLabel, prayerValue, prayerLabel }. format is one of
-- frames.LIFEPOINTS, short when nil, and prayerFormat one of frames.PRAYER, points when nil or while the most prayer
-- does not read. percentFirst is lifepointsText's. Beside what the frame draws, the model holds lifepoints, max,
-- percent, prayer and prayerMax for its tooltip, each nil while unread.
function frames.player(reads, format, prayerFormat, percentFirst)
  if not reads.available or reads.lifepoints == nil then
    return { hidden = true }
  end
  local model = { hidden = false, name = reads.name or "" }
  local max = frames.labelMax(reads.lifepointsLabel)
  local percent
  if max ~= nil and max > 0 then
    model.fill = clamp(reads.lifepoints / max, 0, 1)
    percent = frames.percentText(reads.lifepoints, max)
  else
    max = nil
  end
  model.valueText = frames.lifepointsText(format, reads.lifepoints, percent, max, percentFirst)
  model.lifepoints, model.max, model.percent = reads.lifepoints, max, percent
  if reads.prayerValue ~= nil then
    -- The client counts prayer in tenths of a point.
    local points = math.floor(reads.prayerValue / 10)
    local prayerMax = frames.labelMax(reads.prayerLabel)
    model.prayerText = tostring(points)
    model.prayer, model.prayerMax = points, prayerMax
    if prayerMax ~= nil and prayerMax > 0 then
      model.prayerFill = clamp(points / prayerMax, 0, 1)
      if prayerFormat == "percent" then
        model.prayerText = frames.percentText(points, prayerMax)
      end
    end
  end
  return model
end

-- The most lifepoints an enemy with lifepoints left can have, or nil until that shows, as the game's target panel gives
-- only what is left: the boss bar's for the boss it names, else what the enemy had at 100%, kept in seen by target.
local function targetMax(reads, lifepoints, seen)
  local id, boss = reads.target, reads.bossMax
  if boss ~= nil and lifepoints ~= nil and boss > 0 and boss >= lifepoints then
    return boss
  elseif lifepoints == nil or seen == nil then
    return nil
  end
  if reads.healthPercent == 100 then
    seen[id] = lifepoints
  elseif seen[id] ~= nil and lifepoints > seen[id] then
    seen[id] = nil
  end
  return seen[id]
end

-- reads: { target = NPCTARGET, name, lifepointsLabel = "6,800", healthPercent = 0..100, bossMax, debuffs = { spriteID }
-- }, bossMax being the most lifepoints of a boss the boss bar names.
-- The lifepoints come from the native target panel, which can be unloaded while a target is set, so they can be
-- nil with a name and debuffs. The model's id tells one target from the next, and its lifepoints, max and percent are
-- for its tooltip and nameplate, each nil while unread.
-- format is one of frames.LIFEPOINTS, short when nil. seen is a table the caller keeps for what each enemy had at 100%,
-- emptied once there is no target, and percentFirst is lifepointsText's.
function frames.target(reads, format, seen, percentFirst)
  if reads.target == nil or reads.target == -1 or reads.lifepointsLabel == "N/A" then
    for id in pairs(seen or {}) do
      seen[id] = nil
    end
    return { hidden = true }
  end
  local model = { hidden = false, id = reads.target, name = reads.name or "", debuffs = reads.debuffs }
  local lifepoints = reads.lifepointsLabel and tonumber((reads.lifepointsLabel:gsub(",", "")))
  local percent
  if reads.healthPercent ~= nil then
    model.fill = clamp(reads.healthPercent / 100, 0, 1)
    percent = frames.percentText(reads.healthPercent, 100)
  end
  local max = targetMax(reads, lifepoints, seen)
  model.valueText = frames.lifepointsText(format, lifepoints, percent, max, percentFirst)
  model.lifepoints, model.max, model.percent = lifepoints, max, percent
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

-- The resource bars' models by src/settings/bardefs name, nil for one with nothing to show, and byAbility, each stack
-- bar's by the cooldown key of the ability that spends it. markers is { threshold, ultimate } in percent. reads
-- holds:
-- - adrenaline in tenths of a percent, and spenders, the stacks by var name
-- - lantern, berserk and balance, whether each effect on a cap is on, and wearing, whether each weapon bar's is worn
-- - familiar, { life, lifeMax, points } or nil with none out, and ammo, src/track/ammo rows or nil while no ammo bar
--   is on
function frames.resources(reads, markers)
  local models = { byAbility = {} }
  if reads.adrenaline ~= nil then
    -- The bar fills at 100% and stays full above it, as the game's does, while its text goes on to 120% and the like.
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
        -- How many stacks draw gold.
        gold = spender.ability and count // perCast * perCast or 0,
        -- Where a line marks one cast, on a bar that holds more.
        notch = perCast < max and perCast or nil,
        marks = spender.marks,
        perBlock = spender.perBlock,
        -- Whether the bar stays only for the stacks left after its weapon came off.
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
