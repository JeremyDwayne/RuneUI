-- A resource bar with a fill: adrenaline, with its two markers, and the familiar's lifepoints and special move points.
local bardefs = require("src/bardefs")
local draw = require("src/draw")
local hudparts = require("src/hudparts")
local labels = require("src/labels")
local style = require("src/style")

local resourcebar = {}

local set = draw.set
local pos = draw.pos
local rect = draw.rect
local COLOURS = draw.COLOURS
-- The share of a centred percent label's box at which its text ends, and how far a label sits in from the bar's ends
-- in the left or right column.
local PERCENT_ON_FILL = 0.56
local LABEL_PAD = 4

-- The src/bardefs bar called name on root, drawn in its look from look.bars: its percent where its label's setting puts
-- it, centred by default, over its fill, in a changed colour past the value the look names, and a mark at each marker
-- the model has. show(model) takes { fill, text, markers } and eases to the fill, or jumps to it when the bar was
-- hidden. conceal(room) hides the bar, keeping its place when room is true. Both, and setLook(look), return whether the
-- bounds changed. ease(seconds) moves the fill on, doing nothing while it is still.
function resourcebar.create(root, name)
  local role = bardefs.BY_NAME[name].role
  local layer = draw.new(ui.Layer, root)
  local border = rect(layer, COLOURS.border, 0, 0, 0, 0)
  local track = rect(layer, COLOURS.track, 1, 1, 0, 0)
  local fill = draw.bar(layer, 0, COLOURS.track, 1, 1, 0, 0)
  local markers = {}
  local label = draw.edgedText(layer, draw.FONTS.body, ui.AlignMode.CENTRE, 0, 0, 0, 0)
  set(layer, "hidden", true)
  local bounds = { x = 0, y = 0, w = 0, h = 0 }
  local bar = { layer = layer, bounds = bounds }
  -- The look and model shown, the fill drawn, whether the bar is hidden and, if so, whether it keeps its place.
  local shown, own = nil, nil
  local last = nil
  -- The label's setting, its box's x and w and column, and its points, font and own colour, from the look shown.
  local text = {}
  local fillShown = 0
  local hidden, room = true, true

  local function setBounds()
    local w, h = own.width, own.height
    if hidden and not room then
      w, h = 0, 0
    end
    local moved = bounds.w ~= w or bounds.h ~= h
    bounds.w, bounds.h = w, h
    return moved
  end

  -- Draws what depends on the fill drawn: the bar's colour, the label's and each marker's shade.
  local function styleFill()
    -- Nudged so a fill of 0.29 counts as 29%.
    local rgb = style.barColourAt(own, math.floor(fillShown * 100 + 1e-6))
    fill.setColour(rgb)
    local right = text.x + text.w
    if text.column == 0 then
      right = text.x + labels.width(last and last.text or "", text.points)
    elseif text.column == 1 then
      right = text.x + text.w * PERCENT_ON_FILL
    end
    local dark = text.rgb == nil and shown.auto and style.dark(rgb) and fillShown * own.width >= right
    hudparts.styleFont(label, text.font, shown, dark, text.rgb)
    for i, marker in ipairs(last and last.markers or {}) do
      hudparts.shadeMark(markers[i], fillShown >= marker.at)
    end
  end

  local function placeMarkers()
    local inner = own.width - 2
    for i, marker in ipairs(last and last.markers or {}) do
      if markers[i] == nil then
        markers[i] = hudparts.barMark(layer, 0, 1, 0)
      end
      pos(markers[i], math.min(math.floor(marker.at * inner), inner - 1) + 1, 1)
      draw.size(markers[i], 1, own.height - 2)
    end
  end

  function bar.show(model)
    last = model
    if hidden then
      fillShown = model.fill
      fill.setFill(fillShown)
    else
      fill.easeTo(model.fill)
    end
    hidden = false
    set(layer, "hidden", false)
    set(label, "content", model.text)
    placeMarkers()
    styleFill()
    return setBounds()
  end

  function bar.conceal(keep)
    hidden, room = true, keep
    set(layer, "hidden", true)
    return setBounds()
  end

  function bar.ease(seconds)
    local now = not hidden and fill.step(seconds) or nil
    if now ~= nil then
      fillShown = now
      styleFill()
    end
  end

  function bar.setLook(look)
    if look == shown then
      return false
    end
    shown, own = look, look.bars[name]
    local w, h = own.width, own.height
    draw.size(layer, w, h)
    draw.size(border, w, h)
    draw.size(track, w - 2, h - 2)
    fill.setBox(1, 1, w - 2, h - 2)
    fill.setTexture(own.texture)
    local setting = own.labels.value
    text.points = labels.points(setting, look, role)
    text.font = labels.font(setting, look, role, own.family)
    text.rgb = labels.rgb(setting.colour)
    local spot = { w = w - 2 * LABEL_PAD, h = text.points + 4, padX = LABEL_PAD, padY = 0 }
    local x, _, labelW, _, column = hudparts.placeLabel(label, setting, spot, 0, 0, w, h)
    text.x, text.w, text.column = x, labelW, column
    set(label, "hidden", not setting.on)
    placeMarkers()
    styleFill()
    return setBounds()
  end

  bar.setLook(hudparts.DEFAULT_LOOK)
  return bar
end

return resourcebar
