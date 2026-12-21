-- A resource bar of stacks: residual souls, necrosis, Bloodlust, the Bow of the Last Guardian or the ammo in use, as a
-- row of blocks or one bar.
local bardefs = require("src/bardefs")
local draw = require("src/draw")
local hudparts = require("src/hudparts")
local labels = require("src/labels")
local style = require("src/style")

local stackbar = {}

local set = draw.set
local COLOURS = draw.COLOURS

-- The src/bardefs bar called name on root, drawn in its look from look.bars on one canvas. show(row) takes a src/frames
-- stack row: each of its blocks stands for perBlock stacks and fills once every one is held, gold up to the whole casts
-- held. As one bar, the fill runs to the count, gold up to the whole casts. Past the number of stacks the look names,
-- everything filled takes the changed colour. The count shows where its label's setting puts it. A row's words, such as
-- "next hit", show after it whether or not the label is on, so its colour is never the only sign, or on a bar too thin
-- for them the blocks join into one bar, and its text, such as a cooldown's "28", shows in place of both the same way.
-- A cooling row's blocks fill in the cooldown red. conceal(room) hides
-- the bar, keeping its place when room is true; a bar that needs an item starts with none. All of these and
-- setLook(look) return whether the bounds changed. The canvas is redrawn only when the row or the look changes what it
-- shows. While a row's text or words show, the layer, which clips, reaches above and below a bar thinner than the
-- label by bounds.y, so they show whole while the bar stays where it is placed.
function stackbar.create(root, name)
  local layer = draw.new(ui.Layer, root)
  local canvas = draw.new(ui.Canvas, layer)
  local label = nil
  set(layer, "hidden", true)
  local bounds = { x = 0, y = 0, w = 0, h = 0 }
  local pad = 0
  local bar = { layer = layer, bounds = bounds }
  local shown, own = nil, nil
  local last = nil
  local hidden, room = true, bardefs.BY_NAME[name].needs == nil
  -- What the canvas was last drawn from.
  local drawn = {}

  local function setBounds()
    local w, h = own.width, own.height
    if hidden and not room then
      w, h = 0, 0
    end
    local moved = bounds.w ~= w or bounds.h ~= h or bounds.y ~= pad
    bounds.y, bounds.w, bounds.h = pad, w, h
    return moved
  end

  local function block(x, w, rgb)
    canvas:AddRectangle(x, 0, w, own.height, draw.opaque(COLOURS.border))
    canvas:AddRectangle(x + 1, 1, w - 2, own.height - 2, draw.opaque(rgb))
  end

  local function drawBlocks(row, filled, gold)
    local per = row.perBlock or 1
    for i, span in ipairs(hudparts.blockSpans(row.max // per, own.width)) do
      local rgb = COLOURS.emptyBlock
      if i * per <= row.gold then
        rgb = gold
      elseif i * per <= row.count then
        rgb = filled
      end
      block(span.x, span.w, rgb)
    end
  end

  local function drawBar(row, filled, gold)
    local inner = own.width - 2
    block(0, own.width, COLOURS.emptyBlock)
    for _, part in ipairs({ { row.count, filled }, { row.gold, gold } }) do
      local w = inner * part[1] // row.max
      if w > 0 then
        canvas:AddRectangle(1, 1, w, own.height - 2, draw.opaque(part[2]))
      end
    end
  end

  local role = bardefs.BY_NAME[name].role
  -- Whether row's words, such as "next hit", fit inside the bar at its label's size. A bar too thin for them draws as
  -- one bar instead of blocks while they hold, so the change of shape tells what the words would.
  local function merged(row)
    return row.words ~= nil and own.height < labels.points(own.labels.value, shown, role) + 2
  end

  local function redraw()
    local row = last
    local filled = row.cooling and COLOURS.cooldown or style.barColourAt(own, row.count)
    local gold = filled == own.rgb and own.gold or filled
    local whole = merged(row)
    local now = { row.count, row.gold, row.max, own.width, own.height, own.shape, filled, gold, whole }
    local same = true
    for i, value in ipairs(now) do
      same = same and drawn[i] == value
    end
    if same then
      return
    end
    drawn = now
    canvas:Clear()
    local paint = (own.shape == "bar" or whole) and drawBar or drawBlocks
    paint(row, filled, gold)
  end

  local function showLabel()
    local words = last and not merged(last) and last.words or nil
    local text = last and last.text
    local setting = own.labels.value
    local on = setting.on or words ~= nil or text ~= nil
    local points = labels.points(setting, shown, role)
    pad = (words ~= nil or text ~= nil) and math.max(0, (points + 5 - own.height) // 2) or 0
    draw.size(layer, own.width, own.height + 2 * pad)
    draw.pos(canvas, 0, pad)
    if label == nil then
      if not on then
        return
      end
      label = draw.edgedText(layer, draw.FONTS.small, ui.AlignMode.CENTRE, 0, 0, 0, 0)
    end
    set(label, "hidden", not on)
    local spot = { w = own.width - 8, h = points + 4, padX = 4, padY = 0 }
    hudparts.placeLabel(label, setting, spot, 0, pad, own.width, own.height)
    local content = last and tostring(last.count) or ""
    if words ~= nil then
      content = content .. ", " .. words
    end
    set(label, "content", text or content)
    local font = labels.font(setting, shown, role, own.family)
    hudparts.styleFont(label, font, shown, false, labels.rgb(setting.colour))
  end

  function bar.show(row)
    last = row
    hidden = false
    set(layer, "hidden", false)
    redraw()
    showLabel()
    return setBounds()
  end

  function bar.conceal(keep)
    hidden, room = true, keep
    set(layer, "hidden", true)
    return setBounds()
  end

  function bar.setLook(look)
    if look == shown then
      return false
    end
    shown, own = look, look.bars[name]
    draw.size(canvas, own.width, own.height)
    if last ~= nil then
      redraw()
    end
    showLabel()
    return setBounds()
  end

  bar.setLook(hudparts.DEFAULT_LOOK)
  return bar
end

return stackbar
