-- A resource bar with a fill: adrenaline, with its two markers, and the familiar's lifepoints and special move
-- points.
local bardefs = require("src/settings/bardefs")
local barshell = require("src/elements/barshell")
local boxborder = require("src/elements/boxborder")
local colour = require("src/lib/colour")
local draw = require("src/ui/draw")
local fillbar = require("src/ui/fillbar")
local hudparts = require("src/elements/hudparts")
local style = require("src/settings/style")
local textfit = require("src/lib/textfit")

local resourcebar = {}

local set = draw.set
local pos = draw.pos
local rect = draw.rect
local COLOURS = draw.COLOURS
-- The share of a centred percent label's box at which its text ends, and how far a label sits in from the bar's ends
-- in the left or right column.
local PERCENT_ON_FILL = 0.56
local LABEL_PAD = 4

-- The src/settings/bardefs bar called name on root, a src/elements/barshell: its percent where its label's setting
-- puts it, centred by default, over its fill, in a changed colour past the value the look names, and a mark at each
-- marker the model has. show(model) takes { fill, text, markers } and eases to the fill, or jumps to it when the bar
-- was hidden. ease(seconds) moves the fill on, doing nothing while it is still.
function resourcebar.create(root, name)
  local role = bardefs.BY_NAME[name].role
  local layer = draw.new(ui.Layer, root)
  -- The label goes on layer, and the bar under it on a layer of its own.
  local body = draw.new(ui.Layer, layer)
  local border = boxborder.create(body)
  local track = rect(body, COLOURS.track, 1, 1, 0, 0)
  local fill = fillbar.create(body, 0, COLOURS.track, 1, 1, 0, 0)
  border.cover()
  local markers = {}
  local label = draw.edgedText(layer, draw.FONTS.body, ui.AlignMode.CENTRE, 0, 0, 0, 0)
  -- The look shown, the bar's part of it, its width and how far in from its edges the fill is, and the model shown.
  local shown, own, width, edge = nil, nil, 0, 1
  local last = nil
  -- The label's resolved style in the look shown, with its box's x, w and column.
  local text = nil
  local fillShown = 0

  -- Draws what depends on the fill drawn: the bar's colour, the label's and each marker's shade.
  local function styleFill()
    -- Nudged so a fill of 0.29 counts as 29%.
    local rgb = style.barColourAt(own, math.floor(fillShown * 100 + 1e-6))
    fill.setColour(rgb)
    local right = text.x + text.w
    if text.column == 0 then
      right = text.x + textfit.width(last and last.text or "", text.points)
    elseif text.column == 1 then
      right = text.x + text.w * PERCENT_ON_FILL
    end
    local dark = text.rgb == nil and shown.auto and colour.dark(fill.tone(rgb)) and fillShown * width >= right
    hudparts.styleFont(label, text.font, shown, dark, text.rgb)
    for i, marker in ipairs(last and last.markers or {}) do
      hudparts.shadeMark(markers[i], fillShown >= marker.at)
    end
  end

  local function placeMarkers()
    local inner, pixel = width - 2 * edge, draw.px(layer, 1)
    for i, marker in ipairs(last and last.markers or {}) do
      if markers[i] == nil then
        markers[i] = hudparts.barMark(body, 0, 1, 0)
      end
      pos(markers[i], math.min(draw.trim(layer, marker.at * inner), inner - pixel) + edge, edge)
      draw.size(markers[i], pixel, own.height - 2 * edge)
    end
  end

  local bar = barshell.create(layer, name, function(newOwn, look, w, margin)
    shown, own, width = look, newOwn, w
    local h = own.height
    hudparts.frame(layer, body, w, h, margin)
    edge = border.place(0, 0, w, h, own.border)
    pos(track, edge, edge)
    draw.size(track, w - 2 * edge, h - 2 * edge)
    fill.setBox(edge, edge, w - 2 * edge, h - 2 * edge)
    fill.setShading(own.shading)
    fill.setTexture(own.texture, own.textureStrength)
    text = hudparts.resolve(own.labels.value, look, role, own.family)
    local spot = { w = w - 2 * LABEL_PAD, h = text.points + 4, padX = LABEL_PAD, padY = 0 }
    text.x, text.w, text.column = hudparts.placeLabel(label, text.setting, spot, margin, margin, w, h)
    text.x = text.x - margin
    set(label, "hidden", not text.on)
    placeMarkers()
    styleFill()
  end)

  function bar.show(model)
    last = model
    if bar.hidden then
      fillShown = model.fill
      fill.setFill(fillShown)
    else
      fill.easeTo(model.fill)
    end
    set(label, "content", model.text)
    placeMarkers()
    styleFill()
    return bar.reveal()
  end

  function bar.ease(seconds)
    local now = not bar.hidden and fill.step(seconds) or nil
    if now ~= nil then
      fillShown = now
      styleFill()
    end
  end

  return bar
end

return resourcebar
