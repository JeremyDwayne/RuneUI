-- The top of the colour popup for a colour that can change with health: a check box that turns it on and, while it is
-- on, a strip for the health left and one for the missing health, each from no health to full in the colours that part
-- takes, with a mark for each colour, then the chosen mark's percent. A press on a mark chooses it and drags it, and
-- one elsewhere on a strip adds a mark there. src/options/colourpicker takes the presses and picks the chosen mark's
-- colour.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local form = require("src/ui/form")
local healthcolour = require("src/lib/healthcolour")
local style = require("src/settings/style")

local healthstrip = {}

local set = draw.set
local COLOURS = draw.WINDOW
local FONTS = draw.FONTS

local CHECK = 20
local CHECK_H = 24
-- The strips, the marks under them, and how far a mark reaches past a strip's ends.
local W, STRIP_H = 320, 20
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
local REMOVE_W = 92
-- The height it takes with the space under it, turned off and on.
healthstrip.OFF_H = 32
healthstrip.ON_H = STEPPER_Y + 36
-- The hit area over each part's strip and its marks, from the top left corner of the whole.
healthstrip.HITS = {}
for _, part in ipairs(PARTS) do
  healthstrip.HITS[part.id] = { x = -REACH, y = part.y, w = W + 2 * REACH, h = STRIP_H + POINTER_H }
end

-- The colour a frame of rgb first blends to: red, or gold beside a red or green, which gold stands apart from however
-- the player sees colour.
local function lowColour(rgb)
  local hue, sat = style.hsv(rgb)
  local near = sat > 0.5 and (hue < 20 or hue > 340 or hue > 80 and hue < 160)
  return near and "gold" or "red"
end

-- Draws a mark in rgb at x on canvas, the strip's top at y: a line across the strip and a pointer under it, edged in
-- edge.
local function addMark(canvas, x, y, rgb, edge)
  local foot = y + STRIP_H
  canvas:AddRectangle(x - 2, y, 4, STRIP_H, draw.opaque(COLOURS.border))
  canvas:AddRectangle(x - 1, y, 2, STRIP_H, draw.opaque(edge))
  for step = 0, 2 do
    canvas:AddRectangle(x - 1 - 2 * step, foot + step, 2 + 4 * step, 1, draw.opaque(edge))
  end
  canvas:AddRectangle(x - REACH, foot + 3, 2 * REACH, POINTER_H - 3, draw.opaque(edge))
  canvas:AddRectangle(x - REACH + 2, foot + 4, 2 * REACH - 4, POINTER_H - 6, draw.opaque(rgb))
end

