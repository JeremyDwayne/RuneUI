-- One tooltip for every icon, bar and frame of the HUD, laid out as the game's ability tooltip and in its colours, or
-- those of the player's window skin: an icon, a name and the time left at the top, then what it does. It opens above
-- the hovered item, or below it when there is no room, inside the side edges, with a white outline on the item.
local tooltip = {}

local draw = require("src/ui/draw")
local id = require("src/data/gameids")
local style = require("src/settings/style")
local util = require("src/lib/util")

local set = draw.set
local rect = draw.rect
local text = draw.text
local FONTS = draw.FONTS
local COLOURS = draw.COLOURS
local WIDTH = 342
-- How far in from its edge the icon sits, and the text.
local PAD = 5
local TEXT_X = 7
local TEXT_W = WIDTH - 2 * TEXT_X
-- Between it and the hovered item.
local GAP = 6
-- The top: the icon's size, where the text beside one starts, the hourglass's size and the height of a row.
local ICON = 40
local NAME_X = PAD + ICON + 6
local TIMER = 20
local NAME_ROW = 20
-- How far down its first row a name starts, level with the text centred beside it.
local NAME_TOP = 2
-- One line of text under the top, and the space between two paragraphs.
local LINE = 17
local PARAGRAPH_SPACE = 4
-- The space above and below a line across it.
local RULE_ABOVE, RULE_BELOW = 6, 4
-- The key: its swatch's size and where its label starts.
local SWATCH_W, SWATCH_H = 14, 10
local KEY_LABEL_X = 28
-- The client reports no text's width, so these are the characters that surely fit a line of text, and the units a
-- character of a name takes on average, with room to spare.
local LINE_CHARS = 48
local NAME_CHAR = 8.4
-- Under this scale the client has no smaller font for the text.
local LEAST_SCALE = 0.75
local NO_KEY = {}

-- How many lines words take, wrapped at chars to a line. Tags such as <col=ffffff> count for nothing.
local function lineCount(words, chars)
  local lines, width = 1, 0
  for word in util.plain(words):gmatch("%S+") do
    if width == 0 then
      width = #word
    elseif width + 1 + #word > chars then
      lines = lines + 1
      width = #word
    else
      width = width + 1 + #word
    end
  end
  return lines
end

-- The box x, y, w, h of an item on the layer from, in the units of to. Both layers are straight on a root of the same
-- size.
local function boxOn(to, from, x, y, w, h)
  x, y, w, h = draw.snap(from, x, y, w, h)
  local ratio = draw.scaleOf(from) / draw.scaleOf(to)
  return draw.px(to, from.x) + x * ratio, draw.px(to, from.y) + y * ratio, w * ratio, h * ratio
end

-- A label that wraps from the top of its box down, so a line fewer than it has room for leaves the space under it.
local function wrapping(panel, font, rgb, width)
  local label = text(panel, font, ui.AlignMode.TOPLEFT, TEXT_X, PAD, width, 0)
  label:AlignTo(ui.AlignMode.TOPLEFT, ui.AlignMode.TOPLEFT)
  set(label, "rgb", rgb)
  return label
end

local function sprite(panel, x, size)
  local c = draw.new(ui.Sprite, panel)
  draw.pos(c, x, PAD)
  draw.size(c, size, size)
  return c
end

