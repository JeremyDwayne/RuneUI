-- The strip under a page's header that shows its part as the HUD draws it, on a dark or a light backdrop, with whether
-- the part is on the screen now in its corner.
--
-- A part's preview draws the picture: a function called with the layer to draw on and stage, below. It returns
-- { show(icon), cancel(), close() }, all but the first optional: show draws the part's settings as they are, with the
-- icon called icon marked, cancel puts back what is held and puts away what is over the mouse, and close frees what is
-- not on the layers. stage is
--
-- w, h, ctx, part     its size, the src/options/context and the part
-- down                how far down the second line of what is over the picture is, or 0 without one
-- say(words, short)   writes words along the bottom, or short, when given, on a page of one column
-- over                a layer over that line, for lists that open
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local grid = require("src/options/grid")
local layout = require("src/lib/layout")
local outerborders = require("src/elements/outerborders")
local status = require("src/options/status")
local view = require("src/elements/view")

local previewstage = {}

-- The strip's height with one line of buttons and lists over the picture.
previewstage.H = 104
local W = draw.WINDOW
local BACKDROPS = { [false] = { rgb = 0x3c4a40, text = W.text }, [true] = { rgb = 0xa9b8ac, text = 0x14110d } }
-- The alpha of a part that is turned off.
local OFF = 0.4
local LINE_H, PAD = 16, controls.ROW_PAD
-- How far in from the strip's edges the buttons and lists over the picture are, and their height.
previewstage.EDGE, previewstage.CONTROL_H = 8, 22
local DOWN = previewstage.CONTROL_H + 6
-- The width of Dark and of Light, which start where the button over them does.
local BUTTON_W = 48
-- How much of the strip's right side Dark and Light take.
previewstage.BUTTONS_W = previewstage.EDGE + 2 * BUTTON_W
-- Where an element that a previewstage.line has yet to put is.
local NOWHERE = { x = 0, y = 0 }
-- The ring round the element a page sets, and the space between them.
local RING, RING_GAP = 2, 2

local function nothing() end

-- A ring on layer for previewstage.line.
function previewstage.ring(layer)
  return draw.outline(layer, W.ring, RING)
end

-- Gives elements, a list of src/elements/view ones, the outer borders of the parts called names, one for each or one
-- for all, as saved says. Those a previewstage.line puts gap apart under one another share one as they do on the HUD,
-- and with no gap each has its own.
function previewstage.borders(elements, names, saved, gap)
  local positions, anchors, named = {}, {}, {}
  for i in ipairs(elements) do
    positions[i], named[i] = NOWHERE, names[i] or names[1]
    anchors[i] = gap and i > 1 and { target = i - 1, side = "bottom", gap = gap, offset = 0 } or nil
  end
  outerborders.fit(elements, saved, named)
  view.resolve(elements, positions, anchors, {})
end

-- Moves elements so that what each shows, with its border, starts at the { x, y } of the same place in at.
function previewstage.put(elements, at)
  local places = {}
  for i, element in ipairs(elements) do
    local box = layout.boxOf(element)
    places[i] = { x = at[i].x - box.x, y = at[i].y - box.y, anchorX = 0, anchorY = 0 }
  end
  outerborders.draw(elements, places)
  for i, element in ipairs(elements) do
    view.place(element, places[i])
  end
end

