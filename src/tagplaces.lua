-- Where a party member's tags sit: the 21 places a set of tags starts from, nine inside the cell and three along each
-- of its sides, the two ways a set grows from each, and the box each tag takes. Pure.
local tagplaces = {}

-- The space between two tags, and between a cell and the tags outside it.
local GAP = 1
local AWAY = 2
-- What a tag's height adds to its text size, and its width to its text's, less in a cell of one line.
local TALLER = 3
local WIDER = 6
local LINE_WIDER = 2
-- The width a line of tags inside a cell leaves for the leader's icon and the label beside it, or for the icon alone,
-- and the height tags in its middle column leave for each of its two labels.
local LABEL_ROOM = 48
local ICON_ROOM = 15
local LABEL_H = 13

-- Every place as { id, side, col, row, label }: side nil inside the cell, or the side of it the tags are on, and col
-- and row from 0 to 2 across and down the cell.
tagplaces.PLACES = {}
local byID = {}

local function add(id, side, col, row, label)
  local place = { id = id, side = side, col = col, row = row, label = label }
  tagplaces.PLACES[#tagplaces.PLACES + 1] = place
  byID[id] = place
end

local ACROSS = { "on the left", "in the middle", "on the right" }
local DOWN = { "at the top", "in the middle", "at the bottom" }
for i = 0, 8 do
  local col, row = i % 3, i // 3
  local where = i == 4 and "in the middle" or DOWN[row + 1] .. ", " .. ACROSS[col + 1]
  add("in" .. i + 1, nil, col, row, "Inside, " .. where)
end
for i = 0, 2 do
  add("top" .. i + 1, "top", i, 0, "Above the cell, " .. ACROSS[i + 1])
  add("bottom" .. i + 1, "bottom", i, 2, "Below the cell, " .. ACROSS[i + 1])
  add("left" .. i + 1, "left", 0, i, "Left of the cell, " .. DOWN[i + 1])
  add("right" .. i + 1, "right", 2, i, "Right of the cell, " .. DOWN[i + 1])
end

-- The place with id, or nil.
function tagplaces.find(id)
  return byID[id]
end

-- The id of the place inside a cell nearest to the one with id.
function tagplaces.inside(id)
  local place = byID[id]
  return "in" .. place.row * 3 + place.col + 1
end

-- The way tags in one line and one column grow from place, away from the edge they start at: "right", "left" or
-- "both", and "down", "up" or "both".
local function ways(place)
  local across = place.side == "right" and "right" or place.side == "left" and "left"
  local down = place.side == "top" and "up" or place.side == "bottom" and "down"
  return across or ({ "right", "both", "left" })[place.col + 1], down or ({ "down", "both", "up" })[place.row + 1]
end

local ACROSS_LABELS = { right = "Right", left = "Left", both = "Left and right" }
local DOWN_LABELS = { down = "Down", up = "Up", both = "Up and down" }

-- The labels of the two ways tags grow from the place with id: as a row, then as a column.
function tagplaces.growLabels(id)
  local across, down = ways(byID[id])
  return ACROSS_LABELS[across], DOWN_LABELS[down]
end

-- The part of tag a w wide cell has room for inside it: as many characters as fit in half its width, and no fewer than
-- two.
local function cut(tag, size, w, pad)
  return tag:sub(1, math.max(2, (w // 2 - pad) * 10 // (7 * size)))
end

-- Splits widths, of tags tagH tall, into lines of up to perLine that fit maxW by maxH, as a row fills one line across
-- before the next or a column one down. Returns the lines, each { from, to, w, h }, with the set's w and h, or nil when
-- it does not fit.
local function split(widths, tagH, asRow, perLine, maxW, maxH)
  if not asRow then
    perLine = math.max(1, math.min(perLine, (maxH + GAP) // (tagH + GAP)))
  end
  local lines, line = {}, nil
  for i, w in ipairs(widths) do
    if line == nil or i - line.from >= perLine or (asRow and line.w + GAP + w > maxW) then
      line = { from = i, to = i, w = w, h = tagH }
      lines[#lines + 1] = line
    else
      line.to = i
      line.w = asRow and line.w + GAP + w or math.max(line.w, w)
      line.h = asRow and tagH or line.h + GAP + tagH
    end
  end
  local w, h = 0, 0
  for i, each in ipairs(lines) do
    local gap = i > 1 and GAP or 0
    w = asRow and math.max(w, each.w) or w + gap + each.w
    h = asRow and h + gap + each.h or math.max(h, each.h)
  end
  if h > maxH or (not asRow and #lines > 1 and w > maxW) then
    return nil
  end
  return lines, w, h
end

-- Where the next span, size long, starts in a set total long that grows way, after the before pixels its line already
-- takes of the whole it will.
local function start(way, total, whole, before, size)
  if way == "left" or way == "up" then
    return total - before - size
  end
  return way == "both" and (total - whole) // 2 + before or before
end

-- Lays tags, a member's list in order, on a w by h cell from the place with id as a tier's settings say: tagGrow "row"
-- or "column", tagLine the tags in a line, tagMost how many show and tagSize their text size. labels is
-- the cell's: "both" for a name and a number, "name" for a name alone, which tags share the cell with in one line of
-- their own, or "beside" for a name on the tags' own line, which narrows them.
-- Inside a cell tags leave room for the labels, and those that do not fit are left out but the first. Returns
-- { x, y, w, h, place, lines, <each tag> }, the set's box from the cell's top left, how many tags tall it is and each
-- tag as { text, tag, x, y, w, h }, where one without tag counts those left out, such as "+2".
function tagplaces.arrange(tags, settings, id, w, h, labels)
  local place = byID[id]
  local inside = place.side == nil
  local size = settings.tagSize
  local tagH = size + TALLER
  local oneLine = labels == "beside"
  local pad = oneLine and LINE_WIDER or WIDER
  local asRow = settings.tagGrow == "row"
  local maxW, maxH = math.huge, math.huge
  if inside then
    local room = labels == "name" and ICON_ROOM or LABEL_ROOM
    maxW = oneLine and w // 2 or place.col == 1 and w - 2 or w - 2 - room
    maxH = h - 2
    if labels == "name" then
      maxH = tagH
    elseif place.col == 1 and not oneLine then
      maxH = math.min(maxH, math.max(tagH, maxH - 2 * LABEL_H))
    end
  end

  local texts, lines, setW, setH
  local shown = math.min(#tags, settings.tagMost)
  while lines == nil do
    texts = {}
    local widths = {}
    for i = 1, math.max(1, shown) do
      texts[i] = inside and cut(tags[i], size, w, pad) or tags[i]
    end
    if shown >= 1 and shown < #tags then
      texts[#texts + 1] = "+" .. #tags - shown
    end
    for i, text in ipairs(texts) do
      widths[i] = (7 * size * math.max(2, #text) + 5) // 10 + pad
    end
    lines, setW, setH = split(widths, tagH, asRow, settings.tagLine, maxW, shown == 0 and math.huge or maxH)
    if lines ~= nil then
      texts.widths = widths
    end
    shown = shown - 1
  end
  shown = math.max(1, shown + 1)

  local across, down = ways(place)
  local x, y
  if place.side == "left" or place.side == "right" then
    x = place.side == "left" and -AWAY - setW or w + AWAY
    y = (h - setH) * place.row // 2
  elseif place.side ~= nil then
    x = (w - setW) * place.col // 2
    y = place.side == "top" and -AWAY - setH or h + AWAY
  else
    x = 1 + (w - 2 - setW) * place.col // 2
    y = 1 + (h - 2 - setH) * place.row // 2
  end
  local laid = { x = x, y = y, w = setW, h = setH, place = place, tall = asRow and #lines or lines[1].to }
  local past = 0
  for _, line in ipairs(lines) do
    local before = 0
    for i = line.from, line.to do
      local tagW = asRow and texts.widths[i] or line.w
      local tagX, tagY
      if asRow then
        tagX = start(across, setW, line.w, before, tagW)
        tagY = start(down, setH, setH, past, tagH)
        before = before + tagW + GAP
      else
        tagX = start(across, setW, setW, past, tagW)
        tagY = start(down, setH, line.h, before, tagH)
        before = before + tagH + GAP
      end
      laid[i] = { text = texts[i], tag = i <= shown and tags[i] or nil, x = x + tagX, y = y + tagY, w = tagW, h = tagH }
    end
    past = past + (asRow and tagH or line.w) + GAP
  end
  return laid
end

return tagplaces
