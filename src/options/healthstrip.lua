-- The top of the colour popup for a colour that can change with health: a check box that turns it on and, while it is
-- on, a strip for the health left and one for the missing health, each from no health to full in the colours that part
-- takes, with a mark for each colour, then the chosen mark's percent. A press on a mark chooses it and drags it, and
-- one elsewhere on a strip adds a mark there. src/options/colourpicker picks the chosen mark's colour.
local colour = require("src/lib/colour")
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local grid = require("src/options/grid")
local healthcolour = require("src/lib/healthcolour")
local paint = require("src/ui/paint")
local style = require("src/settings/style")
local swatch = require("src/ui/swatch")

local healthstrip = {}

local set = draw.set
local COLOURS = draw.WINDOW
local FONTS = draw.FONTS

local CHECK_H = 24
-- The strips' width and height, the height of the marks under them, and how far a mark reaches past a strip's ends.
local W, STRIP_H = grid.COLUMN_W, 20
local POINTER_H = 11
local REACH = 7
-- Each part's name over its strip, and the strip's top.
local PARTS = {
  { id = "left", label = "Health left", y = 44 },
  { id = "missing", label = "Missing health", y = 108 },
}
local LABEL_H = 16
-- A mark's percent under it, and the least room between two for both to show.
local PERCENT_W, PERCENT_H = 40, 12
local PERCENT_GAP = 32
local STEPPER_Y = 156
-- The height it takes with the space under it, turned off and on.
healthstrip.OFF_H = 32
healthstrip.ON_H = STEPPER_Y + 36

-- The colour a frame of rgb first blends to: red, or gold beside a red or green, which gold stands apart from however
-- the player sees colour.
local function lowColour(rgb)
  local hue, sat = colour.hsv(rgb)
  local near = sat > 0.5 and (hue < 20 or hue > 340 or hue > 80 and hue < 160)
  return near and "gold" or "red"
end

-- Draws a mark in rgb at x on canvas, the strip's top at y: a line across the strip and a pointer under it, edged in
-- edge.
local function addMark(canvas, x, y, rgb, edge)
  local foot = y + STRIP_H
  paint.rect(canvas, x - 2, y, 4, STRIP_H, draw.opaque(COLOURS.border))
  paint.rect(canvas, x - 1, y, 2, STRIP_H, draw.opaque(edge))
  for step = 0, 2 do
    paint.rect(canvas, x - 1 - 2 * step, foot + step, 2 + 4 * step, 1, draw.opaque(edge))
  end
  paint.rect(canvas, x - REACH, foot + 3, 2 * REACH, POINTER_H - 3, draw.opaque(edge))
  paint.rect(canvas, x - REACH + 2, foot + 4, 2 * REACH - 4, POINTER_H - 6, draw.opaque(rgb))
end

