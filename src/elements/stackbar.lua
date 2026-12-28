-- A resource bar of stacks, such as residual souls, necrosis, a weapon's passive or an ammo, as a row of blocks or
-- one bar.
local bardefs = require("src/settings/bardefs")
local barshell = require("src/elements/barshell")
local boxborder = require("src/elements/boxborder")
local colour = require("src/lib/colour")
local draw = require("src/ui/draw")
local hudparts = require("src/elements/hudparts")
local paint = require("src/ui/paint")
local style = require("src/settings/style")

local stackbar = {}

local set = draw.set
local COLOURS = draw.COLOURS
local NO_MARKS = {}
-- How far one of a cooldown's stripes is from the next.
local STRIPE = 5
-- The width in pixels of the line at each of a row's marks.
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
  -- The look shown, the bar's own part of it, its width, the margin round it and its label's resolved style.
  local shown, own, width, margin, textStyle = nil, nil, 0, 0, nil
  local last = nil

  -- Draws a box w wide at x filled with rgb inside its border, over black unless it has none, and returns how wide
  -- that border is. outline draws the border itself, once the box holds everything.
  local function block(x, w, rgb)
    local border, thickness = boxborder.fit(canvas, own.border, w, own.height)
    local edge = draw.px(canvas, thickness)
    local h = own.height - 2 * edge
    if border.width > 0 then
      paint.rect(canvas, x + edge, edge, w - 2 * edge, h, draw.opaque(COLOURS.border))
    end
    paint.rect(canvas, x + edge, edge, w - 2 * edge, h, draw.rgba(rgb))
    return edge
  end
  local function outline(x, w)
    boxborder.paint(canvas, x, 0, w, own.height, boxborder.fit(canvas, own.border, w, own.height))
  end

  -- Diagonal stripes in a darker shade of rgb over what is filled, w wide from x, inside edges edge thick.
  local function stripe(x, w, rgb, edge)
    local dark = draw.rgba(colour.with(rgb >> 2 & 0x3f3f3f, colour.opacity(rgb)))
    local tall = own.height - 2 * edge
    for left = -tall + STRIPE // 2, w - 1, STRIPE do
      local from, to = math.max(left, 0), math.min(left + tall, w)
      local foot = edge + tall
      paint.line(canvas, x + from, foot - (from - left), x + to, foot - (to - left), 2, dark)
    end
  end

  local function drawBlocks(row, filled, gold)
    local per = row.perBlock or 1
    for i, span in ipairs(hudparts.blockSpans(canvas, row.max // per, width)) do
      local rgb = COLOURS.emptyBlock
      if i * per <= row.gold then
        rgb = gold
      elseif i * per <= row.count then
        rgb = filled
      end
      local edge = block(span.x, span.w, rgb)
      if row.timer == "cooldown" and i * per <= row.count then
        stripe(span.x + edge, span.w - 2 * edge, rgb, edge)
      end
      outline(span.x, span.w)
    end
  end

  local function drawBar(row, filled, gold)
    local edge = block(0, width, COLOURS.emptyBlock)
    local inner, h = width - 2 * edge, own.height - 2 * edge
    for _, part in ipairs({ { row.count, filled }, { row.gold, gold } }) do
      local w = draw.trim(canvas, inner * part[1] / row.max)
      if w > 0 then
        paint.rect(canvas, edge, edge, w, h, draw.rgba(part[2]))
      end
    end
    for _, at in ipairs(row.marks or NO_MARKS) do
      local rgb = row.count >= at and COLOURS.border or COLOURS.highlight
      local x = edge + draw.trim(canvas, inner * at / row.max)
      paint.rect(canvas, x, edge, draw.px(canvas, MARK), h, draw.opaque(rgb))
    end
    if row.timer == "cooldown" then
      stripe(edge, draw.trim(canvas, inner * row.count / row.max), filled, edge)
    end
    outline(0, width)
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
    local count, h, shape, border = row.count, own.height, own.shape, own.border
    if not draw.stale(canvas, count, row.gold, row.max, width, h, shape, filled, gold, whole, row.timer, border) then
      return
    end
    canvas:Clear()
    local paintRow = (own.shape == "bar" or whole) and drawBar or drawBlocks
    paintRow(row, filled, gold)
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
    draw.size(layer, width + 2 * margin, own.height + 2 * (pad + margin))
    draw.pos(canvas, margin, pad + margin)
    if label == nil then
      if not on then
        return pad
      end
      label = draw.edgedText(layer, draw.FONTS.small, ui.AlignMode.CENTRE, 0, 0, 0, 0)
    end
    set(label, "hidden", not on)
    local spot = { w = width - 8, h = textStyle.points + 4, padX = 4, padY = 0 }
    hudparts.placeLabel(label, textStyle.setting, spot, margin, pad + margin, width, own.height)
    local content = last and (named and named .. " " or "") .. last.count or ""
    if words ~= nil then
      content = content .. ", " .. words
    end
    set(label, "content", text or content)
    -- A name or a time is always outlined, as it runs over light blocks.
    hudparts.styleFont(label, textStyle.font, shown, false, textStyle.rgb, named ~= nil or text ~= nil)
    return pad
  end

  local bar = barshell.create(layer, name, function(newOwn, look, w, newMargin)
    shown, own, width, margin = look, newOwn, w, newMargin
    textStyle = hudparts.resolve(own.labels.value, look, role, own.family)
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
