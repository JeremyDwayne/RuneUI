-- A resource bar of stacks, such as residual souls, necrosis, a weapon's passive or an ammo, as a row of blocks or one
-- bar.
local bardefs = require("src/bardefs")
local draw = require("src/draw")
local hudparts = require("src/hudparts")
local labels = require("src/labels")
local style = require("src/style")

local stackbar = {}

local set = draw.set
local COLOURS = draw.COLOURS
local NO_MARKS = {}
-- Pixels from one of a cooldown's stripes to the next.
local STRIPE = 5
-- The width of the line at each of a row's marks.
local MARK = 2

-- The src/bardefs bar called name on root, drawn in its look from look.bars on one canvas. show(row) takes a src/frames
-- stack row: each of its blocks stands for perBlock stacks and fills once every one is held, gold up to the whole casts
-- held. As one bar, the fill runs to the count, gold up to the whole casts, with a line at each of the row's marks,
-- dark once passed and white until then. Past the number of stacks the look names, everything filled takes the changed
-- colour. The count shows where its label's setting puts it. A row's words, such as "next hit", show after it whether
-- or not the label is on, so its colour is never the only sign, or on a bar too thin for them the blocks join into one
-- bar. A row's name shows before its count, and its text, such as "Icy 7s", shows in place of all of them whether or
-- not the label is on. A row with a timer fills in that timer's colour, striped for a cooldown, so its colour is never
-- the only sign. conceal(room) hides the bar, keeping its place when room is true; a bar that needs an item or starts
-- off begins with none. All of these and setLook(look) return whether the bounds changed. The canvas is redrawn only
-- when the row or the look changes what it shows. While its name, words or text show, the layer, which clips, reaches
-- above and below a bar thinner than the label by bounds.y, so it shows whole while the bar stays where it is placed.
function stackbar.create(root, name)
  local layer = draw.new(ui.Layer, root)
  local canvas = draw.new(ui.Canvas, layer)
  local label = nil
  set(layer, "hidden", true)
  local bounds = { x = 0, y = 0, w = 0, h = 0 }
  local pad = 0
  local bar = { layer = layer, bounds = bounds }
  -- The look shown, the same look with its text outlined, for a name or time over light blocks, and the bar's own.
  local shown, outlined, own = nil, nil, nil
  local last = nil
  local def = bardefs.BY_NAME[name]
  local hidden, room = true, def.needs == nil and not def.off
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

  -- Diagonal stripes in a darker shade of rgb over the w pixels filled from x, inside the bar's edges.
  local function stripe(x, w, rgb)
    local dark = draw.opaque((rgb >> 2) & 0x3f3f3f)
    local tall = own.height - 2
    for left = -tall + STRIPE // 2, w - 1, STRIPE do
      local from, to = math.max(left, 0), math.min(left + tall, w)
      pcall(canvas.AddLine, canvas, x + from, 1 + tall - (from - left), x + to, 1 + tall - (to - left), 2, dark)
    end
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
      if row.timer == "cooldown" and i * per <= row.count then
        stripe(span.x + 1, span.w - 2, rgb)
      end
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
    for _, at in ipairs(row.marks or NO_MARKS) do
      local rgb = row.count >= at and COLOURS.border or COLOURS.highlight
      canvas:AddRectangle(1 + inner * at // row.max, 1, MARK, own.height - 2, draw.opaque(rgb))
    end
    if row.timer == "cooldown" then
      stripe(1, inner * row.count // row.max, filled)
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
    local filled = row.timer and own.timer[row.timer] or style.barColourAt(own, row.count)
    local gold = filled == own.rgb and own.gold or filled
    local whole = merged(row)
    local now =
      { row.count, row.gold, row.max, own.width, own.height, own.shape, filled, gold, whole, row.timer or false }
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
    local named = last and last.name
    pad = (words ~= nil or text ~= nil or on and named) and math.max(0, (points + 5 - own.height) // 2) or 0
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
    local content = last and (named and named .. " " or "") .. last.count or ""
    if words ~= nil then
      content = content .. ", " .. words
    end
    set(label, "content", text or content)
    local font = labels.font(setting, shown, role, own.family)
    hudparts.styleFont(label, font, (named or text) and outlined or shown, false, labels.rgb(setting.colour))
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
    outlined = setmetatable({ outline = true }, { __index = look })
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