-- Hides those of elements, src/elements/view ones, that do not fit side by side, gap apart, in room, but never kept,
-- one of them or nil. Returns the others, in order.
function previewstage.fitting(elements, room, gap, kept)
  local left, shown = room - (kept and layout.boxOf(kept).w or -gap), {}
  for _, element in ipairs(elements) do
    local w = layout.boxOf(element).w
    local fits = element == kept or gap + w <= left
    if fits then
      shown[#shown + 1] = element
      left = element == kept and left or left - gap - w
    end
    draw.set(element.layer, "hidden", not fits)
  end
  return shown
end

-- Puts elements in a line gap apart in the middle of stage, side by side when across is true or else one under another,
-- with ring, a previewstage.ring, round the one at chosen, or both nil. Of those side by side only the ones that fit
-- show, with that one, or else the first, always among them. A line still too long for stage fills it, with that one as
-- near its middle as that allows.
function previewstage.line(elements, stage, gap, across, ring, chosen)
  local room, long, middle, at = across and stage.w or stage.h, -gap, 0, {}
  local around, kept = ring and RING + RING_GAP or 0, elements[chosen or 1]
  if across then
    elements = previewstage.fitting(elements, room - 2 * around, gap, kept)
  end
  for _, element in ipairs(elements) do
    local b = layout.boxOf(element)
    if element == kept then
      -- The one its anchor places, where it shows more than that.
      local first = b.first or b
      middle = long + gap + (across and first.x - b.x + first.w // 2 or first.y - b.y + first.h // 2)
    end
    long = long + gap + (across and b.w or b.h)
  end
  -- How far along the line the next element goes.
  local along = room // 2 - long // 2
  if long > room then
    along = clamp(room // 2 - middle, room - long - around, around)
  end
  for i, element in ipairs(elements) do
    local b = layout.boxOf(element)
    local x, y = (stage.w - b.w) // 2, (stage.h - b.h) // 2
    if across then
      x = along
    else
      y = along
    end
    at[i] = { x = x, y = y }
    if ring ~= nil and element == kept then
      draw.placeOutline(ring, x - RING_GAP, y - RING_GAP, b.w + 2 * RING_GAP, b.h + 2 * RING_GAP)
    end
    along = along + gap + (across and b.w or b.h)
  end
  previewstage.put(elements, at)
end

-- Where what is on the strip for part goes on a page w wide: { h, top, down, buttonsY, cornerY, wordsY }, its height,
-- how far down the picture starts, stage's down, and the tops of Dark and Light, of what the corner says and of the
-- words along the bottom. A page of one column has no room beside a picture for those buttons, nor beside the words for
-- the corner. The icons of a bar leave a line of the strip free for both, which a cooldown bar's lists fill.
local function places(w, part)
  local at = { h = previewstage.H, top = 0, down = 0, buttonsY = previewstage.EDGE }
  local narrow, icons = grid.columns(w) == 1, part.icons
  if narrow and icons ~= nil and icons.pickers ~= nil then
    at.h, at.down, at.buttonsY = at.h + DOWN + LINE_H, DOWN, at.buttonsY + DOWN
    at.cornerY = at.h - 2 * LINE_H - 4
  elseif narrow then
    at.top = icons == nil and DOWN or 0
    at.h, at.cornerY = at.h + at.top, at.buttonsY + (previewstage.CONTROL_H - LINE_H) // 2
  end
  at.wordsY = at.h - LINE_H - 4
  at.cornerY = at.cornerY or at.wordsY
  return at
end

-- How tall the strip for part is on a page w wide.
function previewstage.height(w, part)
  return places(w, part).h
end

-- Draws the strip on parent, w wide, for shown: { ctx, page, part, lit, light(lit) }, the context, the page and part
-- shown, whether the backdrop is the light one and what keeps that. Returns the functions of the part's preview, all of
-- them there, say, and outdated(), whether the corner would now say something else.
function previewstage.create(parent, w, shown)
  local part = shown.part
  local at = places(w, part)
  local h = at.h
  draw.rect(parent, W.line, 0, 0, w, h)
  local backdrop = draw.inside(parent, W.panel, 0, 0, w, h)
  local edgeW = draw.px(parent, 1)
  local function inside(top)
    local layer = draw.new(ui.Layer, parent)
    draw.pos(layer, edgeW, top + edgeW)
    draw.size(layer, w - 2 * edgeW, h - top - 2 * edgeW)
    return layer
  end
  local layer = inside(at.top)
  -- The outer borders go behind every element.
  draw.setBack(layer, draw.span(layer))
  local function line(align, y)
    local words = draw.windowText(parent, draw.FONTS.small, align, PAD, y, w - 2 * PAD, LINE_H)
    draw.set(words, "isShadowed", false)
    return words
  end
  local corner, middle = line(ui.AlignMode.TOPLEFT, at.cornerY), line(ui.AlignMode.CENTRE, at.wordsY)
  -- The icon marked, and what the corner says.
  local marked, said = nil, nil
  local stage = {}

  function stage.say(words, short)
    draw.set(middle, "content", grid.columns(w) == 1 and short or words)
  end

  local lit, buttons = shown.lit, {}
  local function paint()
    draw.set(backdrop, "rgb", BACKDROPS[lit].rgb)
    draw.set(corner, "rgb", BACKDROPS[lit].text)
    draw.set(middle, "rgb", BACKDROPS[lit].text)
    controls.showOption(buttons.dark, not lit)
    controls.showOption(buttons.light, lit)
  end
  local group, edge = controls.optionGroup(parent), previewstage.EDGE
  local function option(label, x, light)
    return controls.option(parent, label, x, at.buttonsY, BUTTON_W, previewstage.CONTROL_H, function()
      lit = light
      shown.light(light)
      paint()
    end, group)
  end
  buttons.dark = option("Dark", w - edge - 2 * BUTTON_W, false)
  buttons.light = option("Light", w - edge - BUTTON_W, true)
  paint()

  -- After the buttons, which the lists of a cooldown bar open over.
  local picture = part.preview(layer, {
    w = w - 2,
    h = h - at.top - 2,
    down = at.down,
    ctx = shown.ctx,
    part = part,
    say = stage.say,
    over = inside(0),
  })
  stage.cancel, stage.close = picture.cancel or nothing, picture.close or nothing

  local function wordsNow()
    return status.of(shown.ctx, shown.page, part, marked)
  end

  function stage.show(icon)
    marked = icon
    said = wordsNow()
    draw.set(corner, "content", said)
    stage.say("")
    picture.show(icon)
    draw.fadeLayer(layer, status.off(shown.page, part) and OFF or 1)
  end

  function stage.outdated()
    return said ~= wordsNow()
  end

  return stage
end

return previewstage
