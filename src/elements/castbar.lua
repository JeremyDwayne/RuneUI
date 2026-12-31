-- The cast bar: the channelled ability's icon, name and time left over a fill that moves smoothly between
-- server ticks, with a spark at its edge and a mark at each hit.
local castbar = {}

local bardefs = require("src/settings/bardefs")
local barshell = require("src/elements/barshell")
local boxborder = require("src/elements/boxborder")
local colour = require("src/lib/colour")
local draw = require("src/ui/draw")
local fillbar = require("src/ui/fillbar")
local hudparts = require("src/elements/hudparts")

local style = require("src/settings/style")
local tileicon = require("src/settings/tileicon")
local set = draw.set
local pos = draw.pos
local rect = draw.rect
local FONTS = draw.FONTS
local COLOURS = draw.COLOURS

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

-- Fill colour by the channelled ability's src/track/cooldowns combat style, for Combat style. A channel with none
-- takes the bar's default colour.
local CAST_COLOURS = style.STYLE_COLOURS
local CAST_COLOUR = bardefs.BY_NAME.castbar.rgb
local ROLE = bardefs.BY_NAME.castbar.role
-- The time label's width, and how far the name and time sit in from the fill's ends in the left and right columns.
local CAST_TIME_W = 72
local LABEL_PAD = 5
-- The pixels between the icon and the fill.
local ICON_LINE = 1

-- The spark at the fill's edge: a white core with a glow of SPARK_GLOW thin white strips behind it, their alpha
-- rising evenly to GLOW_PEAK by the core, times the glow level. The level sits at GLOW_BASE and flashes on each
-- server tick, stepping down through FLASH_LEVELS over FLASH seconds, as the game's spark glow does.
local SPARK_GLOW = 12
local SPARK_CORE = 2
local GLOW_PEAK = 0.9
local GLOW_BASE = 0.5
local FLASH = 0.2
local FLASH_LEVELS = { 1, 0.8, 0.65 }

