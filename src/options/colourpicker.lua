-- The colour popup the options window opens beside a colour setting's bar: a chip per named colour, a shade
-- square, white to the hue across and clear to black down, beside a hue strip, a hex field, the colour the
-- setting had as it opened, an opacity strip and the recent custom colours. A colour that can change with health has a
-- src/options/healthstrip over them, whose chosen mark's colour it picks, and a border the rest of its look under them.
-- A press in the square or a strip picks there and keeps picking as the cursor moves until release, which
-- commits. Built on open and destroyed on close, so it holds none of the plugin layer's ids while closed.
local colour = require("src/lib/colour")
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local healthcolour = require("src/lib/healthcolour")
local healthstrip = require("src/options/healthstrip")
local savedappearance = require("src/settings/savedappearance")
local style = require("src/settings/style")
local tileborder = require("src/settings/tileborder")

local colourpicker = {}

local set = draw.set
local rect = draw.rect
local FONTS = draw.FONTS
local COLOURS = draw.WINDOW

local PAD = 10
local GAP = 6
-- The space between the popup and the control it opens beside.
local OPEN_GAP = 4
local CHIP_COLUMNS = 3
local CHIP_H = 24
local CHIP_SWATCH = 12
local SQUARE_W = 200
local SQUARE_H = 100
local HUE_W = 14
local HUE_GAP = 8
local SIDE_W = 92
local FIELD_H = 22
local SMALL = 16
local LABEL_H = 14
-- The opacity strip's height and its field's width.
local FADE_H = 14
local PERCENT_W = 42
-- A border's controls: their height, their labels' width, and a side's and a shape's button's width.
local CONTROL_H = 28
local LABEL_W, OPTION_W, SHAPE_W = 46, 68, 122
-- Side of the transparent grab area that follows the cursor while a press is held, so a fast move between
-- frames cannot leave the pressed component, which the client would take as a release.
local GRAB = 160
-- The hue strip's colours from top to bottom, at hues 360 down to 0.
local HUE_STOPS = { 0xFF0000FF, 0xFF00FFFF, 0x0000FFFF, 0x00FFFFFF, 0x00FF00FF, 0xFFFF00FF, 0xFF0000FF }

colourpicker.W = PAD + SQUARE_W + HUE_GAP + HUE_W + GAP + SIDE_W + PAD

