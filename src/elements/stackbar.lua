-- A resource bar of stacks, such as residual souls, necrosis, a weapon's passive or an ammo, as a row of blocks or
-- one bar.
local bardefs = require("src/settings/bardefs")
local barshell = require("src/elements/barshell")
local colour = require("src/lib/colour")
local draw = require("src/ui/draw")
local hudparts = require("src/elements/hudparts")
local style = require("src/settings/style")

local stackbar = {}

local set = draw.set
local COLOURS = draw.COLOURS
local NO_MARKS = {}
-- Pixels from one of a cooldown's stripes to the next.
local STRIPE = 5
-- The width of the line at each of a row's marks.
local MARK = 2

-- The src/settings/bardefs bar called name on root, a src/elements/barshell drawn on one canvas, which is painted
-- again only when the row or the look changes what it shows. show(row) takes a src/track/frames stack row: as blocks,
-- each stands for perBlock stacks and fills once every one is held; as one bar the fill runs to the count, with a
-- line at each of the row's marks. Both are gold up to the whole casts held, and past the number of stacks the look
-- names all in the changed colour. A row with a timer fills in that timer's colour, striped for a cooldown, so its
-- colour is never the only sign.
function stackbar.create(root, name)
  local role = bardefs.BY_NAME[name].role
  local layer = draw.new(ui.Layer, root)
  local canvas = draw.new(ui.Canvas, layer)
  local label = nil
  -- The look shown, the same look with its text outlined, for a name or time over light blocks, the bar's own part,
  -- its width and its label's resolved style.
  local shown, outlined, own, width, textStyle = nil, nil, nil, 0, nil
  local last = nil
  -- What the canvas was last drawn from.
  local drawn = {}

  local function block(x, w, rgb)
    canvas:AddRectangle(x, 0, w, own.height, draw.opaque(COLOURS.border))
    canvas:AddRectangle(x + 1, 1, w - 2, own.height - 2, draw.rgba(rgb))
  end

  -- Diagonal stripes in a darker shade of rgb over the w pixels filled from x, inside the bar's edges.
  local function stripe(x, w, rgb)
    local dark = draw.rgba(colour.with(rgb >> 2 & 0x3f3f3f, colour.opacity(rgb)))
    local tall = own.height - 2
    for left = -tall + STRIPE // 2, w - 1, STRIPE do
      local from, to = math.max(left, 0), math.min(left + tall, w)
      pcall(canvas.AddLine, canvas, x + from, 1 + tall - (from - left), x + to, 1 + tall - (to - left), 2, dark)
    end
  end

  local function drawBlocks(row, filled, gold)
    local per = row.perBlock or 1
    for i, span in ipairs(hudparts.blockSpans(row.max // per, width)) do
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
    local inner = width - 2
    block(0, width, COLOURS.emptyBlock)
    for _, part in ipairs({ { row.count, filled }, { row.gold, gold } }) do
      local w = inner * part[1] // row.max
      if w > 0 then
        canvas:AddRectangle(1, 1, w, own.height - 2, draw.rgba(part[2]))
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

  -- Whether row's words, such as "next hit", fit inside the bar at its label's size. A bar too thin for them draws as
  -- one bar instead of blocks while they hold, so the change of shape tells what the words would.
  local function merged(row)
    return row.words ~= nil and own.height < textStyle.points + 2
  end

  local function redraw()
    local row = last
    local filled = row.timer and own.timer[row.timer] or style.barColourAt(own, row.count)
    local gold = filled == own.rgb and own.gold or filled
    local whole = merged(row)
    local now = { row.count, row.gold, row.max, width, own.height, own.shape, filled, gold, whole, row.timer or false }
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

  -- Shows the count where its label's setting puts it, after the row's name when it has one. The row's words, such as
  -- "next hit", follow it and its text, such as "Icy 7s", takes the place of all of them, both with the label off
  -- too. Returns how far the layer reaches above and below a bar too thin for its name, words or text, as it clips
  -- them.
  local function showLabel()
    local words = last and not merged(last) and last.words or nil
    local text = last and last.text
    local on = textStyle.on or words ~= nil or text ~= nil
    local named = last and last.name
    local reach = math.max(0, (textStyle.points + 5 - own.height) // 2)
    local pad = (words ~= nil or text ~= nil or on and named) and reach or 0
    draw.size(layer, width, own.height + 2 * pad)
    draw.pos(canvas, 0, pad)
    if label == nil then
      if not on then
        return pad
      end
      label = draw.edgedText(layer, draw.FONTS.small, ui.AlignMode.CENTRE, 0, 0, 0, 0)
    end
    set(label, "hidden", not on)
    local spot = { w = width - 8, h = textStyle.points + 4, padX = 4, padY = 0 }
    hudparts.placeLabel(label, textStyle.setting, spot, 0, pad, width, own.height)
    local content = last and (named and named .. " " or "") .. last.count or ""
    if words ~= nil then
      content = content .. ", " .. words
    end
    set(label, "content", text or content)
    hudparts.styleFont(label, textStyle.font, (named or text) and outlined or shown, false, textStyle.rgb)
    return pad
  end

  local bar = barshell.create(layer, name, function(newOwn, look, w)
    shown, own, width = look, newOwn, w
    textStyle = hudparts.resolve(own.labels.value, look, role, own.family)
    outlined = setmetatable({ outline = true }, { __index = look })
    draw.size(canvas, w, own.height)
    if last ~= nil then
      redraw()
    end
    return showLabel()
  end)

  function bar.show(row)
    last = row
    redraw()
    bar.inset = showLabel()
    return bar.reveal()
  end

  return bar
end

return stackbar
