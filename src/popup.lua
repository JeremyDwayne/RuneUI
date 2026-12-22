-- Where a popup opens: beside what it belongs to and inside the game window.
local popup = {}

-- The top left of a w by h box that opens at at and stays inside a screenW by screenH screen. at is a point, { x, y },
-- or a box, { x, y, h }, which it opens under, or over when there is only room there.
function popup.place(at, w, h, screenW, screenH)
  local y = at.y + (at.h or 0)
  if at.h ~= nil and y + h > screenH and at.y >= h then
    y = at.y - h
  end
  return clamp(at.x, 0, math.max(0, screenW - w)), clamp(y, 0, math.max(0, screenH - h))
end

return popup