-- The popup's height h for count chips and its parts' boxes, relative to its top left: chips in rows of
-- CHIP_COLUMNS, the square, the strip, the hex field, Before and Now, the opacity strip and field, and the Recent
-- row's label and swatches, all under a healthstrip healthH tall, 0 with none, whose parts' strips are left and
-- missing. edge is a border's controls, in edgeRows rows under the rest, 0 for a colour that is not a border's.
function colourpicker.layout(count, healthH, edgeRows)
  local first = PAD + healthH
  local chipW = (colourpicker.W - 2 * PAD - (CHIP_COLUMNS - 1) * GAP) // CHIP_COLUMNS
  local chips = {}
  for i = 1, count do
    local column = (i - 1) % CHIP_COLUMNS
    local line = (i - 1) // CHIP_COLUMNS
    chips[i] = { x = PAD + column * (chipW + GAP), y = first + line * (CHIP_H + GAP), w = chipW, h = CHIP_H }
  end
  local rows = (count + CHIP_COLUMNS - 1) // CHIP_COLUMNS
  local top = first + rows * CHIP_H + (rows - 1) * GAP + PAD
  local sideX = PAD + SQUARE_W + HUE_GAP + HUE_W + GAP
  local fadeY = top + SQUARE_H + PAD
  local recentY = fadeY + FIELD_H + GAP
  local edgeY = recentY + SMALL + PAD
  local edgeH = PAD + edgeRows * (CONTROL_H + GAP) - GAP
  local function hitBox(part)
    local hit = healthstrip.HITS[part]
    return { x = PAD + hit.x, y = PAD + hit.y, w = hit.w, h = hit.h }
  end
  return {
    h = edgeRows > 0 and edgeY + edgeH + PAD or edgeY,
    left = hitBox("left"),
    missing = hitBox("missing"),
    chips = chips,
    square = { x = PAD, y = top, w = SQUARE_W, h = SQUARE_H },
    hue = { x = PAD + SQUARE_W + HUE_GAP, y = top, w = HUE_W, h = SQUARE_H },
    hexLabel = { x = sideX, y = top, w = SIDE_W, h = LABEL_H },
    hex = { x = sideX, y = top + LABEL_H + 2, w = SIDE_W, h = FIELD_H },
    before = { x = sideX, y = top + LABEL_H + FIELD_H + GAP + 2, w = SIDE_W, h = SMALL },
    now = { x = sideX, y = top + LABEL_H + FIELD_H + 2 * GAP + SMALL + 2, w = SIDE_W, h = SMALL },
    opacity = { x = PAD, y = fadeY + (FIELD_H - FADE_H) // 2, w = SQUARE_W + HUE_GAP + HUE_W, h = FADE_H },
    opacityLabel = { x = sideX, y = fadeY, w = SIDE_W - PERCENT_W, h = FIELD_H },
    percent = { x = sideX + SIDE_W - PERCENT_W, y = fadeY, w = PERCENT_W, h = FIELD_H },
    edge = { x = PAD, y = edgeY, w = colourpicker.W - 2 * PAD, h = edgeH },
    recentLabel = { x = PAD, y = recentY, w = 50, h = SMALL },
    recent = { x = PAD + 50, y = recentY, size = SMALL, gap = 4 },
  }
end

-- Draws rgb on canvas as a w by h swatch at x, y with a dark edge.
local function addSwatch(canvas, x, y, w, h, rgb)
  canvas:AddRectangle(x, y, w, h, draw.opaque(COLOURS.border))
  draw.addSwatch(canvas, x + 1, y + 1, w - 2, h - 2, rgb)
end

-- Draws a chip for each of choices on canvas in boxes, its colour from rgbOf, with a ring round the one whose id is
-- chosen.
local function addChips(canvas, boxes, choices, chosen, rgbOf)
  canvas:Clear()
  for i, choice in ipairs(choices) do
    local b = boxes[i]
    local on = choice.id == chosen
    canvas:AddRectangle(b.x, b.y, b.w, b.h, draw.opaque(on and COLOURS.ring or COLOURS.border))
    canvas:AddRectangle(b.x + 1, b.y + 1, b.w - 2, b.h - 2, draw.opaque(on and COLOURS.buttonHover or COLOURS.button))
    addSwatch(canvas, b.x + 6, b.y + (b.h - CHIP_SWATCH) // 2, CHIP_SWATCH, CHIP_SWATCH, rgbOf(choice.id))
    local tx = b.x + CHIP_SWATCH + 10
    draw.addEdgedText(canvas, tx, b.y, b.w - (tx - b.x) - 2, b.h, choice.label, FONTS.small, 0xffffff, COLOURS.border)
  end
end

-- Draws the Before and Now swatches and the recent colours on canvas, in the boxes of colourpicker.layout.
local function addSwatches(canvas, box, before, now, recent)
  canvas:Clear()
  addSwatch(canvas, box.before.x, box.before.y, 24, SMALL, before)
  addSwatch(canvas, box.now.x, box.now.y, 24, SMALL, now)
  for i, rgb in ipairs(recent) do
    addSwatch(canvas, box.recent.x + (i - 1) * (SMALL + box.recent.gap), box.recent.y, SMALL, SMALL, rgb)
  end
end

-- Paints canvas with the shade square of hue.
local function paintSquare(canvas, hue)
  canvas:Clear()
  canvas:AddRectangle(0, 0, SQUARE_W, SQUARE_H, draw.opaque(style.rgb(hue, 1, 1)))
  canvas:AddGradientH(0, 0, SQUARE_W, SQUARE_H, 0xFFFFFFFF, 0xFFFFFF00)
  canvas:AddGradientV(0, 0, SQUARE_W, SQUARE_H, 0x00000000, 0x000000FF)
end

-- Paints canvas, w wide, with the opacity strip of rgb, from clear to solid.
local function paintOpacity(canvas, w, rgb)
  canvas:Clear()
  draw.checks(canvas, 0, 0, w, FADE_H)
  canvas:AddGradientH(0, 0, w, FADE_H, draw.rgba(colour.with(rgb, 0)), draw.opaque(rgb))
end

local function paintHues(canvas)
  local segment = SQUARE_H / (#HUE_STOPS - 1)
  for i = 1, #HUE_STOPS - 1 do
    local top = math.floor((i - 1) * segment)
    canvas:AddGradientV(0, top, HUE_W, math.floor(i * segment) - top, HUE_STOPS[i], HUE_STOPS[i + 1])
  end
end

-- rgb at the opacity of held, the colour it is picked over, or solid over one that does not show at all.
local function replacing(held, rgb)
  local opacity = colour.opacity(held)
  return colour.with(rgb, opacity > 0 and opacity or 100)
end

-- value, which shows as rgb, at opacity, percent. One that follows the combat style still does, and any other named
-- colour becomes the colour it shows. first, the value as the popup opened, which showed as firstRgb, comes back as it
-- was.
local function atOpacity(value, rgb, opacity, first, firstRgb)
  if opacity == colour.opacity(rgb) then
    return value
  end
  local changed = colour.with(colour.split(value) == colour.STYLE and colour.STYLE or rgb, opacity)
  return changed == firstRgb and first or changed
end

-- The popup's names for its parts, on layer. Returns them.
local function addLabels(layer, box)
  local function label(b, content)
    local t = draw.windowText(layer, FONTS.small, ui.AlignMode.TOPLEFT, box.x + b.x, box.y + b.y, b.w, b.h)
    set(t, "content", content)
    return t
  end
  return {
    label(box.hexLabel, "Hex"),
    label({ x = box.before.x + 30, y = box.before.y, w = SIDE_W - 30, h = SMALL }, "Before"),
    label({ x = box.now.x + 30, y = box.now.y, w = SIDE_W - 30, h = SMALL }, "Now"),
    label(box.opacityLabel, "Opacity"),
    label(box.recentLabel, "Recent"),
  }
end

-- A border's shape, width and side at box on a layer of their own over parent, for border, { get() giving the
-- src/settings/tileborder record it draws by, set(record), plain }, a plain one having a width alone. Returns { layer,
-- show(), close() }, close coming before the layer is destroyed.
local function edgeRow(parent, box, border)
  local layer = draw.new(ui.Layer, parent)
  draw.pos(layer, box.x, box.y)
  draw.size(layer, box.w, box.h + 2)
  rect(layer, COLOURS.line, 0, 0, box.w, 1)
  local widthY = border.plain and PAD or PAD + CONTROL_H + GAP
  for label, y in pairs({ Shape = not border.plain and PAD or nil, Width = widthY }) do
    set(draw.windowText(layer, FONTS.body, ui.AlignMode.TOPLEFT, 0, y, LABEL_W, CONTROL_H), "content", label)
  end
  local limits = tileborder.WIDTH
  local stepper = controls.stepper(layer, LABEL_W, widthY, limits.min, limits.max, 1, function(width)
    local held = border.get()
    border.set(tileborder.new(held.colour, width, held.outside, held.rounded))
  end, 100)
  local row = { layer = layer, close = stepper.close }
  if border.plain then
    function row.show()
      stepper.show(border.get().width)
    end
    return row
  end
  -- Two options side by side up to the right edge at y, each w wide, running choose(i) as one is picked.
  local function pair(names, y, w, choose)
    local options, group = {}, controls.optionGroup(layer)
    for i, label in ipairs(names) do
      options[i] = controls.option(layer, label, box.w - (3 - i) * (w + 4) + 2, y, w, CONTROL_H, function()
        choose(i)
      end, group)
    end
    return options
  end
  local shapes = pair({ "Rounded", "Square" }, PAD, SHAPE_W, function(i)
    border.set(tileborder.shaped(border.get(), i == 1))
  end)
  local sides = pair({ "Inside", "Outside" }, widthY, OPTION_W, function(i)
    local held = border.get()
    border.set(tileborder.new(held.colour, held.width, i == 2, held.rounded))
  end)
  function row.show()
    local shown = border.get()
    stepper.show(shown.width)
    controls.showOption(shapes[1], shown.rounded)
    controls.showOption(shapes[2], not shown.rounded)
    controls.showOption(sides[1], not shown.outside)
    controls.showOption(sides[2], shown.outside)
  end
  return row
end

-- The colourpicker.layout of the popup for setting, byHealth while its colour changes with health, with x and y on a
-- page pageW by pageH: under its control, at place as openBeside takes it. One too low for that has it beside it, clear
-- of the page's preview, or over it where left is not known. A colour that can change with health always has it beside,
-- where it stays as that turns on and off. Beside is to the left where that fits, since the previews draw in the middle
-- of their page.
local function boxAt(setting, byHealth, place, pageW, pageH)
  local count, health = #setting.choices, setting.health
  local healthH = health and (byHealth and healthstrip.ON_H or healthstrip.OFF_H) or 0
  local border = setting.border
  local box = colourpicker.layout(count, healthH, not border and 0 or border.plain and 1 or 2)
  local low = place.bottom + OPEN_GAP + box.h > pageH
  if health ~= nil or low and place.left ~= nil then
    local x = place.left - OPEN_GAP - colourpicker.W
    local tallest = health and colourpicker.layout(count, healthstrip.ON_H, 0).h or box.h
    box.x = x >= 0 and x or math.min(place.right + OPEN_GAP, pageW - colourpicker.W)
    box.y = math.max(0, math.min(place.top, pageH - tallest))
  else
    box.x = math.max(0, math.min(place.right, pageW) - colourpicker.W)
    box.y = low and math.max(0, place.top - OPEN_GAP - box.h) or place.bottom + OPEN_GAP
  end
  return box
end

-- A popup on layer, an options page pageW by pageH, closed by a click outside it. saved is src/settings/settings, for
-- the recent custom colours, and closed runs as it closes. A colour setting is { choices, get(), rgbOf(value),
-- set(value, unsaved), health, border }: choices lists { id, label }, get gives its value, an id or a src/lib/colour
-- number, rgbOf the colour a value stands for, set saves a value, or with unsaved only shows it on the HUD, health is
-- src/ui/form blend's, for a colour that can change with health, and border is edgeRow's, for a border's colour.
function colourpicker.create(layer, pageW, pageH, saved, closed)
  local parts = nil
  local setting = nil
  local box = nil
  -- The healthstrip of a setting with health, whether the popup is laid out for one turned on, and where the popup
  -- opened, as openBeside takes it.
  local strip, byHealth, place = nil, false, nil
  -- The shape, width and side of a border's setting, and the number field beside the opacity strip.
  local edge, percent = nil, nil
  local before = nil
  -- The value last saved, so a click that changes nothing saves nothing.
  local committed = nil
  -- The hue the square is painted in, kept across greys, which have none of their own.
  local hue = 0
  local painted = nil
  -- The colour the opacity strip is painted in.
  local faded = nil
  -- The colour last written to the hex field, which a redraw leaves alone while it is typed in.
  local hexShown = nil
  -- A held press: { part, onStrip, from, origin, hit, last, hue }: part names its box, onStrip says whether that is one
  -- of the healthstrip's, from is the value before it, origin the cursor's offset from layer, hit the hit area
  -- pressed, and last and hue the value and hue it last showed.
  local press = nil
  local lastX = nil
  local lastY = nil
  -- The chips and swatches last drawn, so a redraw that changes neither writes nothing.
  local chipsDrawn = nil
  local swatchesDrawn = nil
  local p = {}

  -- Whether the setting's colour changes with health.
  local function onHealth()
    local value = setting.health and setting.health.get()
    return value and value.on or false
  end

  -- The value picked, the chosen mark's while the colour changes with health and else the setting's, what gives one as
  -- rgb, and what sets it.
  local function picked()
    if byHealth then
      return setting.health.get()[strip.part][strip.chosen].colour
    end
    return setting.get()
  end
  local function rgbOf(value)
    if byHealth then
      return strip.rgbOf(value)
    end
    return setting.rgbOf(value)
  end
  local function pick(value, unsaved)
    if byHealth then
      setting.health.set(healthcolour.paint(setting.health.get(), strip.part, strip.chosen, value), unsaved)
    else
      setting.set(value, unsaved)
    end
  end

  local function fadedTo(opacity)
    local value = picked()
    return atOpacity(value, rgbOf(value), opacity, before, rgbOf(before))
  end

  -- A transparent hit area at x, y on layer, w by h, that runs onClick on a click. Returns it.
  local function clickArea(x, y, w, h, onClick)
    local hit = draw.hitArea(rect(layer, COLOURS.border, x, y, w, h))
    set(hit, "alpha", 0)
    draw.on(hit, "ONCLICK", onClick)
    return hit
  end

  -- Starts over from the value picked, as the popup opens or another mark is chosen.
  local function restart()
    before = picked()
    committed = before
    p.redraw()
  end

  local function at(b)
    return box.x + b.x, box.y + b.y
  end

  -- Draws the chips with a ring round chosen, an id or nil.
  local function drawChips(chosen)
    local key = tostring(chosen)
    for _, choice in ipairs(setting.choices) do
      key = key .. ":" .. rgbOf(choice.id)
    end
    if key == chipsDrawn then
      return
    end
    chipsDrawn = key
    addChips(parts.chips, box.chips, setting.choices, chosen, rgbOf)
  end

  -- Draws the Before and Now swatches and the recent colours.
  local function drawSwatches(rgb)
    local recent = saved.recentColours()
    local key = rgb .. ":" .. rgbOf(before) .. ":" .. table.concat(recent, ":")
    if key == swatchesDrawn then
      return
    end
    swatchesDrawn = key
    addSwatches(parts.swatches, box, rgbOf(before), rgb, recent)
  end

  -- Marks rgb on the square and the strips, repainting the square for a new hue and the opacity strip for a new colour,
  -- and shows it in the hex and percent fields.
  local function mark(rgb)
    local h, sat, v = style.hsv(rgb)
    -- A press keeps the hue it picked, which the colour's rounding to whole channels would drift, and a hue
    -- within a degree of the one shown, 360 beside 0 among them, keeps the mark where it is.
    local apart = math.abs((h - hue + 180) % 360 - 180)
    local held = press ~= nil and not press.onStrip
    if sat > 0 and v > 0 and not held and apart > 1 then
      hue = h
    end
    if hue ~= painted then
      painted = hue
      paintSquare(parts.square, hue)
    end
    local sx, sy = at(box.square)
    draw.pos(parts.mark, sx + math.floor(sat * SQUARE_W) - 3, sy + math.floor((1 - v) * SQUARE_H) - 3)
    local hx, hy = at(box.hue)
    draw.pos(parts.hueMark, hx - 2, hy + math.floor((1 - hue / 360) * SQUARE_H) - 2)
    local plain, shown = colour.plain(rgb), colour.opacity(rgb)
    if plain ~= hexShown then
      hexShown = plain
      draw.set(parts.hex, "content", style.formatHex(plain))
    end
    if plain ~= faded then
      faded = plain
      paintOpacity(parts.opacity, box.opacity.w, plain)
    end
    local ox, oy = at(box.opacity)
    draw.pos(parts.opacityMark, ox + box.opacity.w * shown // 100 - 2, oy - 2)
    percent.show(shown)
    drawSwatches(rgb)
  end

  -- The value at px, py on part: on the square, down the hue strip or across the opacity strip. A hue picked for a grey
  -- keeps the colour, and only the square repaints in that hue.
  local function valueAt(px, py, part)
    if part == "opacity" then
      return fadedTo(math.floor(clamp(px / box.opacity.w, 0, 1) * 100 + 0.5))
    end
    local held = rgbOf(picked())
    local _, sat, v = style.hsv(held)
    local down = clamp(py / SQUARE_H, 0, 1)
    if part == "hue" then
      hue = (1 - down) * 360
    else
      sat, v = clamp(px / SQUARE_W, 0, 1), 1 - down
    end
    return replacing(held, style.rgb(hue, sat, v))
  end

  -- Saves value unless it is the value last saved, and keeps a new custom colour among the recent ones.
  local function commit(value)
    if value ~= committed then
      if type(value) == "number" and colour.plain(value) ~= colour.plain(rgbOf(committed)) then
        saved.addRecentColour(colour.plain(value))
      end
      committed = value
      pick(value)
    end
  end

  -- Shows the value at px, py on the part pressed on the HUD and, through the page's redraw, in the popup,
  -- unsaved, or drags the mark pressed. A cursor past the part's edge that changes neither colour nor hue shows
  -- nothing new.
  local function pickAt(px, py)
    if press.onStrip then
      strip.drag(px)
      return
    end
    local value = valueAt(px, py, press.part)
    if value == press.last and hue == press.hue then
      return
    end
    press.last, press.hue = value, hue
    pick(value, true)
    -- The page redraws the popup only for a new colour, and a hue picked for a grey keeps the one it had.
    mark(rgbOf(value))
  end

  -- Ends a held press: the grab area shrinks back over the part pressed.
  local function release()
    local held = press
    press = nil
    local b = box[held.part]
    local x, y = at(b)
    draw.pos(held.hit, x, y)
    draw.size(held.hit, b.w, b.h)
    return held
  end

  -- A canvas for the part at b, a box of colourpicker.layout.
  local function canvasAt(b)
    local canvas = draw.new(ui.Canvas, layer)
    draw.pos(canvas, at(b))
    draw.size(canvas, b.w, b.h)
    return canvas
  end

  local function build()
    parts = {}
    local x, y = box.x, box.y
    -- A transparent catcher over the whole page under the popup: a click anywhere else on the page only closes it.
    parts.catcher = clickArea(0, 0, pageW, pageH, function()
      p.close()
    end)
    parts.bg = rect(layer, COLOURS.border, x, y, colourpicker.W, box.h)
    draw.hitArea(parts.bg)
    parts.panel = rect(layer, COLOURS.popup, x + 1, y + 1, colourpicker.W - 2, box.h - 2)
    parts.chips = canvasAt({ x = 0, y = 0, w = colourpicker.W, h = box.square.y })
    parts.chipHits = {}
    for i, choice in ipairs(setting.choices) do
      local cx, cy = at(box.chips[i])
      parts.chipHits[i] = clickArea(cx, cy, box.chips[i].w, CHIP_H, function()
        commit(choice.id)
      end)
    end
    parts.square, parts.hue, parts.opacity = canvasAt(box.square), canvasAt(box.hue), canvasAt(box.opacity)
    paintHues(parts.hue)
    parts.mark = rect(layer, COLOURS.ring, 0, 0, 6, 6)
    parts.hueMark = rect(layer, COLOURS.ring, 0, 0, HUE_W + 4, 4)
    parts.opacityMark = rect(layer, COLOURS.ring, 0, 0, 4, FADE_H + 4)
    if setting.health ~= nil then
      strip = healthstrip.create(layer, x + PAD, y + PAD, setting, byHealth, restart)
      parts.strip = strip.layer
    end
    if setting.border ~= nil then
      local ex, ey = at(box.edge)
      edge = edgeRow(layer, { x = ex, y = ey, w = box.edge.w, h = box.edge.h }, {
        plain = setting.border.plain,
        get = setting.border.get,
        set = function(...)
          setting.border.set(...)
          committed = picked()
        end,
      })
      parts.edge = edge.layer
    end
    -- One transparent hit area over each of the square and the strips takes their presses; the one pressed becomes the
    -- grab area while the press is held.
    parts.hits = {}
    local pressed = { "square", "hue", "opacity", byHealth and "left" or nil, byHealth and "missing" or nil }
    for i, part in ipairs(pressed) do
      local b, onStrip = box[part], i > 3
      local bx, by = at(b)
      local hit
      hit = clickArea(bx, by, b.w, b.h, function(_, px, py)
        draw.pressAt(hit, px)
        local mx, my = draw.cursor()
        press = { part = part, onStrip = onStrip, from = picked(), hit = hit }
        if mx ~= nil then
          press.origin = { x = mx - (bx + px), y = my - (by + py) }
        end
        lastX, lastY = mx, my
        if onStrip then
          if strip.press(part, px) then
            restart()
          end
        else
          pickAt(px, py)
        end
      end)
      draw.on(hit, "ONRELEASE", function()
        if press == nil or press.hit ~= hit then
          return
        end
        local last = release().last
        if onStrip then
          strip.drop()
        else
          commit(last)
        end
      end)
      parts.hits[i] = hit
    end
    parts.labels = addLabels(layer, box)
    local fx, fy = at(box.hex)
    parts.hex = controls.inputField(layer, fx, fy, box.hex.w, box.hex.h, 7)
    -- A typed colour saves on Enter at the opacity shown. The field may report after the popup has closed.
    controls.onEdit(parts.hex, function(_, reason, contents)
      local rgb = style.parseHex(contents)
      if setting ~= nil and reason == ui.InputFieldActionResult.SUBMIT and rgb ~= nil then
        commit(replacing(rgbOf(picked()), rgb))
      end
    end)
    local tx, ty = at(box.percent)
    percent = controls.numberField(layer, tx, ty, box.percent.w, box.percent.h, 0, 100, function(n)
      commit(fadedTo(n))
    end, 1)
    parts.percent = percent.field
    parts.swatches = canvasAt({ x = 0, y = 0, w = colourpicker.W, h = box.h })
    local bx, by = at(box.before)
    parts.beforeHit = clickArea(bx, by, SIDE_W, SMALL, function()
      commit(before)
    end)
    parts.recentHits = {}
    local r = box.recent
    for i = 1, savedappearance.RECENT_COLOURS do
      local rx = x + r.x + (i - 1) * (r.size + r.gap)
      parts.recentHits[i] = clickArea(rx, y + r.y, r.size, r.size, function()
        local rgb = saved.recentColours()[i]
        if rgb ~= nil then
          commit(replacing(rgbOf(picked()), rgb))
        end
      end)
    end
  end

  local function destroyParts()
    if parts == nil then
      return
    end
    percent.close()
    if strip ~= nil then
      strip.close()
    end
    if edge ~= nil then
      edge.close()
    end
    for _, c in pairs(parts) do
      if type(c) == "table" and c.Destroy == nil then
        for _, inner in pairs(c) do
          inner:Destroy()
        end
      else
        c:Destroy()
      end
    end
    parts = nil
    painted, faded, chipsDrawn, swatchesDrawn, strip, edge = nil, nil, nil, nil, nil, nil
  end

  -- Ends a held press, putting back the colour from before it.
  function p.cancel()
    if press == nil then
      return
    end
    local held = release()
    if held.onStrip then
      strip.cancel()
      restart()
    else
      pick(held.from, true)
    end
  end

  function p.close()
    if parts == nil then
      return
    end
    p.cancel()
    destroyParts()
    setting = nil
    closed()
  end

  -- Whether the popup is open for setting s.
  function p.shows(s)
    return parts ~= nil and setting == s
  end

  function p.isOpen()
    return parts ~= nil
  end

  -- Frees the popup without showing or saving anything, as the options window is destroyed.
  function p.destroy()
    press = nil
    destroyParts()
    setting = nil
  end

  -- Lays the popup out for the setting and builds it at its place.
  local function open()
    byHealth = onHealth()
    box = boxAt(setting, byHealth, place, pageW, pageH)
    hexShown = nil
    build()
    restart()
  end

  -- Opens the popup for setting s, whose control ends at right from top to bottom. left is where the control starts,
  -- which a setting with health needs.
  function p.openBeside(right, top, bottom, s, left)
    p.close()
    setting = s
    place = { right = right, top = top, bottom = bottom, left = left }
    open()
  end

  -- Redraws the open popup from the setting's value, previewed or saved.
  function p.redraw()
    if parts == nil or byHealth ~= onHealth() then
      return
    end
    if strip ~= nil then
      strip.show()
    end
    if edge ~= nil then
      edge.show()
    end
    local value = picked()
    drawChips(type(value) == "string" and colour.split(value) or nil)
    mark(rgbOf(value))
  end

  -- Moves a held press with the cursor on every rendered frame. It returns before reading the mouse unless a
  -- press is held, and before drawing unless the cursor moved. A colour that began or stopped changing with health has
  -- the popup built again here, as the check box pressed goes with it.
  function p.follow()
    if parts ~= nil and byHealth ~= onHealth() then
      destroyParts()
      open()
    end
    if press == nil or press.origin == nil then
      return
    end
    local mx, my = draw.cursor()
    if mx == nil or (mx == lastX and my == lastY) then
      return
    end
    lastX, lastY = mx, my
    local bx, by = at(box[press.part])
    local px = mx - press.origin.x - bx
    local py = my - press.origin.y - by
    draw.pos(press.hit, bx + px - GRAB // 2, by + py - GRAB // 2)
    draw.size(press.hit, GRAB, GRAB)
    pickAt(px, py)
  end

  return p
end

return colourpicker