-- The strips at x, y on parent for setting, a src/options/colourpicker setting with health, open says whether it is
-- turned on. hold(box, handlers) holds a press on box, { x, y, w, h } on parent, as src/ui/grab's hold does, and
-- rechoose() runs once another mark is chosen. Returns { show(), mark }: mark is the chosen mark's colour as a setting
-- of its own, { get(), rgbOf(value), set(value, unsaved) }, or nil while turned off.
function healthstrip.create(parent, x, y, setting, open, hold, rechoose)
  local health = setting.health
  local layer = draw.new(ui.Layer, parent)
  draw.pos(layer, x - REACH, y)
  draw.size(layer, W + 2 * REACH, open and healthstrip.ON_H or healthstrip.OFF_H)
  local strip = {}
  -- Saves value, or with unsaved shows it, unless it is the one there.
  local function change(value, unsaved)
    if value ~= health.get() then
      health.set(value, unsaved)
    end
  end

  local function text(content, tx, ty, w, h)
    set(draw.windowText(layer, FONTS.body, ui.AlignMode.TOPLEFT, tx, ty, w, h), "content", content)
  end

  local check = controls.check(layer, REACH, (CHECK_H - controls.CHECK) // 2, function(ticked)
    local value, own = health.get(), setting.get()
    if value then
      health.set(healthcolour.turn(value, ticked))
    else
      health.set(healthcolour.new(own, lowColour(setting.rgbOf(own))))
    end
  end)
  text("Colour by health", REACH + controls.CHECK + 8, 0, W - controls.CHECK - 8, CHECK_H)

  if not open then
    function strip.show()
      check.show(false)
    end
    return strip
  end

  -- The part and the place in it of the chosen mark, whose colour the popup picks.
  local chosenPart, chosen = "left", #health.get().left
  local rgbs = { left = setting.rgbOf, missing = style.missingRgb(setting.rgbOf) }
  strip.mark = {
    get = function()
      return health.get()[chosenPart][chosen].colour
    end,
    rgbOf = function(value)
      return rgbs[chosenPart](value)
    end,
    set = function(value, unsaved)
      health.set(healthcolour.paint(health.get(), chosenPart, chosen, value), unsaved)
    end,
  }
  -- A held press: { from, part, chosen, at }, the value and the mark chosen before it, and where the mark it moves was
  -- pressed, or nil for one that moves none.
  local held = nil

  -- Each part's canvas, and what it last drew.
  local canvases, drawn = {}, {}
  for _, part in ipairs(PARTS) do
    text(part.label, REACH, part.y - LABEL_H, W, LABEL_H)
    local canvas = draw.new(ui.Canvas, layer)
    draw.pos(canvas, 0, part.y)
    draw.size(canvas, W + 2 * REACH, STRIP_H + POINTER_H + PERCENT_H)
    canvases[part.id] = canvas
  end
  text("At %", REACH, STEPPER_Y, 40, controls.H)
  local stepper = controls.stepper(layer, REACH + 44, STEPPER_Y, 0, 100, 1, function(n)
    -- A press on a strip takes the field's focus, which reports what was typed for the mark chosen before it.
    if held == nil then
      change(healthcolour.move(health.get(), chosenPart, chosen, n))
    end
  end)
  local function removeChosen()
    local value = healthcolour.remove(health.get(), chosenPart, chosen)
    chosen = math.min(chosen, #value[chosenPart])
    health.set(value)
    rechoose()
  end
  local remove = controls.buttonLine(layer, REACH + W, STEPPER_Y, { { label = "Remove", press = removeChosen } })[1]

  -- A percent's place across the canvas, and the nearest percent to a place.
  local function xOf(percent)
    return REACH + W * percent // 100
  end
  local function percentAt(px)
    return math.floor(clamp((px - REACH) / W, 0, 1) * 100 + 0.5)
  end

  -- Draws part's strip in stops and its marks, the one at top last and with its percent, and each other's percent there
  -- is room for. top is the chosen mark, or nil for the part without it.
  local function paintStrip(part, marks, stops, top)
    local canvas = canvases[part]
    canvas:Clear()
    local edge = draw.px(canvas, 1)
    paint.rect(canvas, REACH - edge, 0, W + 2 * edge, STRIP_H, draw.opaque(COLOURS.mutedText))
    paint.blend(canvas, REACH, edge, W, STRIP_H - 2 * edge, stops)
    local order, taken = { top }, {}
    for i = 1, #marks do
      if i ~= top then
        order[#order + 1] = i
      end
    end
    for n = #order, 1, -1 do
      local i = order[n]
      addMark(canvas, xOf(marks[i].at), 0, stops[i].rgb, i == top and COLOURS.ring or COLOURS.bronze)
    end
    for _, i in ipairs(order) do
      local at = xOf(marks[i].at)
      local room = true
      for _, other in ipairs(taken) do
        room = room and math.abs(at - other) >= PERCENT_GAP
      end
      if room then
        taken[#taken + 1] = at
        local left = math.floor(clamp(at - PERCENT_W // 2, 0, W + 2 * REACH - PERCENT_W))
        local rgb = i == top and COLOURS.text or COLOURS.mutedText
        local config = draw.textConfig(FONTS.small, ui.AlignMode.CENTRE, rgb)
        paint.text(canvas, left, STRIP_H + POINTER_H, PERCENT_W, PERCENT_H, marks[i].at .. "%", config)
      end
    end
  end

  -- Draws both strips where what they show changed.
  local function redraw()
    local value = health.get()
    local look, key = swatch.blend(setting)
    for _, part in ipairs(PARTS) do
      local top = part.id == chosenPart and chosen or nil
      local shown = key .. " " .. tostring(top)
      if shown ~= drawn[part.id] then
        drawn[part.id] = shown
        paintStrip(part.id, value[part.id], look[part.id], top)
      end
    end
  end
  draw.onRecolour(layer, function()
    drawn = {}
    redraw()
  end)

  function strip.show()
    local value = health.get()
    check.show(true)
    local marks = value[chosenPart]
    stepper.limit(healthcolour.range(value, chosenPart, chosen))
    stepper.show(marks[chosen].at)
    -- A mark alone colours its part at every health.
    stepper.fade(#marks == 1)
    remove.group.set("hidden", #marks == 1)
    redraw()
  end

  -- The mark within REACH of px and nearest it, or nil.
  local function markAt(marks, px)
    local found, best = nil, REACH + 1
    for i, mark in ipairs(marks) do
      local gap = math.abs(px - xOf(mark.at))
      if gap < best then
        found, best = i, gap
      end
    end
    return found
  end

  -- Chooses the mark at px across part, or adds one there while the part can take more.
  local function press(part, px)
    local value = health.get()
    local marks = value[part]
    held = { from = value, part = chosenPart, chosen = chosen }
    local i = markAt(marks, px)
    if i ~= nil then
      held.at = xOf(marks[i].at)
      chosenPart, chosen = part, i
      if part ~= held.part or i ~= held.chosen then
        rechoose()
      end
    elseif #marks < healthcolour.MOST then
      held.at = px
      local at = percentAt(px)
      value, i = healthcolour.add(value, part, at, style.stopRgb(swatch.blend(setting)[part], at))
      chosenPart, chosen = part, i
      health.set(value, true)
      rechoose()
    end
  end

  for _, part in ipairs(PARTS) do
    hold({ x = x - REACH, y = y + part.y, w = W + 2 * REACH, h = STRIP_H + POINTER_H }, {
      press = function(px)
        press(part.id, px)
      end,
      move = function(dx)
        if held.at ~= nil then
          change(healthcolour.move(health.get(), chosenPart, chosen, percentAt(held.at + dx)), true)
        end
      end,
      release = function()
        local value = health.get()
        if value ~= held.from then
          health.set(value)
        end
        held = nil
      end,
      -- Puts back what was there before the press.
      cancel = function()
        chosenPart, chosen = held.part, held.chosen
        health.set(held.from, true)
        held = nil
        rechoose()
      end,
    })
  end

  return strip
end

return healthstrip