-- The strips at x, y on parent for setting, a src/options/colourpicker setting with health, open says whether it is
-- turned on. rechoose() runs once Remove has chosen another mark. Returns { layer, part, chosen, rgbOf(value), show(),
-- close(), press(part, px), drag(px), drop(), cancel() }: part and chosen name the mark whose colour the popup picks,
-- rgbOf gives a colour of that part's as rgb, close comes before the layer is destroyed, and press returns whether the
-- mark at px across part's hit area is another than the one chosen, and holds it until drop saves it or cancel puts
-- back what was there before.
function healthstrip.create(parent, x, y, setting, open, rechoose)
  local health = setting.health
  local layer = draw.new(ui.Layer, parent)
  draw.pos(layer, x - REACH, y)
  draw.size(layer, W + 2 * REACH, open and healthstrip.ON_H or healthstrip.OFF_H)
  local strip = { layer = layer, part = "left", chosen = open and #health.get().left or nil }
  local rgbs = { left = setting.rgbOf, missing = style.missingRgb(setting.rgbOf) }
  function strip.rgbOf(value)
    return rgbs[strip.part](value)
  end
  -- Saves value, or with unsaved shows it, unless it is the one there.
  local function change(value, unsaved)
    if value ~= health.get() then
      health.set(value, unsaved)
    end
  end
  -- A held press: { from, part, chosen, grab }, the value and the mark chosen before it, and the cursor's offset from
  -- the mark it moves.
  local held = nil

  local function text(content, tx, ty, w, h)
    set(draw.windowText(layer, FONTS.body, ui.AlignMode.TOPLEFT, tx, ty, w, h), "content", content)
  end

  local check = controls.check(layer, REACH, (CHECK_H - CHECK) // 2, CHECK, function(ticked)
    local value, own = health.get(), setting.get()
    if value then
      health.set(healthcolour.turn(value, ticked))
    else
      health.set(healthcolour.new(own, lowColour(setting.rgbOf(own))))
    end
  end)
  text("Colour by health", REACH + CHECK + 8, 0, W - CHECK - 8, CHECK_H)

  if not open then
    function strip.show()
      check.show(false)
    end
    function strip.close() end
    return strip
  end

  -- Each part's canvas, and what it last drew.
  local canvases, drawn = {}, {}
  for _, part in ipairs(PARTS) do
    text(part.label, REACH, part.y - LABEL_H, W, LABEL_H)
    local canvas = draw.new(ui.Canvas, layer)
    draw.pos(canvas, 0, part.y)
    draw.size(canvas, W + 2 * REACH, STRIP_H + POINTER_H + PERCENT_H)
    canvases[part.id] = canvas
  end
  text("At %", REACH, STEPPER_Y, 40, 28)
  local stepper = controls.stepper(layer, REACH + 44, STEPPER_Y, 0, 100, 1, function(n)
    -- A press on a strip takes the field's focus, which reports what was typed for the mark chosen before it.
    if held == nil then
      change(healthcolour.move(health.get(), strip.part, strip.chosen, n))
    end
  end)
  strip.close = stepper.close
  local remove = controls.button(layer, "Remove", REACH + W - REMOVE_W, STEPPER_Y, REMOVE_W, 28, "dark", function()
    local value = healthcolour.remove(health.get(), strip.part, strip.chosen)
    strip.chosen = math.min(strip.chosen, #value[strip.part])
    health.set(value)
    rechoose()
  end)

  -- A percent's place across the canvas, and the nearest percent to a place.
  local function xOf(percent)
    return REACH + W * percent // 100
  end
  local function percentAt(px)
    return math.floor(clamp((px - REACH) / W, 0, 1) * 100 + 0.5)
  end

  -- Draws part's strip in stops and its marks, the one at chosen last and with its percent, and each other's percent
  -- there is room for. chosen is nil for the part without the mark chosen.
  local function paint(part, marks, stops, chosen)
    local canvas = canvases[part]
    canvas:Clear()
    canvas:AddRectangle(REACH - 1, 0, W + 2, STRIP_H, draw.opaque(COLOURS.mutedText))
    draw.addBlend(canvas, REACH, 1, W, STRIP_H - 2, stops)
    local order, taken = { chosen }, {}
    for i = 1, #marks do
      order[#order + 1] = i ~= chosen and i or nil
    end
    for n = #order, 1, -1 do
      local i = order[n]
      addMark(canvas, xOf(marks[i].at), 0, stops[i].rgb, i == chosen and COLOURS.ring or COLOURS.bronze)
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
        local rgb = i == chosen and COLOURS.text or COLOURS.mutedText
        local config = draw.textConfig(FONTS.small, ui.AlignMode.CENTRE, rgb)
        canvas:AddText(left, STRIP_H + POINTER_H, PERCENT_W, PERCENT_H, marks[i].at .. "%", config)
      end
    end
  end

  function strip.show()
    local value = health.get()
    local look, key = form.blend(setting)
    check.show(true)
    local marks = value[strip.part]
    stepper.limit(healthcolour.range(value, strip.part, strip.chosen))
    stepper.show(marks[strip.chosen].at)
    -- A mark alone colours its part at every health.
    stepper.fade(#marks == 1)
    remove.group.set("hidden", #marks == 1)
    for _, part in ipairs(PARTS) do
      local chosen = part.id == strip.part and strip.chosen or nil
      local shown = key .. " " .. tostring(chosen)
      if shown ~= drawn[part.id] then
        drawn[part.id] = shown
        paint(part.id, value[part.id], look[part.id], chosen)
      end
    end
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

  function strip.press(part, px)
    local value = health.get()
    local marks = value[part]
    held = { from = value, part = strip.part, chosen = strip.chosen, grab = 0 }
    local i = markAt(marks, px)
    if i ~= nil then
      strip.part, strip.chosen, held.grab = part, i, px - xOf(marks[i].at)
      return part ~= held.part or i ~= held.chosen
    elseif #marks < healthcolour.MOST then
      local at = percentAt(px)
      value, i = healthcolour.add(value, part, at, style.stopRgb(form.blend(setting)[part], at))
      strip.part, strip.chosen = part, i
      health.set(value, true)
      return true
    end
    held.still = true
    return false
  end

  function strip.drag(px)
    if not held.still then
      change(healthcolour.move(health.get(), strip.part, strip.chosen, percentAt(px - held.grab)), true)
    end
  end

  function strip.drop()
    local value = health.get()
    if value ~= held.from then
      health.set(value)
    end
    held = nil
  end

  function strip.cancel()
    strip.part, strip.chosen = held.part, held.chosen
    health.set(held.from, true)
    held = nil
  end

  return strip
end

return healthstrip
