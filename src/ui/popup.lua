-- A popup that opens beside what it belongs to, inside the layer it is on, and closes on a click anywhere else.
local draw = require("src/ui/draw")

local popup = {}

-- How many are open.
local open = 0

function popup.anyOpen()
  return open > 0
end

-- Where the top left of a w by h box goes, x then y, for it to open from anchor inside a screenW by screenH screen.
-- anchor is a point, { x, y }, or a box, { x, y, h }, which it opens under, or over when there is only room there. One
-- larger than the screen can go past its top or left, no further than shows the other end.
function popup.place(anchor, w, h, screenW, screenH)
  local y = anchor.y + (anchor.h or 0)
  if anchor.h ~= nil and y + h > screenH and anchor.y >= h then
    y = anchor.y - h
  end
  local right, bottom = screenW - w, screenH - h
  return clamp(anchor.x, math.min(0, right), math.max(0, right)), clamp(y, math.min(0, bottom), math.max(0, bottom))
end

-- A popup on parent in palette's colour called face, with an edge of its colour called edge, both read as it opens. It
-- is built as it opens and destroyed as it closes, so it holds nothing while closed. closed, optional, runs as it
-- closes, before its layer goes. room is parent's size, { w, h }, or nil when it spans the game window, whose size is
-- then read as the popup opens.
function popup.create(parent, palette, face, edge, closed, room)
  local p = {}
  local layer, sheet, rim, fill = nil, nil, nil, nil
  local screenW, screenH = 0, 0

  function p.isOpen()
    return layer ~= nil
  end

  function p.close()
    if layer == nil then
      return
    end
    local going, under = layer, sheet
    layer, open = nil, open - 1
    if closed ~= nil then
      closed()
    end
    draw.destroy(going)
    draw.destroy(under)
  end

  -- Builds an empty popup, for place to show, over a black sheet at shade, clear when nil, that covers parent and
  -- takes the click that closes it. Returns its layer, and the hit area that fills it and stops a click between its
  -- parts from closing it.
  function p.open(shade)
    p.close()
    if room ~= nil then
      screenW, screenH = room.w, room.h
    else
      local w, h = draw.window(parent)
      screenW, screenH = w or 0, h or 0
    end
    sheet = draw.hitArea(draw.rect(parent, draw.WINDOW.border, 0, 0, screenW, screenH))
    draw.set(sheet, "alpha", shade or 0)
    draw.on(sheet, "ONCLICK", p.close)
    layer, open = draw.new(ui.Layer, parent), open + 1
    rim = draw.hitArea(draw.rect(layer, palette[edge], 0, 0, 0, 0))
    local rimW = draw.px(layer, 1)
    fill = draw.rect(layer, palette[face], rimW, rimW, 0, 0)
    return layer, rim
  end

  -- Sizes the open popup to w by h and opens it from anchor, as popup.place takes it, or in the middle of parent
  -- for nil. Returns its top left on parent.
  function p.place(anchor, w, h)
    anchor = anchor or { x = (screenW - w) // 2, y = (screenH - h) // 2 }
    local x, y = popup.place(anchor, w, h, screenW, screenH)
    draw.pos(layer, x, y)
    draw.size(layer, w, h)
    draw.size(rim, w, h)
    local rims = draw.px(layer, 2)
    draw.size(fill, w - rims, h - rims)
    return x, y
  end

  return p
end

return popup
