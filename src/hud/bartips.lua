-- The tooltips of the player, target and boss frames, the combat mode, the resource bars, the cast bar and the ammo in
-- use, shown while Shift is held: what each one is, its numbers now, and a key to its colours and marks. They state
-- what the game shows and never what to press.
local bartips = {}

local bardefs = require("src/settings/bardefs")
local draw = require("src/ui/draw")
local frames = require("src/track/frames")
local style = require("src/settings/style")
local util = require("src/lib/util")

-- What builds and spends each stack bar's stacks, and its key: held is a filled block's label, full the highlighted
-- ones', nil for a bar that highlights none, and ready the state while a full bar buffs the next hit. marks are the
-- labels of a row's marks. buff and cooldown are the labels of an ammo's timers.
local STACKS = {
  souls = {
    info = "Soul Sap adds 1. Soul Strike spends 1 and Volley of Souls spends them all.",
    held = "Soul held",
    full = "At the most you can hold",
  },
  necrosis = {
    info = "Touch of Death adds 4. Finger of Death spends up to 6, each taking 10% off its adrenaline cost.",
    held = "Builds the next cast",
    full = "Makes a full cast",
  },
  sparks = {
    info = "The Omni guard's passive. Each basic attack adds 1, and at 5 the next one deals double damage.",
    held = "Building",
    full = "Next basic attack buffed",
    ready = "Next hit buffed",
  },
  reave = {
    info = "The Devourer's Guard's passive. Each basic attack adds 1, and at 4 the next one gives a Residual Soul.",
    held = "Building",
    full = "Next basic attack buffed",
    ready = "Next hit buffed",
  },
  ice = {
    info = "Hits with a dark ice or Leng weapon can add 1, for 2 minutes. Icy Tempest spends them all for more damage "
      .. "and less adrenaline.",
    held = "Stack held",
    full = "Full",
  },
  corruption = {
    info = "Each hit of Combust, Corruption Blast or Soulfire adds 1. They last 30 seconds from the last one.",
    held = "Under 25 stacks",
    full = "25 stacks or more",
    marks = { "10, more magic damage", "25, more adrenaline" },
  },
  bloodlust = {
    info = "Basic melee attacks add 1, or 2 while Berserk runs. At 4 the next Flurry, Hurricane or Assault is "
      .. "stronger.",
    held = "Stack held",
  },
  bow = {
    info = "Perfect Equilibrium, the bow's passive. Each hit adds 1, and the hit after the bar fills deals extra "
      .. "damage. Balance by Force cuts the bar to 3.",
    held = "Building",
    full = "Next hit buffed",
    ready = "Next hit buffed",
  },
  ammoStacks = {
    info = "Each hit with Deathspore arrows adds 1. At 12 the next ability that costs adrenaline is free for 9 "
      .. "seconds, and no stacks build for 30.",
    held = "Stack held",
    full = "Full",
    buff = "Free cast running",
    cooldown = "Cooldown, striped",
  },
  wenStacks = {
    info = "Basic abilities with Wen arrows add 1 a hit. At 10 the next stronger ability turns them into Icy "
      .. "Precision, more hit chance and damage for 9 seconds.",
    held = "Stack held",
    full = "Full",
    buff = "Icy Precision running",
  },
}
local NO_MARKS = {}

-- "12,242 / 15,695", or "12,242" while the most is unread.
local function amount(value, max)
  local text = frames.withCommas(value)
  return max and text .. " / " .. frames.withCommas(max) or text
end

-- A bar label's time, such as "7" or "7s", in seconds.
local function seconds(text)
  return text:match("^%d+$") and text .. "s" or text
end

