-- Where the boss frame's texts and icons go on and round the boss's own bar, each at one of the 21 places of
-- src/lib/tagplaces. Texts at one place stack, and the icons go beside the texts of their side or past them. Every
-- place is from the bar's top left corner. Pure.
local tagplaces = require("src/lib/tagplaces")

local bosslayout = {}

-- The space between the bar and what is over it, or beside it, and between icons and a text beside them. What is under
-- it starts at the bar's foot.
bosslayout.GAP = 3
local SIDE_GAP = 6
local COLUMN_GAP = 6
-- How far what is on the bar sits in from its sides.
local INSET_X, INSET_Y = 6, 1

-- The column text and a short line of icons at place keep to, 0 left, 1 middle and 2 right: beside the bar, the one
-- next to it.
local function column(place)
  return place.side == "left" and 2 or place.side == "right" and 0 or place.col
end

local NO_REACH = { side = 0, top = 0, foot = 0 }

-- The top left corner of a box w by h at place, past pixels further out than what is next to the bar.
local function corner(bar, place, w, h, past)
  local side, reach = place.side, bar.reach or NO_REACH
  if side == nil then
    return INSET_X + (bar.w - 2 * INSET_X - w) * place.col // 2, INSET_Y + (bar.h - 2 * INSET_Y - h) * place.row // 2
  elseif side == "top" or side == "bottom" then
    local over, under = -bosslayout.GAP - reach.top - past - h, bar.foot + reach.foot + past
    return (bar.w - w) * place.col // 2, side == "top" and over or under
  end
  local out = SIDE_GAP + reach.side + past
  return side == "left" and -out - w or bar.w + out, (bar.h - h) * place.row // 2
end

-- Gives each of texts its box and column, those at one place down from the first in the width of the widest. Returns
-- the box of each place's, { x, y, w, h, place }.
local function stack(bar, texts)
  local stacks, byID = {}, {}
  for _, text in ipairs(texts) do
    local box = byID[text.place]
    if box == nil then
      box = { w = 0, h = 0, place = tagplaces.BY_ID[text.place] }
      byID[text.place], stacks[#stacks + 1] = box, box
    end
    text.y = box.h
    box.w, box.h = math.max(box.w, text.w), box.h + text.h
  end
  for _, box in ipairs(stacks) do
    box.x, box.y = corner(bar, box.place, box.w, box.h, 0)
  end
  for _, text in ipairs(texts) do
    local box = byID[text.place]
    text.x, text.y, text.w = box.x + text.dx, box.y + text.y + text.dy, box.w
    text.column = column(box.place)
  end
  return stacks
end

-- How wide a line of icons at place, over or under the bar, can be beside the texts of stacks on that side: 0 with one
-- at the icons' own place.
local function roomBeside(bar, stacks, place)
  local room = bar.w
  for _, box in ipairs(stacks) do
    if box.place.side == place.side then
      local free = bar.w - box.w - COLUMN_GAP
      if box.place.col == place.col then
        free = 0
      elseif place.col == 1 then
        free = bar.w - 2 * (box.w + COLUMN_GAP)
      elseif box.place.col == 1 then
        free = (bar.w - box.w) // 2 - COLUMN_GAP
      end
      room = math.min(room, free)
    end
  end
  return room
end

-- The box of icons, and how many go to a line.
local function iconBox(bar, stacks, icons)
  local place = tagplaces.BY_ID[icons.place]
  local across = place.side == "top" or place.side == "bottom"
  local one = icons.size + 2 * icons.reach
  local per = math.min(icons.per, icons.count)
  -- How many fit room pixels.
  local function fit(room)
    return (room - one) // icons.step + 1
  end
  local past = 0
  if place.side == nil or across then
    per = math.min(per, math.max(1, fit(bar.w)))
  end
  if across then
    local beside = fit(roomBeside(bar, stacks, place))
    -- At an end of the bar the icons take more lines to stay beside the texts. In the middle they go past them.
    if beside >= (place.col == 1 and per or 1) then
      per = math.min(per, beside)
    else
      for _, box in ipairs(stacks) do
        past = box.place.side == place.side and math.max(past, box.h) or past
      end
    end
  end
  local w, h = (per - 1) * icons.step + one, (icons.count - 1) // per * icons.step + one
  if not across and place.side then
    local _, y = corner(bar, place, w, h, 0)
    for _, box in ipairs(stacks) do
      if box.place.side == place.side and y < box.y + box.h and box.y < y + h then
        past = math.max(past, box.w + SIDE_GAP)
      end
    end
  end
  local x, y = corner(bar, place, w, h, past)
  return { x = x, y = y, w = w, h = h, per = per, column = column(place) }
end

-- Lays texts and icons round bar, { w, h, foot, reach }, foot being where what is under it starts and reach how far a
-- border round it goes, as src/settings/outerborder gives it, nil for none. Returns the box round it all as x, y, w, h.
--
-- Each of texts is { place, w, h, dx, dy }: a place's id, the room it takes and a nudge. It gets x, y, w and column, 0
-- left, 1 middle and 2 right. icons, nil for none, is { place, count, per, size, step, reach }: how many there are and
-- go to a line, a side, the pixels from one to the next and how far a border goes round. It gets a { x, y } for each.
function bosslayout.arrange(bar, texts, icons)
  local stacks = stack(bar, texts)
  local left, top, right, bottom = 0, 0, bar.w, bar.foot - bosslayout.GAP
  local function cover(box)
    left, top = math.min(left, box.x), math.min(top, box.y)
    right, bottom = math.max(right, box.x + box.w), math.max(bottom, box.y + box.h)
  end
  for _, text in ipairs(texts) do
    cover(text)
  end
  if icons then
    local box = iconBox(bar, stacks, icons)
    cover(box)
    for i = 1, icons.count do
      local line = (i - 1) // box.per
      local short = box.per - math.min(box.per, icons.count - line * box.per)
      icons[i] = {
        x = box.x + icons.reach + (i - 1) % box.per * icons.step + short * icons.step * box.column / 2,
        y = box.y + icons.reach + line * icons.step,
      }
    end
  end
  return left, top, right - left, bottom - top
end

return bosslayout
