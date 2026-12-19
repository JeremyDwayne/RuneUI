-- A drag that starts on a component inside a layer and holds with the cursor anywhere in the window. The client
-- lets go of a press as the cursor leaves the pressed component's layer, so a clear hit area on the screen layer
-- is put over the handle as the mouse reaches it, and takes the press in its place, covering the window while it
-- is held.
local draw = require("src/draw")

local grab = {}

local set = draw.set

-- handle is a w by h hit area. handlers: { hover(over), press(), move(dx, dy), release(), cancel(), lost() }:
-- hover runs as the mouse reaches the handle and as it leaves, press as a press begins, move with how far the
-- cursor is from where it began, release as the press ends, and cancel when cancel() ends it. lost, optional,
-- says each frame of a press whether to cancel it, as when a right click opened the game's menu and no release
-- will come. Returns { follow(), cancel(),
-- drop(), destroy() }: follow runs every frame to call move, and returns before reading the mouse unless a press
-- is held; cancel ends a press, returning whether one was held; drop puts the hit area away without a call, as
-- when the handle hides; destroy frees it.
function grab.create(handle, w, h, handlers)
  local screen = draw.screen(handle)
  local far = draw.hitArea(draw.rect(screen, 0, 0, 0, w, h))
  set(far, "alpha", 0)
  set(far, "hidden", true)
  -- The cursor as the press began, { x, y }, with where it was last seen.
  local held = nil

  local function away()
    held = nil
    draw.size(far, w, h)
    set(far, "hidden", true)
  end

  -- Ends a press: the hit area goes back over the handle while the cursor is still on it, and away otherwise.
  local function settle()
    held = nil
    draw.size(far, w, h)
    local at = handle.xyGlobal
    local mx, my = draw.cursor()
    if at ~= nil and mx ~= nil and mx >= at.x and mx < at.x + w and my >= at.y and my < at.y + h then
      draw.pos(far, at.x, at.y)
    else
      set(far, "hidden", true)
      handlers.hover(false)
    end
  end

  draw.on(handle, "ONMOUSEOVER", function()
    local at = handle.xyGlobal
    if held ~= nil or at == nil then
      return
    end
    draw.pos(far, at.x, at.y)
    set(far, "hidden", false)
    -- A window raised since far was built sits over it, so each show raises it again.
    far:MoveToFront()
    handlers.hover(true)
  end)
  draw.on(far, "ONMOUSELEAVE", function()
    if held == nil then
      away()
      handlers.hover(false)
    end
  end)
  draw.on(far, "ONCLICK", function(_, cx)
    draw.pressAt(far, cx)
    local mx, my = draw.cursor()
    if mx == nil then
      return
    end
    held = { x = mx, y = my }
    handlers.press()
    draw.pos(far, 0, 0)
    draw.size(far, tonumber(screen.width) or 0, tonumber(screen.height) or 0)
  end)
  draw.on(far, "ONRELEASE", function()
    if held ~= nil then
      held = nil
      handlers.release()
      settle()
    end
  end)

  local g = {}

  function g.follow()
    if held == nil then
      return
    end
    if handlers.lost ~= nil and handlers.lost() then
      g.cancel()
      return
    end
    local mx, my = draw.cursor()
    if mx == nil or (mx == held.lastX and my == held.lastY) then
      return
    end
    held.lastX, held.lastY = mx, my
    handlers.move(mx - held.x, my - held.y)
  end

  function g.cancel()
    if held == nil then
      return false
    end
    held = nil
    handlers.cancel()
    settle()
    return true
  end

  function g.drop()
    away()
  end

  function g.destroy()
    far:Destroy()
  end

  return g
end

return grab