-- The top of the tooltip on panel. Returns show(content), which lays it out and returns where it ends.
local function header(panel)
  local icon, timer = sprite(panel, PAD, ICON), sprite(panel, WIDTH - TEXT_X - TIMER, TIMER)
  set(timer, "sprite", id.Sprite.RS3_ICON_SAND_TIMER)
  local name = wrapping(panel, FONTS.tipName, COLOURS.tipName, 0)
  local right = text(panel, FONTS.tipName, ui.AlignMode.BOTTOMRIGHT, TEXT_X, PAD, TEXT_W, NAME_ROW)
  local left = text(panel, FONTS.tipText, ui.AlignMode.TOPLEFT, TEXT_X, 0, TEXT_W, LINE)
  local under = text(panel, FONTS.tipText, ui.AlignMode.BOTTOMRIGHT, TEXT_X, 0, TEXT_W, LINE)
  set(right, "rgb", COLOURS.tipName)
  set(left, "rgb", COLOURS.tipText)
  set(under, "rgb", COLOURS.tipText)
  return function(content)
    set(icon, "hidden", content.icon == nil)
    if content.icon ~= nil then
      draw.icon(icon, content.icon)
    end
    local timed = content.timed == true
    set(timer, "hidden", not timed)
    set(name, "content", content.title)
    set(right, "content", content.right or "")
    set(left, "content", content.left or "")
    set(under, "content", content.under or "")
    local x = content.icon ~= nil and NAME_X or TEXT_X
    local rightW = TEXT_W - (timed and TIMER + 2 or 0)
    draw.size(right, rightW, NAME_ROW)
    -- A name too long for the space beside the right end takes more rows.
    local beside = content.right and math.ceil((#content.right + 1) * NAME_CHAR) or 0
    local nameW = TEXT_X + rightW - x - beside
    local h = NAME_ROW * lineCount(content.title, nameW // NAME_CHAR)
    draw.pos(name, x, PAD + NAME_TOP)
    draw.size(name, nameW, h)
    draw.pos(left, x, PAD + h)
    draw.size(left, TEXT_X + TEXT_W - x, LINE)
    draw.pos(under, TEXT_X, PAD + h)
    if content.left ~= nil or content.under ~= nil then
      h = h + NAME_ROW
    end
    return PAD + math.max(h, content.icon ~= nil and ICON or 0)
  end
end

-- The description of the tooltip on panel, a label for each paragraph, built as a longer one first needs it. Returns
-- show(parts, y), which lays the paragraphs out from y down and returns where they end.
local function description(panel)
  local labels = {}
  return function(parts, y)
    for i = 1, math.max(#parts, #labels) do
      local part, label = parts[i], labels[i]
      if label == nil then
        label = wrapping(panel, FONTS.tipText, COLOURS.tipText, TEXT_W)
        labels[i] = label
      end
      set(label, "hidden", part == nil)
      if part ~= nil then
        local h = LINE * lineCount(part, LINE_CHARS)
        y = y + (i > 1 and PARAGRAPH_SPACE or 0)
        set(label, "content", part)
        draw.pos(label, TEXT_X, y)
        draw.size(label, TEXT_W, h)
        y = y + h
      end
    end
    return y
  end
end

-- The key to an item's colours on panel, a row for each, built as a longer one first needs it. Returns show(key, y),
-- which lays them out from y down and returns where they end.
local function colourKey(panel)
  local rows = {}

  local function row(i)
    if rows[i] == nil then
      local label = text(panel, FONTS.tipText, ui.AlignMode.TOPLEFT, KEY_LABEL_X, 0, 0, LINE)
      set(label, "rgb", COLOURS.tipText)
      draw.size(label, TEXT_X + TEXT_W - KEY_LABEL_X, LINE)
      rows[i] = {
        label = label,
        edge = rect(panel, COLOURS.border, TEXT_X, 0, SWATCH_W, SWATCH_H),
        face = rect(panel, COLOURS.border, 0, 0, 0, 0),
        mark = rect(panel, COLOURS.border, 0, 0, 0, 0),
      }
    end
    return rows[i]
  end

  return function(key, y)
    local pixel = draw.px(panel, 1)
    for i = 1, math.max(#key, #rows) do
      local entry, r = key[i], row(i)
      set(r.label, "hidden", entry == nil)
      set(r.edge, "hidden", entry == nil)
      set(r.face, "hidden", entry == nil)
      set(r.mark, "hidden", entry == nil or not entry.mark)
      if entry ~= nil then
        -- An empty block is as dark as the tooltip, so its swatch takes a light edge.
        set(r.edge, "rgb", entry.rgb == COLOURS.emptyBlock and COLOURS.spotEdge or COLOURS.border)
        set(r.face, "rgb", entry.rgb)
        set(r.label, "content", entry.label)
        local top = y + (LINE - SWATCH_H) // 2
        draw.pos(r.edge, TEXT_X, top)
        draw.pos(r.face, TEXT_X + pixel, top + pixel)
        draw.size(r.face, SWATCH_W - 2 * pixel, SWATCH_H - 2 * pixel)
        draw.pos(r.mark, TEXT_X + SWATCH_W // 2, top)
        draw.size(r.mark, pixel, SWATCH_H)
        draw.pos(r.label, KEY_LABEL_X, y)
        y = y + LINE
      end
    end
    return y
  end
end

-- One that never shows, for icons and frames that have no tooltip, such as a preview's.
local function nothing() end
tooltip.NONE = {
  show = nothing,
  hide = nothing,
  hover = function()
    return { add = nothing, clear = nothing }
  end,
}

-- The tooltip on root, hidden, which draws above the HUD from its first show. With shiftOnly a hovered item shows its
-- tooltip only while Shift is held, as tip.shift reports, so the HUD stays clear in play.
function tooltip.create(root, shiftOnly)
  local layer = draw.new(ui.Layer, root)
  -- What it holds, on a layer of its own, since MoveToFront stops a hidden part straight on layer drawing for good.
  local panel = draw.span(layer)
  -- The lines of its edge, a pixel each from the outside in, then its face, each a rectangle under the next.
  local faces = {}
  for i = 1, #style.GAME_TOOLTIP do
    faces[i] = rect(panel, COLOURS.border, 0, 0, 0, 0)
  end
  -- The lines across it, over the description and over the key, each a dark and a light line of the edge.
  local rules = {}
  for i = 1, 2 do
    rules[i] = { rect(panel, COLOURS.border, 0, 0, 0, 0), rect(panel, COLOURS.border, 0, 0, 0, 0) }
  end
  local showTop, showText, showKey = header(panel), description(panel), colourKey(panel)
  local highlight = draw.outline(root, COLOURS.highlight, 2)
  local raised = false
  local tip = {}
  -- The hovered item as { hover, i, show }: shown is the one whose tooltip shows, and waiting the one that
  -- shows once Shift goes down.
  local shown, waiting = nil, nil
  local shiftDown = false

  local function showItem(item)
    if shown ~= nil then
      shown.hover.index = nil
    end
    item.hover.index = item.i
    shown = item
    item.show(item.i)
  end

  local function setHidden(hidden)
    set(layer, "hidden", hidden)
    draw.hideAll(highlight, hidden)
  end
  setHidden(true)

  -- Draws the edge, the face and the lines across it in colours, a src/settings/style look's tooltip.
  local function paint(colours)
    for i, face in ipairs(faces) do
      set(face, "rgb", colours[i])
    end
    for _, rule in ipairs(rules) do
      set(rule[1], "rgb", colours[1])
      set(rule[2], "rgb", colours[2])
    end
  end
  paint(style.GAME_TOOLTIP)

  -- Takes a src/settings/style look.
  function tip.setLook(look)
    paint(look.tooltip)
  end

  -- Draws rule under what ends at y, or hides it unless wanted. Returns where what comes next starts.
  local function showRule(rule, wanted, y)
    draw.hideAll(rule, not wanted)
    if not wanted then
      return y
    end
    local pixel = draw.px(layer, 1)
    for i, line in ipairs(rule) do
      draw.pos(line, PAD, y + RULE_ABOVE + (i - 1) * pixel)
      draw.size(line, WIDTH - 2 * PAD, pixel)
    end
    return y + RULE_ABOVE + 2 * pixel + RULE_BELOW
  end

  -- Lays content out and sizes the tooltip to it. Returns its height.
  local function fill(content)
    local parts, key = {}, content.key or NO_KEY
    for part in ((content.info or "") .. "<br>"):gmatch("%s*(.-)%s*<br>") do
      parts[#parts + 1] = part ~= "" and part or nil
    end
    local h = showTop(content)
    h = showText(parts, showRule(rules[1], #parts > 0, h))
    h = showKey(key, showRule(rules[2], #key > 0, h))
    h = h + PAD + (#parts + #key > 0 and 2 or 0)
    draw.size(layer, WIDTH, h)
    for i, face in ipairs(faces) do
      local inset = draw.px(layer, i - 1)
      draw.pos(face, inset, inset)
      draw.size(face, WIDTH - 2 * inset, h - 2 * inset)
    end
    return h
  end

  -- Shows content for the item at x, y on from, its element's layer, size tall and width wide, or square for nil.
  -- content, all but title optional:
  --
  -- icon      what draw.icon takes, for an ability, a buff or ammo
  -- title     the name
  -- right     beside it, its time left or its number now, with the hourglass while timed is true
  -- left      under the name, what it is
  -- under     under right, what that is out of
  -- info      what it does, in paragraphs split at <br>
  -- key       what its colours stand for, each { rgb, label, mark }, a mark being a dark line on that colour
  -- around    true to outline the item from outside, for one too thin to hold the outline
  function tip.show(content, from, x, y, size, width)
    draw.scale(layer, math.max(draw.scaleOf(root), LEAST_SCALE))
    local h = fill(content)
    local boxX, boxY, boxW, boxH = boxOn(root, from, x, y, width or size, size)
    local inset = content.around and 0 or draw.px(root, highlight.thickness)
    draw.placeOutline(highlight, boxX + inset, boxY + inset, boxW - 2 * inset, boxH - 2 * inset)
    local left, itemTop, _, itemH = boxOn(layer, from, x, y, size, size)
    local top = itemTop - h - GAP
    if top < 0 then
      top = itemTop + itemH + GAP
    end
    local screenWidth = draw.window(layer)
    if screenWidth ~= nil and screenWidth > WIDTH then
      left = clamp(left, 0, draw.trim(layer, screenWidth - WIDTH))
    end
    draw.pos(layer, left, top)
    setHidden(false)
    -- The client stops drawing a component moved to the front while hidden, so this waits for the first show.
    if not raised then
      raised = true
      layer:MoveToFront()
      for _, side in ipairs(highlight) do
        side:MoveToFront()
      end
    end
  end

  function tip.hide()
    setHidden(true)
  end

  -- Shift went down or up: shows the hovered item's tooltip while it is held, with shiftOnly.
  function tip.shift(down)
    shiftDown = down
    if not shiftOnly then
      return
    end
    if down and waiting ~= nil then
      local item = waiting
      waiting = nil
      showItem(item)
    elseif not down and shown ~= nil and shown.hover.index == shown.i then
      waiting = shown
      shown.hover.index = nil
      shown = nil
      tip.hide()
    end
  end

  function tip.destroy()
    draw.destroy(layer)
    for _, side in ipairs(highlight) do
      draw.destroy(side)
    end
  end

  -- Runs show(i) as the mouse enters items[i]'s edge, and hides the tooltip as it leaves. Returns a hover: index is
  -- the item whose tooltip shows, or nil, for an update to redraw it, over is the item under the mouse with or
  -- without a tooltip, and add(item) wires one more as the next index.
  function tip.hover(items, show)
    local hover = {}
    local count = 0

    function hover.add(item)
      count = count + 1
      local i = count
      local entry = { hover = hover, i = i, show = show }
      draw.on(item.edge, "ONMOUSEOVER", function()
        hover.over = i
        if shiftOnly and not shiftDown then
          waiting = entry
        else
          showItem(entry)
        end
      end)
      draw.on(item.edge, "ONMOUSELEAVE", function()
        if hover.over == i then
          hover.over = nil
        end
        if waiting == entry then
          waiting = nil
        end
        if hover.index == i then
          hover.index = nil
        end
        if shown == entry then
          shown = nil
          tip.hide()
        end
      end)
    end

    -- Hides the tooltip of the item it shows for, one that went away under the mouse, which sends no leave.
    function hover.clear()
      if hover.index ~= nil then
        hover.index = nil
        tip.hide()
      end
    end

    for _, item in ipairs(items) do
      hover.add(item)
    end
    return hover
  end

  return tip
end

return tooltip
