-- The adrenaline bar: its fill and percent, a faint mark at each of the two markers, spender rows above or
-- below it as the look picks, thin bars of the familiar's lifepoints and special move points beyond them while a
-- familiar is out, and a global cooldown strip on the side that faces the cooldown groups.
local resourcebar = {}

local draw = require("src/draw")
local frames = require("src/frames")
local hudparts = require("src/hudparts")
local style = require("src/style")
local set = draw.set
local pos = draw.pos
local rect = draw.rect
local FONTS = draw.FONTS
local COLOURS = draw.COLOURS
local styleText = hudparts.styleText
local spenderRows = hudparts.spenderRows
local SPENDER_STEP = hudparts.SPENDER_STEP
local NO_SPENDERS = hudparts.NO_SPENDERS
local GOLD = hudparts.GOLD
local DEFAULT_LOOK = hudparts.DEFAULT_LOOK
local barMark = hudparts.barMark
local shadeMark = hudparts.shadeMark
-- The global cooldown strip: a dark track with a gold fill that runs from empty to full over the global
-- cooldown, STRIP_GAP from the bar and from whatever sits beyond it, in room the bounds always keep so nothing
-- moves when it shows.
local STRIP = 5
local STRIP_GAP = 2
local STRIP_ROOM = STRIP_GAP + STRIP + STRIP_GAP
-- How far turning the strip to the other side moves a bar anchored by its bounds.
resourcebar.STRIP_ROOM = STRIP_ROOM
-- A familiar bar's height, and the room it takes with the gap to what it sits beside.
local FAMILIAR_H = 14
local FAMILIAR_STEP = FAMILIAR_H + 2
local FAMILIAR_COLOURS = { life = COLOURS.familiarLife, points = COLOURS.familiarPoints }
local NO_BARS = {}
-- Room the adrenaline bar's layer keeps above its bar for spender rows, the familiar bars and the strip.
local BAR_Y = #frames.SPENDERS * SPENDER_STEP + #frames.FAMILIAR_BARS * FAMILIAR_STEP + STRIP_ROOM
-- Fill fraction at which the centred percent label sits entirely on the fill.
local PERCENT_ON_FILL = 0.56

-- A look.barWidth by look.barHeight adrenaline bar with its percent and a bar mark at each of its two markers,
-- and spender rows above or below it as look.spenders picks, with the familiar bars look.familiar shows beyond
-- them. Its bounds span the bar, the rows and familiar bars it shows and the strip's room. update(model) takes
-- a src/frames resource model and returns whether the bounds changed.
-- faceStrip(side) puts the strip on the bar's "top" or "bottom", and returns whether the bounds changed; strip
-- is the side it is on.
-- setGlobal(since, remaining, length) shows the strip for a global cooldown with remaining of its length
-- seconds left at the server tick since seconds ago, or hides it when remaining is nil, and step(since) fills
-- it, returning at once while it is hidden. update sets the bar easing to the model's fill, or jumps to it when the
-- bar was hidden, and ease(seconds) moves it on, doing nothing while the bar is still.
-- middle is the bar's vertical centre in its layer, which the strip and rows leave where it is.

