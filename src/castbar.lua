-- The cast bar: the channelled ability's icon, name and time left over a fill that moves smoothly between
-- server ticks, with a spark at its edge and a mark at each hit.
local castbar = {}

local bardefs = require("src/bardefs")
local draw = require("src/draw")
local hudparts = require("src/hudparts")
local labels = require("src/labels")
local style = require("src/style")
local tileicon = require("src/tileicon")
local set = draw.set
local pos = draw.pos
local rect = draw.rect
local FONTS = draw.FONTS
local COLOURS = draw.COLOURS
local DEFAULT_LOOK = hudparts.DEFAULT_LOOK
local barMark = hudparts.barMark
local shadeMark = hudparts.shadeMark
-- Hit marks built for the cast bar, more than any channel deals.
local MAX_HITS = 12
local NO_HITS = {}

-- Ticks left as the game's cast bar writes them: "4.2s", "3s".
local function castSeconds(ticks)
  local tenths = ticks * 6
  if tenths % 10 == 0 then
    return (tenths // 10) .. "s"
  end
  return string.format("%d.%ds", tenths // 10, tenths % 10)
end

-- A cancelled channel shows "Cancelled" for CANCEL_HOLD seconds, then the bar fades out over CANCEL_FADE seconds
-- in CANCEL_STEPS alpha steps, from 0.8 down to 0.
local CANCEL_HOLD = 0.6
local CANCEL_FADE = 0.4
local CANCEL_STEPS = 5

-- Fill colour by the channelled ability's src/cooldowns combat style, for Combat style. A channel with none takes
-- the bar's default colour.
local CAST_COLOURS = style.STYLE_COLOURS
local CAST_COLOUR = bardefs.BY_NAME.castbar.rgb
local ROLE = bardefs.BY_NAME.castbar.role
-- The time label's width, and how far the name and time sit in from the fill's ends in the left and right columns.
local CAST_TIME_W = 72
local LABEL_PAD = 5

-- The spark at the fill's edge: a 2px white core with a glow of SPARK_GLOW 1px white strips behind it, their alpha
-- rising evenly to GLOW_PEAK by the core, times the glow level. The level sits at GLOW_BASE and flashes on each
-- server tick, stepping down through FLASH_LEVELS over FLASH seconds, as the game's spark glow does.
local SPARK_GLOW = 12
local SPARK_CORE = 2
local GLOW_PEAK = 0.9
local GLOW_BASE = 0.5
local FLASH = 0.2
local FLASH_LEVELS = { 1, 0.8, 0.65 }

-- The size look.bars.castbar gives: the channelled ability's icon, its name, and its time left as "1.2s" where their
-- labels' settings put them, left and right by default, over a fill in the look's colour, or its combat style's colour
-- for nil, with a spark at the fill's edge and a bar mark at each hit that lands inside the bar rather than at its
-- ends. A cancelled channel shows "Cancelled" in place of its time, hides its spark and marks, and fades out, whatever
-- updates arrive meanwhile. The fill moves as the game's does: a channel such as Rapid Fire empties it from right to
-- left, and a cast such as Snipe, whose model has isCast, fills it from left to right. update takes a src/channel
-- model, or nil to hide the bar while keeping its bounds, so anchored elements stay put. The time steps with the
-- model's ticks left, as the game's label does, and each new count sets the fill to that tick. step(seconds) moves the
-- fill on smoothly up to the next tick, hides the bar once its last tick runs out, and does nothing between channels.
-- show() and conceal(room) let the bar show and keep it hidden, keeping its place when room is true, and return whether
-- its bounds changed.
function castbar.create(root)
  local layer = draw.new(ui.Layer, root)
  local border = rect(layer, COLOURS.border, 0, 0, 0, 0)
  local track = rect(layer, COLOURS.track, 1, 1, 0, 0)
  -- The bar's left edge and width, right of the icon, set by resize.
  local barX = 0
  local barWidth = 0
  local fill = draw.bar(layer, CAST_COLOUR, COLOURS.track, 0, 1, 0, 0)
  local marks = {}
  for i = 1, MAX_HITS do
    marks[i] = barMark(layer, 0, 1, 0)
    set(marks[i], "hidden", true)
  end
  local sparkWidth = SPARK_GLOW + SPARK_CORE
  local spark = draw.new(ui.Layer, layer)
  local glow = {}
  for i = 1, SPARK_GLOW do
    glow[i] = rect(spark, COLOURS.highlight, i - 1, 0, 1, 0)
  end
  local core = rect(spark, COLOURS.highlight, sparkWidth - SPARK_CORE, 0, SPARK_CORE, 0)
  -- The glow level shown, and seconds left in a flash.
  local glowLevel = nil
  local flashLeft = 0
  local iconBack = rect(layer, tileicon.BACKGROUND, 1, 1, 0, 0)
  local icon = draw.new(ui.Sprite, layer)
  icon:SetPos(1, 1)
  local name = draw.edgedText(layer, FONTS.body, ui.AlignMode.TOPLEFT, 0, 0, 0, 0)
  local time = draw.edgedText(layer, FONTS.body, ui.AlignMode.BOTTOMRIGHT, 0, 0, 0, 0)
  local bounds = { x = 0, y = 0, w = 0, h = 0 }
  local bar = { layer = layer, bounds = bounds }
  -- The look shown and the bar's part of it, whether a channel may show and whether the bar keeps its place if not.
  local shown, own = nil, nil
  local away, room = false, true
  -- Every component the cancel fade dims. Marks hide on a cancel, so they are left out.
  local faded = { border, track, iconBack, icon, name, time }
  for _, part in ipairs(fill.parts) do
    faded[#faded + 1] = part
  end
  -- Seconds left showing a cancel, or nil.
  local cancelLeft = nil
  set(layer, "hidden", true)
  -- The shown channel's model and seconds left, nil once it ends, the start of the latest channel shown and the
  -- ticks left its label shows.
  local current = nil
  local left = nil
  local shownStart = nil
  local shownTicks = nil
  -- Seconds into the channel of each shown mark, the start and hit count they were placed for, and how many the
  -- fill has passed.
  local markAt = {}
  local placedFor = nil
  local placedHits = nil
  local placedCast = nil
  local placed = 0
  local passedShown = nil

  local function placeMarks(model)
    placedFor = model.start
    placedHits = model.hits and #model.hits
    placedCast = model.isCast
    placed = 0
    passedShown = nil
    for _, at in ipairs(model.hits or NO_HITS) do
      if at > 0 and at < model.duration and placed < MAX_HITS then
        placed = placed + 1
        markAt[placed] = at
        local share = at / model.duration
        pos(marks[placed], barX + math.floor(barWidth * (model.isCast and share or 1 - share) + 0.5), 1)
      end
    end
    for i, mark in ipairs(marks) do
      set(mark, "hidden", i > placed)
    end
  end

  -- Shades the marks the fill covers after the seconds spent, only when its edge passes one.
  local function shadeMarks(spent)
    local passed = 0
    for i = 1, placed do
      if markAt[i] <= spent then
        passed = i
      end
    end
    if passed == passedShown then
      return
    end
    passedShown = passed
    for i = 1, placed do
      shadeMark(marks[i], (i <= passed) == (current.isCast == true))
    end
  end

  local function setGlow(level)
    if level == glowLevel then
      return
    end
    glowLevel = level
    for i, strip in ipairs(glow) do
      set(strip, "alpha", GLOW_PEAK * level * i / SPARK_GLOW)
    end
  end

  -- Puts the spark's core at edge, hiding any part of it left of the fill.
  local function placeSpark(edge)
    local x = edge - sparkWidth
    pos(spark, x, 1)
    for i, strip in ipairs(glow) do
      set(strip, "hidden", x + i - 1 < barX)
    end
    set(core, "hidden", edge - SPARK_CORE < barX)
  end

  -- Fills the bar to the share of a cast spent or of a channel left, moves the spark to its edge and shades the marks.
  local function show(remaining)
    local share = remaining / current.duration
    if current.isCast then
      share = 1 - share
    end
    fill.setFill(share)
    placeSpark(barX + math.floor(barWidth * share))
    shadeMarks(current.duration - remaining)
  end

  local function setAlpha(alpha)
    for _, part in ipairs(faded) do
      set(part, "alpha", alpha)
    end
  end

  -- Hides the bar and ends its channel.
  local function finish()
    current = nil
    left = nil
    cancelLeft = nil
    set(layer, "hidden", true)
    setAlpha(1)
  end

  local function update(model)
    local cancel = model ~= nil and model.cancelled
    if cancelLeft ~= nil and (model == nil or cancel or model.start == shownStart) then
      return
    end
    if cancel then
      if current ~= nil and model.start == shownStart then
        cancelLeft = CANCEL_HOLD + CANCEL_FADE
        set(time, "content", "Cancelled")
        draw.hideAll(marks, true)
        set(spark, "hidden", true)
      else
        finish()
      end
      return
    end
    if cancelLeft ~= nil then
      finish()
    end
    if model ~= nil and model.start ~= shownStart then
      shownStart = model.start
      left = model.duration
      shownTicks = nil
    end
    if model ~= nil and left ~= nil and model.ticksLeft ~= shownTicks then
      shownTicks = model.ticksLeft
      left = model.ticksLeft * 6 / 10
      flashLeft = FLASH
      set(time, "content", castSeconds(shownTicks))
      setGlow(FLASH_LEVELS[1])
    end
    current = left ~= nil and model or nil
    set(layer, "hidden", away or current == nil)
    if current == nil then
      left = nil
      return
    end
    set(iconBack, "hidden", model.icon == nil)
    set(icon, "hidden", model.icon == nil)
    if model.icon ~= nil then
      set(icon, "sprite", model.icon)
    end
    set(name, "content", model.name or "")
    fill.setColour(own.rgb or CAST_COLOURS[model.style] or CAST_COLOUR)
    set(spark, "hidden", false)
    if model.start ~= placedFor or (model.hits and #model.hits) ~= placedHits or model.isCast ~= placedCast then
      placeMarks(model)
    end
    show(left)
  end

  local function step(seconds)
    if current == nil then
      return
    end
    if cancelLeft ~= nil then
      cancelLeft = cancelLeft - seconds
      if cancelLeft <= 0 then
        finish()
      elseif cancelLeft < CANCEL_FADE then
        setAlpha((math.ceil(cancelLeft / CANCEL_FADE * CANCEL_STEPS) - 1) / CANCEL_STEPS)
      end
      return
    end
    if flashLeft > 0 then
      flashLeft = flashLeft - seconds
      local steps = #FLASH_LEVELS
      setGlow(flashLeft > 0 and FLASH_LEVELS[steps + 1 - math.ceil(flashLeft / FLASH * steps)] or GLOW_BASE)
    end
    left = math.max(left - seconds, (shownTicks - 1) * 6 / 10)
    if left > 0 then
      show(left)
    else
      finish()
    end
  end

  local function setBounds()
    local w, h = own.width, own.height
    if away and not room then
      w, h = 0, 0
    end
    local moved = bounds.w ~= w or bounds.h ~= h
    bounds.w, bounds.h = w, h
    return moved
  end

  -- Sizes every part for a w by h bar, the icon a square filling its height, and redraws a running channel.
  local function resize(w, h)
    local inner = h - 2
    barX = inner + 2
    barWidth = w - inner - 3
    draw.size(layer, w, h)
    draw.size(border, w, h)
    draw.size(track, w - 2, inner)
    fill.setBox(barX, 1, barWidth, inner)
    for _, mark in ipairs(marks) do
      draw.size(mark, 1, inner)
    end
    draw.size(spark, sparkWidth, inner)
    for _, strip in ipairs(glow) do
      draw.size(strip, 1, inner)
    end
    draw.size(core, SPARK_CORE, inner)
    draw.size(iconBack, inner, inner)
    draw.size(icon, inner, inner)
    if current ~= nil and cancelLeft == nil then
      placeMarks(current)
      show(left)
    end
  end

  -- Restyles the bar for a src/style look, returning at once for the look it shows. Returns whether its bounds
  -- changed. Its fills are all dark, so Auto keeps the text light.
  function bar.setLook(look)
    if look == shown then
      return false
    end
    local old = own
    shown, own = look, look.bars.castbar
    if old == nil or old.width ~= own.width or old.height ~= own.height then
      resize(own.width, own.height)
    end
    fill.setTexture(own.texture)
    if current ~= nil then
      fill.setColour(own.rgb or CAST_COLOURS[current.style] or CAST_COLOUR)
    end
    local inner = own.height - 2
    for label, labelID in pairs({ [name] = "name", [time] = "time" }) do
      local setting = own.labels[labelID]
      local points = labels.points(setting, look, ROLE)
      local w = labelID == "time" and CAST_TIME_W or math.max(0, own.width - barX - LABEL_PAD - CAST_TIME_W)
      local spot = { w = w, h = points + 4, padX = LABEL_PAD, padY = 0 }
      hudparts.placeLabel(label, setting, spot, barX, 1, barWidth, inner)
      hudparts.styleFont(label, labels.font(setting, look, ROLE, own.family), look, false, labels.rgb(setting.colour))
      set(label, "hidden", not setting.on)
    end
    return setBounds()
  end

  function bar.show()
    away = false
    set(layer, "hidden", current == nil)
    return setBounds()
  end

  function bar.conceal(keep)
    away, room = true, keep
    set(layer, "hidden", true)
    return setBounds()
  end

  bar.update = update
  bar.step = step
  bar.setLook(DEFAULT_LOOK)
  return bar
end

return castbar
