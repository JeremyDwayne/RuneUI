-- The colour popup the options window opens beside a colour setting's bar: a chip per named colour, a shade
-- square, white to the hue across and clear to black down, beside a hue strip, a hex field, the colour the
-- setting had as it opened and the recent custom colours. A press in the square or strip picks there and keeps
-- picking as the cursor moves until release, which commits. Built on open and destroyed on close, so it holds
-- none of the plugin layer's ids while closed.
local controls = require("src/controls")
local draw = require("src/draw")
local savedappearance = require("src/savedappearance")
local style = require("src/style")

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
-- Side of the transparent grab area that follows the cursor while a press is held, so a fast move between
-- frames cannot leave the pressed component, which the client would take as a release.
local GRAB = 160
-- The hue strip's colours from top to bottom, at hues 360 down to 0.
local HUE_STOPS = { 0xFF0000FF, 0xFF00FFFF, 0x0000FFFF, 0x00FFFFFF, 0x00FF00FF, 0xFFFF00FF, 0xFF0000FF }

colourpicker.W = PAD + SQUARE_W + HUE_GAP + HUE_W + GAP + SIDE_W + PAD

-- The popup's height h for count chips and its parts' boxes, relative to its top left: chips in rows of
-- CHIP_COLUMNS, the square, the strip, the hex field, Before and Now, and the Recent row's label and swatches.
function colourpicker.layout(count)
  local chipW = (colourpicker.W - 2 * PAD - (CHIP_COLUMNS - 1) * GAP) // CHIP_COLUMNS
  local chips = {}
  for i = 1, count do
    local column = (i - 1) % CHIP_COLUMNS
    local line = (i - 1) // CHIP_COLUMNS
    chips[i] = { x = PAD + column * (chipW + GAP), y = PAD + line * (CHIP_H + GAP), w = chipW, h = CHIP_H }
  end
  local rows = (count + CHIP_COLUMNS - 1) // CHIP_COLUMNS
  local top = PAD + rows * CHIP_H + (rows - 1) * GAP + PAD
  local sideX = PAD + SQUARE_W + HUE_GAP + HUE_W + GAP
  local recentY = top + SQUARE_H + PAD
  return {
    h = recentY + SMALL + PAD,
    chips = chips,
    square = { x = PAD, y = top, w = SQUARE_W, h = SQUARE_H },
    hue = { x = PAD + SQUARE_W + HUE_GAP, y = top, w = HUE_W, h = SQUARE_H },
    hexLabel = { x = sideX, y = top, w = SIDE_W, h = LABEL_H },
    hex = { x = sideX, y = top + LABEL_H + 2, w = SIDE_W, h = FIELD_H },
    before = { x = sideX, y = top + LABEL_H + FIELD_H + GAP + 2, w = SIDE_W, h = SMALL },
    now = { x = sideX, y = top + LABEL_H + FIELD_H + 2 * GAP + SMALL + 2, w = SIDE_W, h = SMALL },
    recentLabel = { x = PAD, y = recentY, w = 50, h = SMALL },
    recent = { x = PAD + 50, y = recentY, size = SMALL, gap = 4 },
  }
end

