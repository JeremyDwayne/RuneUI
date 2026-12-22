-- The top of the colour popup for a colour that can change with health: a check box that turns it on and, while it is
-- on, whether the health left or the missing health changes, a strip from no health to full in the colours it takes,
-- a mark on it for each colour, and the chosen mark's percent. A press on a mark chooses it and drags it, and one
-- elsewhere on the strip adds a mark there. src/options/colourpicker takes the presses and picks the chosen mark's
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

-- The height it takes with the space under it, turned off and on.
healthstrip.OFF_H = 32
healthstrip.ON_H = 114
local CHECK = 20
local PART_H = 24
-- The two parts that can change, each button's left edge and width across the strip.
local PARTS = {
  { missing = false, label = "Health left", x = 158, w = 84 },
  { missing = true, label = "Missing", x = 248, w = 70 },
}
-- The strip, the marks under it, and how far a mark reaches past the strip's ends.
local W, STRIP_Y, STRIP_H = 320, 32, 20
local POINTER_H = 11
local REACH = 7
-- A mark's percent under it, and the least room between two for both to show.
local PERCENT_W, PERCENT_H = 40, 12
local PERCENT_GAP = 32
local STEPPER_Y = 78
local REMOVE_W = 92
-- The hit area over the strip and its marks, from the strip's top left corner of the whole.
healthstrip.HIT = { x = -REACH, y = STRIP_Y, w = W + 2 * REACH, h = STRIP_H + POINTER_H }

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