function resourcebar.create(root)
  local layer = draw.new(ui.Layer, root)
  local rows = spenderRows(layer)
  local border = rect(layer, COLOURS.border, 0, BAR_Y, 0, 0)
  local track = rect(layer, COLOURS.track, 1, BAR_Y + 1, 0, 0)
  local fill = draw.bar(layer, COLOURS.adrenaline, COLOURS.track, 1, BAR_Y + 1, 0, 0)
  local markers = { barMark(layer, 0, BAR_Y + 1, 0), barMark(layer, 0, BAR_Y + 1, 0) }
  local percent = draw.edgedText(layer, FONTS.body, ui.AlignMode.CENTRE, 0, BAR_Y + 1, 0, 0)
  -- One bar per familiar bar a model can hold, each { edge, track, fill, text }, hidden.
  local familiarBars = {}
  for i = 1, #frames.FAMILIAR_BARS do
    familiarBars[i] = {
      rect(layer, COLOURS.border, 0, 0, 0, FAMILIAR_H),
      rect(layer, COLOURS.track, 1, 0, 0, FAMILIAR_H - 2),
      rect(layer, COLOURS.track, 1, 0, 0, FAMILIAR_H - 2),
      draw.edgedText(layer, FONTS.small, ui.AlignMode.CENTRE, 0, 0, 0, FAMILIAR_H),
    }
    draw.hideAll(familiarBars[i], true)
  end
  local stripTrack = rect(layer, COLOURS.border, 0, 0, 0, STRIP)
  local stripFill = rect(layer, GOLD, 0, 0, 0, STRIP - 2)
  local strip = { stripTrack, stripFill }
  draw.hideAll(strip, true)
  local bounds = { x = 0, y = 0, w = 0, h = 0 }
  local bar = { layer = layer, bounds = bounds, strip = "top" }
  -- The look shown, whether it wants dark text once the fill passes the label, the fill shown, the model shown,
  -- redrawn after a resize, the bar's height, the side the strip is on, and the global cooldown it shows as
  -- seconds left at the last server tick and its length, or nil.
  local shown = nil
  local bright = false
  local fillShown = 0
  local last = nil
  local barH = 0
  local stripSide = "top"
  local globalLeft = nil
  local globalLength = 0

  local function stylePercent()
    styleText(percent, "body", shown, bright and fillShown >= PERCENT_ON_FILL)
    for _, parts in ipairs(familiarBars) do
      styleText(parts[4], "small", shown, false)
    end
  end

  -- Lays out the spender rows and the familiar bars of the shown model and look, and fits the bounds to them;
  -- returns whether they moved.
  local function placeSpenders()
    local live = last ~= nil and not last.hidden
    local spenders = live and last.spenders or NO_SPENDERS
    if shown.spenders == "player" then
      spenders = NO_SPENDERS
    end
    local familiar = live and last.familiar or NO_BARS
    local w = bounds.w
    local rowsH = #spenders * SPENDER_STEP
    local familiarH = 0
    for _, shownBar in ipairs(familiar) do
      if shown.familiar[shownBar.key] then
        familiarH = familiarH + FAMILIAR_STEP
      end
    end
    local above = shown.spenders == "above"
    local top = stripSide == "top" and STRIP_ROOM or 0
    local bottom = STRIP_ROOM - top
    local rowsY = above and BAR_Y - top - rowsH or BAR_Y + barH + bottom + 2
    rows.show(spenders, w, rowsY)
    local familiarY = above and rowsY - familiarH or rowsY + rowsH
    local barY = familiarY
    for i, parts in ipairs(familiarBars) do
      local shownBar = familiar[i]
      if shownBar ~= nil and not shown.familiar[shownBar.key] then
        shownBar = nil
      end
      draw.hideAll(parts, shownBar == nil)
      if shownBar ~= nil then
        pos(parts[1], 0, barY)
        draw.width(parts[1], w)
        pos(parts[2], 1, barY + 1)
        draw.width(parts[2], w - 2)
        pos(parts[3], 1, barY + 1)
        draw.width(parts[3], math.floor((w - 2) * shownBar.fill + 0.5))
        set(parts[3], "rgb", FAMILIAR_COLOURS[shownBar.key])
        pos(parts[4], 0, barY)
        draw.size(parts[4], w, FAMILIAR_H)
        set(parts[4], "content", shownBar.text)
        barY = barY + FAMILIAR_STEP
      end
    end
    local y = BAR_Y - top - (above and rowsH + familiarH or 0)
    local h = barH + rowsH + familiarH + STRIP_ROOM
    if y == bounds.y and h == bounds.h then
      return false
    end
    bounds.y = y
    bounds.h = h
    return true
  end

  -- Width of the strip's gold fill, since seconds after the server tick: empty as the global cooldown starts and
  -- full as it ends.
  local function stripWidth(since)
    local done = (globalLength - globalLeft + since) / globalLength
    return math.floor((bounds.w - 2) * math.max(0, math.min(1, done)) + 0.5)
  end

  local function placeStrip()
    local y = stripSide == "top" and BAR_Y - STRIP_GAP - STRIP or BAR_Y + barH + STRIP_GAP
    pos(stripTrack, 0, y)
    draw.width(stripTrack, bounds.w)
    pos(stripFill, 1, y + 1)
  end

  -- Styles what depends on the fill drawn: the percent's colour and each marker's shade.
  local function styleFill()
    stylePercent()
    for i, marker in ipairs(last.markers) do
      shadeMark(markers[i], fillShown >= marker.at)
    end
  end

  local function update(model)
    local jump = last == nil or last.hidden
    last = model
    set(layer, "hidden", model.hidden)
    if model.hidden then
      return placeSpenders()
    end
    local w = bounds.w
    if jump then
      fillShown = model.fill
      fill.setFill(fillShown)
    else
      fill.easeTo(model.fill)
    end
    set(percent, "content", model.text)
    for i, marker in ipairs(model.markers) do
      pos(markers[i], math.min(math.floor(marker.at * (w - 2)), w - 3) + 1, BAR_Y + 1)
    end
    styleFill()
    return placeSpenders()
  end

  function bar.ease(seconds)
    if last == nil or last.hidden then
      return
    end
    local now = fill.step(seconds)
    if now ~= nil then
      fillShown = now
      styleFill()
    end
  end

  local function resize(w, h)
    barH = h
    bounds.w = w
    bar.middle = BAR_Y + h / 2
    draw.size(layer, w, 2 * BAR_Y + h + 2)
    draw.size(border, w, h)
    draw.size(track, w - 2, h - 2)
    fill.setBox(1, BAR_Y + 1, w - 2, h - 2)
    for _, mark in ipairs(markers) do
      draw.size(mark, 1, h - 2)
    end
    draw.size(percent, w, h - 2)
    placeStrip()
  end

  -- Restyles the bar for a src/style look, returning at once for the look it shows. Returns whether its bounds
  -- changed.
  function bar.setLook(look)
    if look == shown then
      return false
    end
    local resized = bounds.w ~= look.barWidth or barH ~= look.barHeight
    shown = look
    bright = look.auto and style.dark(COLOURS.adrenaline)
    if resized then
      resize(look.barWidth, look.barHeight)
    end
    fill.setTexture(look.texture)
    stylePercent()
    local moved = placeSpenders()
    if last ~= nil and resized then
      update(last)
    end
    return resized or moved
  end

  function bar.faceStrip(side)
    if side == nil or side == stripSide then
      return false
    end
    stripSide = side
    bar.strip = side
    placeStrip()
    return placeSpenders()
  end

  function bar.setGlobal(since, remaining, length)
    globalLeft = remaining
    globalLength = length or 0
    draw.hideAll(strip, remaining == nil)
    bar.step(since)
  end

  function bar.step(since)
    if globalLeft ~= nil then
      draw.width(stripFill, stripWidth(since))
    end
  end

  bar.update = update
  bar.setLook(DEFAULT_LOOK)
  return bar
end

return resourcebar