-- Adds the row of the colour own, a bar's look, changes to past a value, when it does, to key.
local function addChange(key, own, unit)
  local change = own.change
  if change.when == "below" then
    key[#key + 1] = { rgb = change.rgb, label = "Below " .. change.at .. unit }
  elseif change.when == "above" then
    key[#key + 1] = { rgb = change.rgb, label = change.at .. unit .. " or more" }
  end
end

-- How many of row's two marks its count has passed, in words, or nil for neither.
local function marksPassed(row)
  if row.count >= row.marks[2] then
    return "Past both marks"
  end
  return row.count >= row.marks[1] and "Past the first mark" or nil
end

local function stackTip(name, row, own)
  local words = STACKS[name]
  local left, right = nil, row.count .. " of " .. row.max .. " stacks"
  if row.timer ~= nil then
    right = row.text
  elseif row.gold > 0 and row.notch ~= nil then
    local casts = row.gold // row.notch
    left = casts .. (casts == 1 and " full cast" or " full casts")
  elseif row.marks ~= nil then
    left = marksPassed(row)
  elseif row.gold > 0 then
    left = words.ready
  end
  local held = { rgb = own.rgb, label = words.held }
  local full = words.full and { rgb = own.gold, label = words.full }
  local key = { held, full }
  if full and row.notch ~= nil then
    -- The whole casts' blocks come first on a bar that holds more than one.
    key[1], key[2] = full, held
  end
  if own.shape == "bar" then
    for i in ipairs(row.marks or NO_MARKS) do
      key[#key + 1] = { rgb = own.rgb, label = words.marks[i], mark = true }
    end
  elseif row.perBlock ~= nil then
    key[#key + 1] = { rgb = draw.COLOURS.emptyBlock, label = "Empty, " .. row.perBlock .. " stacks a block" }
  end
  for _, timer in ipairs({ "buff", "cooldown" }) do
    if words[timer] ~= nil then
      key[#key + 1] = { rgb = own.timer[timer], label = words[timer] }
    end
  end
  addChange(key, own, " stacks")
  return { left = left, right = right, timed = row.timer ~= nil, info = words.info, key = key }
end

local MARKERS = { "threshold", "ultimate" }

local function adrenalineTip(model, own)
  local key, passed = {}, {}
  for i, marker in ipairs(model.markers) do
    local name = MARKERS[i]
    local percent = math.floor(marker.at * 100 + 0.5)
    key[i] = { rgb = own.rgb, label = name:gsub("^%l", string.upper) .. " marker, " .. percent .. "%", mark = true }
    if model.fill >= marker.at then
      passed[#passed + 1] = name
    end
  end
  addChange(key, own, "%")
  local left = "Below both markers"
  if #passed == #MARKERS then
    left = "Past both markers"
  elseif #passed == 1 then
    left = "Past the " .. passed[1] .. " marker"
  end
  return {
    left = left,
    right = model.text,
    info = "Basic abilities build it and stronger abilities spend it. It drains out of combat.",
    key = key,
  }
end

local function familiarTip(left, right, info, own)
  local key = {}
  addChange(key, own, "%")
  return { left = left, right = right, info = info, key = key }
end

local function castTip(model, own)
  if model.cancelled then
    return { left = "Cancelled" }
  end
  local rgb = own.rgb or style.STYLE_COLOURS[model.style] or bardefs.BY_NAME.castbar.rgb
  return {
    title = model.name,
    right = string.format("%.1fs", model.ticksLeft * util.TICK),
    timed = true,
    under = string.format("%.1fs in all", model.duration),
    info = model.isCast and "The ability you are casting. The bar fills until it goes off."
      or "The ability you are channelling. The bar empties until it ends.",
    key = model.hits and { { rgb = rgb, label = "A hit lands", mark = true } },
  }
end

local function ammoTip(model)
  local left, right = nil, nil
  if model.earned ~= nil then
    right = seconds(model.earned.text)
  elseif model.cooldown ~= nil then
    left, right = "Cooldown", seconds(model.cooldown)
  elseif model.count ~= nil then
    right = model.count .. " of " .. model.max .. " stacks"
  end
  local info = model.bar and STACKS[model.bar].info or "The ammo in use, or with a magic weapon the spell."
  local timed = model.earned ~= nil or model.cooldown ~= nil
  return { icon = model.icon, title = model.name, left = left, right = right, timed = timed, info = info }
end

-- What the game does in each src/track/combatmode mode, "manual" for its nil.
local MODES = {
  manual = { name = "Manual", info = "You use each ability yourself." },
  revolution = { name = "Revolution", info = "The game uses the abilities in your main action bar's first slots." },
  auto = { name = "Auto Revolution", info = "The game fills your main action bar and uses the abilities on it." },
  classic = { name = "Classic", info = "You attack without abilities." },
}

local function modeTip(model)
  local mode = MODES[model.mode or "manual"]
  local retaliates = nil
  if model.retaliates ~= nil then
    retaliates = model.retaliates and "Retaliate on" or "Retaliate off"
  end
  local targets = ""
  if model.multiple ~= nil then
    targets = model.multiple and ", multiple targets" or ", single target"
  end
  return {
    title = "Combat mode",
    left = mode.name .. targets,
    right = retaliates,
    info = mode.info .. " With auto retaliate on, you attack back when something attacks you.",
  }
end

-- Each element's tooltip from its display model, its bar's look and the whole look. A bar's title is its label unless
-- its tooltip gives one.
local TIPS = {
  player = function(model, _, look)
    local key = { { rgb = look.player, label = "Lifepoints" } }
    if model.prayer ~= nil then
      key[2] = { rgb = look.prayer, label = "Prayer, " .. amount(model.prayer, model.prayerMax) }
    end
    return {
      title = "Lifepoints and prayer",
      left = amount(model.lifepoints, model.max),
      right = model.percent,
      info = "Lifepoints are your health. Prayer points drain while a prayer or curse is on.",
      key = key,
    }
  end,
  target = function(model)
    return {
      title = model.name ~= "" and model.name or "Target",
      left = model.lifepoints and amount(model.lifepoints, model.max),
      right = model.percent,
      info = "What you are attacking and the lifepoints it has left.",
    }
  end,
  boss = function(model)
    local marked = model.marks ~= nil and model.marks[1] ~= nil
    return {
      title = model.name ~= "" and model.name or "Boss",
      left = model.lifepoints and amount(model.lifepoints, model.max),
      right = model.percent,
      info = "What the game's boss bar shows: the boss's lifepoints, or a shield or another bar in their place.",
      key = marked and { { rgb = model.colour, label = "A phase starts", mark = true } } or nil,
    }
  end,
  combatMode = modeTip,
  ammoIcon = ammoTip,
  ammoText = ammoTip,
  resource = adrenalineTip,
  familiarLife = function(model, own)
    return familiarTip(nil, model.text, "Your familiar's health. It dies at 0.", own)
  end,
  familiarPoints = function(model, own)
    local points = math.floor(model.fill * frames.FAMILIAR_POINTS + 0.5)
    local info = "Your familiar's special move spends these. It holds 60 and gets 15 back every 30 seconds."
    return familiarTip(points .. " of " .. frames.FAMILIAR_POINTS .. " points", model.text, info, own)
  end,
  castbar = castTip,
}

-- The src/ui/tooltip content of the element called name, from the model it shows, or nil when it shows none.
function bartips.content(name, model, look)
  local def = bardefs.BY_NAME[name]
  local own = look.bars[name]
  local content
  if name == "globalbar" then
    content = {
      info = "The wait after an ability before most others can be used: 3 ticks, or 1.8 seconds.",
      key = { { rgb = own.rgb, label = "One tick, 0.6 seconds" } },
    }
  elseif model == nil or model.hidden then
    return nil
  elseif STACKS[name] ~= nil then
    content = stackTip(name, model, own)
  else
    content = TIPS[name](model, own, look)
  end
  content.title = content.title or def.label
  content.around = true
  return content
end

-- Every element with one of these tooltips: the frames, the combat mode, the ammo displays and each
-- src/settings/bardefs bar.
bartips.NAMES = { "player", "target", "boss", "combatMode", "ammoIcon", "ammoText" }
for _, def in ipairs(bardefs.BARS) do
  bartips.NAMES[#bartips.NAMES + 1] = def.name
end

-- Gives each element in NAMES a transparent cover that takes the hover and lets clicks through to the game. deps: {
-- elements = the HUD's elements by name, tooltip = src/ui/tooltip, model(name) = the model an element shows or nil,
-- look() = the look it shows }. update() fits each cover to its element, or to the first part of one whose others have
-- tooltips of their own, and redraws the tooltip showing, each server tick.
function bartips.create(deps)
  local items = {}
  for i, name in ipairs(bartips.NAMES) do
    local element = deps.elements[name]
    local cover = draw.rect(element.layer, draw.COLOURS.border, 0, 0, 0, 0)
    draw.set(cover, "alpha", 0)
    items[i] = { name = name, element = element, edge = cover, x = 0, y = 0, w = 0, h = 0 }
  end
  local hover

  local function show(i)
    local item = items[i]
    local layer = item.element.layer
    local content = not layer.hidden and bartips.content(item.name, deps.model(item.name), deps.look())
    if not content then
      hover.clear()
      return
    end
    deps.tooltip.show(content, layer, item.x, item.y, item.h, item.w)
  end
  hover = deps.tooltip.hover(items, show)

  local tips = {}
  function tips.update()
    for _, item in ipairs(items) do
      local bounds, origin = item.element.bounds.first or item.element.bounds, item.element.origin
      item.x, item.y = bounds.x + (origin and origin.x or 0), bounds.y + (origin and origin.y or 0)
      item.w, item.h = bounds.w, bounds.h
      draw.pos(item.edge, item.x, item.y)
      draw.size(item.edge, item.w, item.h)
    end
    if hover.index ~= nil then
      show(hover.index)
    end
  end
  return tips
end

return bartips
