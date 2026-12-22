-- One tooltip for every HUD icon, bar and frame and the options window's icons: a dark panel above the hovered item,
-- below it when there is no room, kept inside the side edges, with a white outline on the item.
local tooltip = {}

local draw = require("src/draw")

local set = draw.set
local rect = draw.rect
local text = draw.text
local FONTS = draw.FONTS
local COLOURS = draw.COLOURS
local TOOLTIP_WIDTH = 240
local TOOLTIP_PAD = 8
local TOOLTIP_GAP = 6
local TOOLTIP_LINE = 14
-- Space above each description paragraph and the foot.
local TOOLTIP_SPACE = 4
-- The key: the space above and below its line, each row's height, its swatch's size and where its label starts.
local KEY_SPACE = 6
local KEY_ROW = 15
local SWATCH_W, SWATCH_H = 14, 10
local KEY_LABEL_X = 28
-- Characters of info that surely fit one tooltip line in the small font; 224 px holds 37 to 41 of prose.
local TOOLTIP_LINE_CHARS = 36
local NO_KEY = {}

-- Description paragraphs at its <br> tags, each { text, lines }, with lines its wrapped line count. Tags such
-- as <col=ffffff> stay in the text and count for nothing.
local function paragraphs(info)
  local out = {}
  for part in (info .. "<br>"):gmatch("(.-)<br>") do
    part = part:match("^%s*(.-)%s*$")
    if part ~= "" then
      local lines = 1
      local width = 0
      for word in part:gsub("<[^>]*>", ""):gmatch("%S+") do
        if width == 0 then
          width = #word
        elseif width + 1 + #word > TOOLTIP_LINE_CHARS then
          lines = lines + 1
          width = #word
        else
          width = width + 1 + #word
        end
      end
      out[#out + 1] = { text = part, lines = lines }
    end
  end
  return out
end

-- The tooltip on root. show(content, x, y, size, width) takes the icon's screen position, its height and, when
-- it is not square, its width, and { title, left, right, info, foot, key, around }: the name, a status row with left
-- and right ends when either is given, the description split into paragraphs at <br>, a last line, and under a line the
-- colours and marks the item draws with, each { rgb, label, mark }, a mark being a dark line on that colour. around
-- draws the outline round the item rather than on it, for one too thin to hold it. hide() clears the tooltip and
-- destroy() removes it. It draws above the HUD from its first show. hover(items, show) wires each item's edge to the
-- tooltip. With shiftOnly, a hovered item shows its tooltip only while Shift is held, as shift(down) reports, so the
-- HUD stays clear in play.
function tooltip.create(root, shiftOnly)
  local layer = draw.new(ui.Layer, root)
  local edge = rect(layer, COLOURS.border, 0, 0, TOOLTIP_WIDTH, 0)
  local inner = rect(layer, COLOURS.tooltipEdge, 1, 1, TOOLTIP_WIDTH - 2, 0)
  local panel = rect(layer, COLOURS.panel, 2, 2, TOOLTIP_WIDTH - 4, 0)
  local textWidth = TOOLTIP_WIDTH - 2 * TOOLTIP_PAD
  local title = text(layer, FONTS.body, ui.AlignMode.TOPLEFT, TOOLTIP_PAD, 6, textWidth, 16)
  local left = text(layer, FONTS.small, ui.AlignMode.TOPLEFT, TOOLTIP_PAD, 24, textWidth, TOOLTIP_LINE)
  local right = text(layer, FONTS.small, ui.AlignMode.BOTTOMRIGHT, TOOLTIP_PAD, 24, textWidth, TOOLTIP_LINE)
  local foot = text(layer, FONTS.small, ui.AlignMode.TOPLEFT, TOOLTIP_PAD, 0, textWidth, TOOLTIP_LINE)
  set(left, "rgb", COLOURS.dimText)
  set(right, "rgb", COLOURS.dimText)
  -- Paragraph labels, built as a longer description first needs them.
  local lines = {}
  -- The key's line, and its rows as { edge, face, label, parts, mark }, each part built as a key first shows it, since
  -- the first show's MoveToFront would stop a hidden one drawing for good.
  local rule = nil
  local keyRows = {}
  local highlight = draw.outline(root, COLOURS.highlight, 2)
  local height = nil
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

  local function keyRow(i)
    local row = keyRows[i]
    if row == nil then
      row = {
        edge = rect(layer, COLOURS.border, TOOLTIP_PAD, 0, SWATCH_W, SWATCH_H),
        face = rect(layer, COLOURS.border, TOOLTIP_PAD + 1, 0, SWATCH_W - 2, SWATCH_H - 2),
        label = text(layer, FONTS.small, ui.AlignMode.TOPLEFT, KEY_LABEL_X, 0, 0, TOOLTIP_LINE),
      }
      draw.size(row.label, TOOLTIP_WIDTH - KEY_LABEL_X - TOOLTIP_PAD, TOOLTIP_LINE)
      row.parts = { row.edge, row.face, row.label }
      keyRows[i] = row
    end
    return row
  end

  -- Lays the key's rows out from y down, hiding the spare ones. Returns where they end.
  local function showKey(key, y)
    if rule == nil and #key > 0 then
      rule = rect(layer, COLOURS.tooltipEdge, TOOLTIP_PAD, 0, textWidth, 1)
    end
    if rule ~= nil then
      set(rule, "hidden", #key == 0)
    end
    if #key > 0 then
      draw.pos(rule, TOOLTIP_PAD, y + KEY_SPACE)
      y = y + 2 * KEY_SPACE
    end
    for i = 1, math.max(#key, #keyRows) do
      local entry, row = key[i], keyRow(i)
      draw.hideAll(row.parts, entry == nil)
      local marked = entry ~= nil and entry.mark == true
      if marked and row.mark == nil then
        row.mark = rect(layer, COLOURS.border, TOOLTIP_PAD + SWATCH_W // 2, 0, 1, SWATCH_H)
      end
      if row.mark ~= nil then
        set(row.mark, "hidden", not marked)
      end
      if entry ~= nil then
        -- An empty block is as dark as the panel, so its swatch takes a light edge.
        set(row.edge, "rgb", entry.rgb == COLOURS.emptyBlock and COLOURS.spotEdge or COLOURS.border)
        set(row.face, "rgb", entry.rgb)
        set(row.label, "content", entry.label)
        local top = y + (TOOLTIP_LINE - SWATCH_H) // 2
        draw.pos(row.edge, TOOLTIP_PAD, top)
        draw.pos(row.face, TOOLTIP_PAD + 1, top + 1)
        if marked then
          draw.pos(row.mark, TOOLTIP_PAD + SWATCH_W // 2, top)
        end
        draw.pos(row.label, KEY_LABEL_X, y)
        y = y + KEY_ROW
      end
    end
    return y
  end

  function tip.show(content, x, y, size, width)
    set(title, "content", content.title)
    set(left, "content", content.left or "")
    set(right, "content", content.right or "")
    -- The status row takes a line only when it has an end to show.
    local h = 24 + ((content.left or content.right) and TOOLTIP_LINE or 0)
    local parts = content.info and paragraphs(content.info) or {}
    for i = 1, math.max(#parts, #lines) do
      local part = parts[i]
      if lines[i] == nil then
        lines[i] = text(layer, FONTS.small, ui.AlignMode.TOPLEFT, TOOLTIP_PAD, 0, textWidth, TOOLTIP_LINE)
        set(lines[i], "rgb", COLOURS.dimText)
      end
      set(lines[i], "hidden", part == nil)
      if part ~= nil then
        h = h + TOOLTIP_SPACE
        set(lines[i], "content", part.text)
        draw.pos(lines[i], TOOLTIP_PAD, h)
        draw.size(lines[i], textWidth, part.lines * TOOLTIP_LINE)
        h = h + part.lines * TOOLTIP_LINE
      end
    end
    -- An empty foot stays shown, since the first show's MoveToFront would stop a hidden one drawing for good.
    set(foot, "content", content.foot or "")
    if content.foot ~= nil then
      h = h + TOOLTIP_SPACE
      draw.pos(foot, TOOLTIP_PAD, h)
      h = h + TOOLTIP_LINE
    end
    local key = content.key or NO_KEY
    h = showKey(key, h)
    h = h + ((#parts > 0 or content.foot ~= nil or #key > 0) and 6 or 2)
    if h ~= height then
      height = h
      layer:SetSize(TOOLTIP_WIDTH, h)
      edge:SetHeight(h)
      inner:SetHeight(h - 2)
      panel:SetHeight(h - 4)
    end
    local top = y - h - TOOLTIP_GAP
    if top < 0 then
      top = y + size + TOOLTIP_GAP
    end
    local screenWidth = tonumber(root.width)
    local panelX = x
    if screenWidth ~= nil and screenWidth > TOOLTIP_WIDTH then
      panelX = math.max(0, math.min(x, screenWidth - TOOLTIP_WIDTH))
    end
    draw.pos(layer, panelX, top)
    local inset = content.around and 0 or highlight.thickness
    draw.placeOutline(highlight, x + inset, y + inset, (width or size) - 2 * inset, size - 2 * inset)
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
    layer:Destroy()
    for _, side in ipairs(highlight) do
      side:Destroy()
    end
  end

  -- Entering item i's edge calls show(i) and leaving the hovered edge hides the tooltip. Returns a table
  -- whose index is the item's whose tooltip shows, or nil, so an update can redraw it, whose over is the item's the
  -- mouse is over, with or without a tooltip, whose add(item) wires one more item as the next index and whose clear()
  -- hides its tooltip.
  function tip.hover(items, show)
    local hover = {}
    local count = 0

    function hover.add(item)
      count = count + 1
      local i = count
      local entry = { hover = hover, i = i, show = show }
      item.edge:Subscribe(ui.Hook.ONMOUSEOVER, function()
        hover.over = i
        if shiftOnly and not shiftDown then
          waiting = entry
        else
          showItem(entry)
        end
      end)
      item.edge:Subscribe(ui.Hook.ONMOUSELEAVE, function()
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