-- A popup on layer, the options page it shows over. Returns { open(x, y, setting), openBeside(right, top, bottom,
-- setting), shows(setting), redraw, close, isOpen, follow, cancel, destroy }. setting is { choices, value(),
-- rgbOf(value), preview(value), commit(value), recent() }: choices lists { id, label }, value() is the setting's
-- value, an id or a 0xRRGGBB number, rgbOf gives a chip's or a value's colour, preview(value) shows a value on the HUD
-- unsaved, commit(value) saves one and recent() lists the recent custom colours. open shows the popup with its top
-- left at x, y on layer, closing it first if open, openBeside ends it at right under a control from top to bottom, or
-- over one too low for it, shows says whether it is open for a setting, and redraw draws it from the setting's value.
-- deps is { w, h, closed }: the page's size, where a click outside the popup closes it, and a function run as it
-- closes.
function colourpicker.create(layer, deps)
  local parts = nil
  local setting = nil
  local box = nil
  local before = nil
  -- The value last saved, so a click that changes nothing saves nothing.
  local committed = nil
  -- The hue the square is painted in, kept across greys, which have none of their own.
  local hue = 0
  local painted = nil
  -- The colour last written to the hex field, which a redraw leaves alone while it is typed in.
  local hexShown = nil
  -- A held press: { onHue, from, origin, hit, last, hue }: from the colour before it, origin the cursor's offset
  -- from layer, hit the hit area pressed, and last and hue the colour and hue it last showed.
  local press = nil
  local lastX = nil
  local lastY = nil
  -- The chips and swatches last drawn, so a redraw that changes neither writes nothing.
  local chipsDrawn = nil
  local swatchesDrawn = nil
  local p = {}

  local function at(b)
    return box.x + b.x, box.y + b.y
  end

  -- A transparent hit area at x, y on layer, w by h, that runs onClick on a click. Returns it.
  local function clickArea(x, y, w, h, onClick)
    local hit = draw.hitArea(rect(layer, COLOURS.border, x, y, w, h))
    set(hit, "alpha", 0)
    draw.on(hit, "ONCLICK", onClick)
    return hit
  end

  local function paintSquare(h)
    local x, y = at(box.square)
    parts.square:Clear()
    parts.square:AddRectangle(0, 0, SQUARE_W, SQUARE_H, draw.opaque(style.rgb(h, 1, 1)))
    parts.square:AddGradientH(0, 0, SQUARE_W, SQUARE_H, 0xFFFFFFFF, 0xFFFFFF00)
    parts.square:AddGradientV(0, 0, SQUARE_W, SQUARE_H, 0x00000000, 0x000000FF)
    draw.pos(parts.square, x, y)
  end

  -- Draws the chips with a ring round chosen, an id or nil.
  local function drawChips(chosen)
    local key = tostring(chosen)
    for _, choice in ipairs(setting.choices) do
      key = key .. ":" .. setting.rgbOf(choice.id)
    end
    if key == chipsDrawn then
      return
    end
    chipsDrawn = key
    local c = parts.chips
    c:Clear()
    for i, choice in ipairs(setting.choices) do
      local b = box.chips[i]
      local on = choice.id == chosen
      c:AddRectangle(b.x, b.y, b.w, b.h, draw.opaque(on and COLOURS.ring or COLOURS.border))
      c:AddRectangle(b.x + 1, b.y + 1, b.w - 2, b.h - 2, draw.opaque(on and COLOURS.buttonHover or COLOURS.button))
      local sy = b.y + (b.h - CHIP_SWATCH) // 2
      c:AddRectangle(b.x + 6, sy, CHIP_SWATCH, CHIP_SWATCH, draw.opaque(COLOURS.border))
      c:AddRectangle(b.x + 7, sy + 1, CHIP_SWATCH - 2, CHIP_SWATCH - 2, draw.opaque(setting.rgbOf(choice.id)))
      local tx = b.x + CHIP_SWATCH + 10
      draw.addEdgedText(c, tx, b.y, b.w - (tx - b.x) - 2, b.h, choice.label, FONTS.small, 0xffffff, COLOURS.border)
    end
  end

  -- Draws the Before and Now swatches and the recent colours.
  local function drawSwatches(rgb)
    local recent = setting.recent()
    local key = rgb .. ":" .. table.concat(recent, ":")
    if key == swatchesDrawn then
      return
    end
    swatchesDrawn = key
    local c = parts.swatches
    c:Clear()
    for _, s in ipairs({ { box.before, setting.rgbOf(before) }, { box.now, rgb } }) do
      c:AddRectangle(s[1].x, s[1].y, 24, SMALL, draw.opaque(COLOURS.border))
      c:AddRectangle(s[1].x + 1, s[1].y + 1, 22, SMALL - 2, draw.opaque(s[2]))
    end
    local r = box.recent
    for i, colour in ipairs(recent) do
      local x = r.x + (i - 1) * (r.size + r.gap)
      c:AddRectangle(x, r.y, r.size, r.size, draw.opaque(COLOURS.border))
      c:AddRectangle(x + 1, r.y + 1, r.size - 2, r.size - 2, draw.opaque(colour))
    end
  end

  -- Marks rgb on the square and the strip, repainting the square for a new hue, and shows it in the hex field.
  local function mark(rgb)
    local h, sat, v = style.hsv(rgb)
    -- A press keeps the hue it picked, which the colour's rounding to whole channels would drift, and a hue
    -- within a degree of the one shown, 360 beside 0 among them, keeps the mark where it is.
    local apart = math.abs((h - hue + 180) % 360 - 180)
    if sat > 0 and v > 0 and press == nil and apart > 1 then
      hue = h
    end
    if hue ~= painted then
      painted = hue
      paintSquare(hue)
    end
    local sx, sy = at(box.square)
    draw.pos(parts.mark, sx + math.floor(sat * SQUARE_W) - 3, sy + math.floor((1 - v) * SQUARE_H) - 3)
    local hx, hy = at(box.hue)
    draw.pos(parts.hueMark, hx - 2, hy + math.floor((1 - hue / 360) * SQUARE_H) - 2)
    if rgb ~= hexShown then
      hexShown = rgb
      parts.hex.content = style.formatHex(rgb)
    end
    drawSwatches(rgb)
  end

  -- The colour at px, py on the square, or at py on the strip when onHue. A hue picked for a grey keeps the
  -- colour, and only the square repaints in that hue.
  local function colourAt(px, py, onHue)
    local _, sat, v = style.hsv(setting.rgbOf(setting.value()))
    local down = clamp(py / SQUARE_H, 0, 1)
    if onHue then
      hue = (1 - down) * 360
    else
      sat, v = clamp(px / SQUARE_W, 0, 1), 1 - down
    end
    return style.rgb(hue, sat, v)
  end

  -- Saves value unless it is the value last saved.
  local function commit(value)
    if value ~= committed then
      committed = value
      setting.commit(value)
    end
  end

  -- Shows the colour at px, py on the part pressed on the HUD and, through the page's redraw, in the popup,
  -- unsaved. A cursor past the part's edge that changes neither colour nor hue shows nothing new.
  local function pickAt(px, py)
    local rgb = colourAt(px, py, press.onHue)
    if rgb == press.last and hue == press.hue then
      return
    end
    press.last, press.hue = rgb, hue
    setting.preview(rgb)
  end

  -- Ends a held press: the grab area shrinks back over the part pressed.
  local function release()
    local held = press
    press = nil
    local b = held.onHue and box.hue or box.square
    local x, y = at(b)
    draw.pos(held.hit, x, y)
    draw.size(held.hit, b.w, b.h)
    return held
  end

  local function build()
    parts = {}
    local x, y = box.x, box.y
    -- A transparent catcher over the whole page under the popup: a click anywhere else on the page only closes it.
    parts.catcher = clickArea(0, 0, deps.w, deps.h, function()
      p.close()
    end)
    parts.bg = rect(layer, COLOURS.border, x, y, colourpicker.W, box.h)
    draw.hitArea(parts.bg)
    parts.panel = rect(layer, COLOURS.popup, x + 1, y + 1, colourpicker.W - 2, box.h - 2)
    parts.chips = draw.new(ui.Canvas, layer)
    draw.pos(parts.chips, x, y)
    draw.size(parts.chips, colourpicker.W, box.square.y)
    parts.chipHits = {}
    for i, choice in ipairs(setting.choices) do
      local cx, cy = at(box.chips[i])
      parts.chipHits[i] = clickArea(cx, cy, box.chips[i].w, CHIP_H, function()
        commit(choice.id)
      end)
    end
    parts.square = draw.new(ui.Canvas, layer)
    draw.size(parts.square, SQUARE_W, SQUARE_H)
    parts.hue = draw.new(ui.Canvas, layer)
    local hx, hy = at(box.hue)
    draw.pos(parts.hue, hx, hy)
    draw.size(parts.hue, HUE_W, SQUARE_H)
    local segment = SQUARE_H / (#HUE_STOPS - 1)
    for i = 1, #HUE_STOPS - 1 do
      local top = math.floor((i - 1) * segment)
      parts.hue:AddGradientV(0, top, HUE_W, math.floor(i * segment) - top, HUE_STOPS[i], HUE_STOPS[i + 1])
    end
    parts.mark = rect(layer, COLOURS.ring, 0, 0, 6, 6)
    parts.hueMark = rect(layer, COLOURS.ring, 0, 0, HUE_W + 4, 4)
    -- One transparent hit area over each of the square and the strip takes their presses; the one pressed
    -- becomes the grab area while the press is held.
    parts.hits = {}
    for _, onHue in ipairs({ false, true }) do
      local b = onHue and box.hue or box.square
      local bx, by = at(b)
      local hit
      hit = clickArea(bx, by, b.w, b.h, function(_, px, py)
        draw.pressAt(hit, px)
        local mx, my = draw.cursor()
        press = { onHue = onHue, from = setting.value(), hit = hit }
        if mx ~= nil then
          press.origin = { x = mx - (bx + px), y = my - (by + py) }
        end
        lastX, lastY = mx, my
        pickAt(px, py)
      end)
      draw.on(hit, "ONRELEASE", function()
        if press == nil or press.hit ~= hit then
          return
        end
        commit(release().last)
      end)
      parts.hits[onHue] = hit
    end
    local function label(b, content)
      local t = draw.windowText(layer, FONTS.small, ui.AlignMode.TOPLEFT, x + b.x, y + b.y, b.w, b.h)
      set(t, "content", content)
      return t
    end
    parts.labels = {
      label(box.hexLabel, "Hex"),
      label({ x = box.before.x + 30, y = box.before.y, w = SIDE_W - 30, h = SMALL }, "Before"),
      label({ x = box.now.x + 30, y = box.now.y, w = SIDE_W - 30, h = SMALL }, "Now"),
      label(box.recentLabel, "Recent"),
    }
    local fx, fy = at(box.hex)
    parts.hex = controls.inputField(layer, fx, fy, box.hex.w, box.hex.h, 7)
    -- A typed colour saves on Enter. The field may report after the popup has closed.
    controls.onEdit(parts.hex, function(_, reason, contents)
      local rgb = style.parseHex(contents)
      if setting ~= nil and reason == ui.InputFieldActionResult.SUBMIT and rgb ~= nil then
        commit(rgb)
      end
    end)
    parts.swatches = draw.new(ui.Canvas, layer)
    draw.pos(parts.swatches, x, y)
    draw.size(parts.swatches, colourpicker.W, box.h)
    local bx, by = at(box.before)
    parts.beforeHit = clickArea(bx, by, SIDE_W, SMALL, function()
      commit(before)
    end)
    parts.recentHits = {}
    local r = box.recent
    for i = 1, savedappearance.RECENT_COLOURS do
      local rx = x + r.x + (i - 1) * (r.size + r.gap)
      parts.recentHits[i] = clickArea(rx, y + r.y, r.size, r.size, function()
        local rgb = setting.recent()[i]
        if rgb ~= nil then
          commit(rgb)
        end
      end)
    end
  end

  local function destroyParts()
    if parts == nil then
      return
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
    painted, chipsDrawn, swatchesDrawn = nil, nil, nil
  end

  -- Ends a held press, putting back the colour from before it.
  function p.cancel()
    if press ~= nil then
      setting.preview(release().from)
    end
  end

  function p.close()
    if parts == nil then
      return
    end
    p.cancel()
    destroyParts()
    setting = nil
    if deps.closed then
      deps.closed()
    end
  end

  function p.openBeside(right, top, bottom, s)
    local h = colourpicker.layout(#s.choices).h
    local y = bottom + OPEN_GAP
    if y + h > deps.h then
      y = math.max(0, top - OPEN_GAP - h)
    end
    p.open(math.max(0, math.min(right, deps.w) - colourpicker.W), y, s)
  end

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

  function p.open(x, y, s)
    p.close()
    setting = s
    box = colourpicker.layout(#s.choices)
    box.x, box.y = x, y
    before = s.value()
    committed = before
    hexShown = nil
    build()
    p.redraw()
  end

  -- Redraws the open popup from the setting's value, previewed or saved.
  function p.redraw()
    if parts == nil then
      return
    end
    local value = setting.value()
    drawChips(type(value) == "string" and value or nil)
    mark(setting.rgbOf(value))
  end

  -- Moves a held press with the cursor on every rendered frame. It returns before reading the mouse unless a
  -- press is held, and before drawing unless the cursor moved.
  function p.follow()
    if press == nil or press.origin == nil then
      return
    end
    local mx, my = draw.cursor()
    if mx == nil or (mx == lastX and my == lastY) then
      return
    end
    lastX, lastY = mx, my
    local b = press.onHue and box.hue or box.square
    local bx, by = at(b)
    local px = mx - press.origin.x - bx
    local py = my - press.origin.y - by
    draw.pos(press.hit, bx + px - GRAB // 2, by + py - GRAB // 2)
    draw.size(press.hit, GRAB, GRAB)
    pickAt(px, py)
  end

  return p
end

return colourpicker