-- The strip at x, y on parent for setting, a src/options/colourpicker setting with health, open says whether it is
-- turned on. rechoose() runs once Remove has chosen another mark. Returns { layer, chosen, show(), close(), press(px),
-- drag(px), drop(), cancel() }: chosen is the mark whose colour the popup picks, close comes before the layer is
-- destroyed, and press returns whether the mark at px across HIT is another than the one chosen, and holds it until
-- drop saves it or cancel puts back what was there before.
function healthstrip.create(parent, x, y, setting, open, rechoose)
  local health = setting.health
  local layer = draw.new(ui.Layer, parent)
  draw.pos(layer, x - REACH, y)
  draw.size(layer, W + 2 * REACH, open and healthstrip.ON_H or healthstrip.OFF_H)
  local strip = { layer = layer, chosen = open and #health.get().marks or nil }
  -- Saves value, or with unsaved shows it, unless it is the one there.
  local function change(value, unsaved)
    if value ~= health.get() then
      health.set(value, unsaved)
    end
  end
  -- A held press: { from, chosen, grab }, the value and the mark chosen before it, and the cursor's offset from the
  -- mark it moves.
  local held = nil
  local drawn = nil

  local function text(content, tx, ty, w, h)
    set(draw.windowText(layer, FONTS.body, ui.AlignMode.TOPLEFT, tx, ty, w, h), "content", content)
  end

  local check = controls.check(layer, REACH, (PART_H - CHECK) // 2, CHECK, function(ticked)
    local value, own = health.get(), setting.get()
    if value then
      health.set(healthcolour.set(value, "on", ticked))
    else
      health.set(healthcolour.new(own, lowColour(setting.rgbOf(own))))
    end
  end)
  text("Colour by health", REACH + CHECK + 8, 0, PARTS[1].x - CHECK - 10, PART_H)

  if not open then
    function strip.show()
      check.show(false)
    end
    function strip.close() end
    return strip
  end

  local options, group = {}, controls.optionGroup(layer)
  for i, part in ipairs(PARTS) do
    options[i] = controls.option(layer, part.label, REACH + part.x, 2, part.w, PART_H - 2, function()
      change(healthcolour.set(health.get(), "missing", part.missing))
    end, group)
  end
  local canvas = draw.new(ui.Canvas, layer)
  draw.pos(canvas, 0, STRIP_Y)
  draw.size(canvas, W + 2 * REACH, STRIP_H + POINTER_H + PERCENT_H)
  text("At %", REACH, STEPPER_Y, 40, 28)
  local stepper = controls.stepper(layer, REACH + 44, STEPPER_Y, 0, 100, 1, function(n)
    change(healthcolour.move(health.get(), strip.chosen, n))
  end)
  strip.close = stepper.close
  local remove = controls.button(layer, "Remove", REACH + W - REMOVE_W, STEPPER_Y, REMOVE_W, 28, "dark", function()
    local value = healthcolour.remove(health.get(), strip.chosen)
    strip.chosen = math.min(strip.chosen, #value.marks)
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

  -- Draws the strip and its marks, the chosen one last and with its percent, and each other's percent there is room
  -- for.
  local function paint(value, stops)
    canvas:Clear()
    canvas:AddRectangle(REACH - 1, 0, W + 2, STRIP_H, draw.opaque(COLOURS.mutedText))
    draw.addBlend(canvas, REACH, 1, W, STRIP_H - 2, stops)
    local order, taken = { strip.chosen }, {}
    for i = 1, #value.marks do
      order[#order + 1] = i ~= strip.chosen and i or nil
    end
    for n = #order, 1, -1 do
      local mark = value.marks[order[n]]
      addMark(canvas, xOf(mark.at), 0, setting.rgbOf(mark.colour), n == 1 and COLOURS.ring or COLOURS.bronze)
    end
    for n, i in ipairs(order) do
      local at = xOf(value.marks[i].at)
      local room = true
      for _, other in ipairs(taken) do
        room = room and math.abs(at - other) >= PERCENT_GAP
      end
      if room then
        taken[#taken + 1] = at
        local left = math.floor(clamp(at - PERCENT_W // 2, 0, W + 2 * REACH - PERCENT_W))
        local rgb = n == 1 and COLOURS.text or COLOURS.mutedText
        local config = draw.textConfig(FONTS.small, ui.AlignMode.CENTRE, rgb)
        local content = value.marks[i].at .. "%"
        canvas:AddText(left, STRIP_H + POINTER_H, PERCENT_W, PERCENT_H, content, config)
      end
    end
  end

  function strip.show()
    local value = health.get()
    local stops, key = form.blend(setting)
    check.show(true)
    for i, part in ipairs(PARTS) do
      controls.showOption(options[i], part.missing == value.missing)
    end
    stepper.limit(healthcolour.range(value, strip.chosen))
    stepper.show(value.marks[strip.chosen].at)
    remove.group.set("hidden", #value.marks <= healthcolour.FEWEST)
    key = key .. " " .. strip.chosen .. " " .. setting.rgbOf(value.marks[1].colour)
    if key ~= drawn then
      drawn = key
      paint(value, stops)
    end
  end

  -- The mark within REACH of px and nearest it, or nil.
  local function markAt(value, px)
    local found, best = nil, REACH + 1
    for i, mark in ipairs(value.marks) do
      local gap = math.abs(px - xOf(mark.at))
      if gap < best then
        found, best = i, gap
      end
    end
    return found
  end

  function strip.press(px)
    local value = health.get()
    local was = strip.chosen
    held = { from = value, chosen = was, grab = 0 }
    local i = markAt(value, px)
    if i ~= nil then
      strip.chosen, held.grab = i, px - xOf(value.marks[i].at)
      return i ~= was
    elseif #value.marks < healthcolour.MOST then
      -- A mark past the first takes that one's colour, which is not the strip's while the missing health changes.
      local at, first = percentAt(px), value.marks[1]
      local colour = at > first.at and first.colour or style.stopRgb(form.blend(setting), at)
      value, strip.chosen = healthcolour.add(value, at, colour)
      health.set(value, true)
      return true
    end
    held.still = true
    return false
  end

  function strip.drag(px)
    if not held.still then
      change(healthcolour.move(health.get(), strip.chosen, percentAt(px - held.grab)), true)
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
    strip.chosen = held.chosen
    health.set(held.from, true)
    held = nil
  end

  return strip
end

return healthstrip
