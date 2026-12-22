-- A popup that opens beside what it belongs to, inside the game window, and closes on a click anywhere else.
local draw = require("src/ui/draw")

local popup = {}

-- The top left of a w by h box that opens at at and stays inside a screenW by screenH screen. at is a point, { x, y
-- }, or a box, { x, y, h }, which it opens under, or over when there is only room there.
function popup.place(at, w, h, screenW, screenH)
  local y = at.y + (at.h or 0)
  if at.h ~= nil and y + h > screenH and at.y >= h then
    y = at.y - h
  end
  return clamp(at.x, 0, math.max(0, screenW - w)), clamp(y, 0, math.max(0, screenH - h))
end

-- A popup on parent, a layer that spans the window, in face with an edge of edge. It is built as it opens and
-- destroyed as it closes, so it holds nothing while closed. closed, optional, runs as it closes.
function popup.create(parent, face, edge, closed)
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
    layer:Destroy()
    sheet:Destroy()
    layer = nil
    if closed ~= nil then
      closed()
    end
  end

  -- Builds an empty popup, for place to show. Returns its layer, and the hit area that fills it and stops a click
  -- between its parts from closing it.
  function p.open()
    p.close()
    screenW, screenH = tonumber(parent.width) or 0, tonumber(parent.height) or 0
    -- A clear sheet over the window, under the popup, takes the click that closes it.
    sheet = draw.hitArea(draw.rect(parent, face, 0, 0, screenW, screenH))
    draw.set(sheet, "alpha", 0)
    draw.on(sheet, "ONCLICK", p.close)
    layer = draw.new(ui.Layer, parent)
    rim = draw.hitArea(draw.rect(layer, edge, 0, 0, 0, 0))
    fill = draw.rect(layer, face, 1, 1, 0, 0)
    return layer, rim
  end

  -- Sizes the open popup to w by h and puts it at at, as popup.place does.
  function p.place(at, w, h)
    draw.pos(layer, popup.place(at, w, h, screenW, screenH))
    draw.size(layer, w, h)
    draw.size(rim, w, h)
    draw.size(fill, w - 2, h - 2)
  end

  return p
end

return popup