-- The cast bar on root, a src/elements/barshell: the channelled ability's icon, name and time left over a fill with a
-- spark at its edge and a mark at each hit inside it. A channel such as Rapid Fire empties the bar from right to
-- left, and a cast such as Snipe, whose model has isCast, fills it. update(model) takes a src/track/channel model, or
-- nil to hide the bar in its place, and fades a cancelled one out whatever comes meanwhile. step(seconds) moves the
-- fill smoothly up to the next server tick, and hides the bar once its last tick runs out.
function castbar.create(root)
  local layer = draw.new(ui.Layer, root)
  -- The labels go on layer, and the bar under them on a layer of its own.
  local body = draw.new(ui.Layer, layer)
  local border = boxborder.create(body)
  local track = rect(body, COLOURS.track, 1, 1, 0, 0)
  -- How far in from the bar's edges what it holds goes, and the fill's left edge and width, right of the icon, set by
  -- resize.
  local edge, barX, barWidth = 1, 0, 0
  local fill = fillbar.create(body, CAST_COLOUR, COLOURS.track, 0, 1, 0, 0)
  local marks = {}
  for i = 1, MAX_HITS do
    marks[i] = barMark(body, 0, 1, 0)
    set(marks[i], "hidden", true)
  end
  local sparkWidth = SPARK_GLOW + SPARK_CORE
  local spark = draw.new(ui.Layer, body)
  local glow = {}
  for i = 1, SPARK_GLOW do
    glow[i] = rect(spark, COLOURS.highlight, i - 1, 0, 1, 0)
  end
  local core = rect(spark, COLOURS.highlight, sparkWidth - SPARK_CORE, 0, SPARK_CORE, 0)
  -- The glow level shown, and seconds left in a flash.
  local glowLevel = nil
  local flashLeft = 0
  local iconBack = rect(body, tileicon.BACKGROUND, 1, 1, 0, 0)
  local icon = draw.new(ui.Sprite, body)
  border.cover()
  local name = draw.edgedText(layer, FONTS.body, ui.AlignMode.TOPLEFT, 0, 0, 0, 0)
  local time = draw.edgedText(layer, FONTS.body, ui.AlignMode.BOTTOMRIGHT, 0, 0, 0, 0)
  local bar
  -- The bar's part of the look shown, and its width.
  local own, width = nil, 0

  -- The fill's colour for a channel model: the bar's own, or in Combat style the ability's.
  local function castRgb(model)
    return own.rgb or colour.with(CAST_COLOURS[model.style] or CAST_COLOUR, own.opacity)
  end
  -- Every component the cancel fade dims. Marks hide on a cancel, so they are left out.
  local faded = { track, iconBack, icon, name, time, table.unpack(border.parts) }
  for _, part in ipairs(fill.parts) do
    faded[#faded + 1] = part
  end
  -- Seconds left showing a cancel, or nil.
  local cancelLeft = nil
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
        local along = barWidth * (model.isCast and share or 1 - share) + draw.px(layer, 0.5)
        pos(marks[placed], barX + draw.trim(layer, along), edge)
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

  -- Puts the spark's core at stop, hiding any part of it left of the fill.
  local function placeSpark(stop)
    local x = stop - sparkWidth
    pos(spark, x, edge)
    for i, strip in ipairs(glow) do
      set(strip, "hidden", x + i - 1 < barX)
    end
    set(core, "hidden", stop - SPARK_CORE < barX)
  end

  -- Fills the bar to the share of a cast spent or of a channel left, moves the spark to its edge and shades the
  -- marks.
  local function show(remaining)
    local share = remaining / current.duration
    if current.isCast then
      share = 1 - share
    end
    fill.setFill(share)
    placeSpark(barX + draw.trim(layer, barWidth * share))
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
    set(layer, "hidden", bar.hidden or current == nil)
    if current == nil then
      left = nil
      -- A channel shown before counts as another once nothing shows, as the sample fight's does on its return.
      if model == nil then
        shownStart = nil
      end
      return
    end
    set(iconBack, "hidden", model.icon == nil)
    set(icon, "hidden", model.icon == nil)
    if model.icon ~= nil then
      set(icon, "sprite", model.icon)
    end
    set(name, "content", model.name or "")
    fill.setColour(castRgb(model))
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

  -- Sizes every part for a w by h bar with margin round it, the icon a square filling its height, and redraws a running
  -- channel.
  local function resize(w, h, margin)
    local _
    _, _, w, h = draw.snap(layer, 0, 0, w, h)
    edge = border.place(0, 0, w, h, own.border)
    local inner = h - 2 * edge
    barX = edge + inner + draw.px(layer, ICON_LINE)
    barWidth = w - barX - edge
    hudparts.frame(layer, body, w, h, margin)
    for _, part in ipairs({ track, iconBack, icon }) do
      pos(part, edge, edge)
    end
    draw.size(track, w - 2 * edge, inner)
    fill.setBox(barX, edge, barWidth, inner)
    for _, mark in ipairs(marks) do
      draw.size(mark, draw.px(layer, 1), inner)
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

  -- The fills are all dark, so Auto keeps the text light.
  bar = barshell.create(layer, "castbar", function(newOwn, look, newWidth, margin)
    own, width = newOwn, newWidth
    resize(width, own.height, margin)
    fill.setShading(own.shading)
    fill.setTexture(own.texture, own.textureStrength)
    if current ~= nil then
      fill.setColour(castRgb(current))
    end
    local inner = own.height - 2 * edge
    for label, labelID in pairs({ [name] = "name", [time] = "time" }) do
      local text = hudparts.resolve(own.labels[labelID], look, ROLE, own.family)
      local w = labelID == "time" and CAST_TIME_W or math.max(0, width - barX - LABEL_PAD - CAST_TIME_W)
      local spot = { w = w, h = text.points + 4, padX = LABEL_PAD, padY = 0 }
      hudparts.placeLabel(label, text.setting, spot, margin + barX, margin + edge, barWidth, inner)
      hudparts.styleFont(label, text.font, look, false, text.rgb)
      set(label, "hidden", not text.on)
    end
  end)

  function bar.show()
    return bar.reveal(current == nil)
  end

  bar.update = update
  bar.step = step
  bar.show()
  return bar
end

return castbar
