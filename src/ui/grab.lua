-- Drags that go on with the cursor anywhere in the game window. The client lets go of a press as the cursor leaves
-- the pressed component, or the layer it is in, so a hit area straight on a root layer covers that layer while it is
-- held. grab.hold makes a hit area do that, and grab.over does it for a handle inside another layer.
local draw = require("src/ui/draw")

local grab = {}

local set = draw.set

-- Makes area, a hit area, hold a press. handlers: press(x, y) as one begins there on area, returning false to refuse
-- it; move(dx, dy), how far the cursor is from where it began; release() as it ends; cancel() as hold.cancel ends it;
-- and lost(), optional, whether to cancel it, as when a right click opened the game's menu and no release will come.
function grab.hold(area, handlers)
  local hold = {}
  local at = {}
  -- The cursor as the press began, { x, y }, with where it was last seen.
  local press = nil

  local function place()
    draw.place(area, at.x, at.y, at.anchorX, at.anchorY)
    draw.size(area, at.w, at.h)
  end

  -- Puts area at x, y sized w by h, once a press under way ends.
  function hold.rest(x, y, w, h, anchorX, anchorY)
    at.x, at.y, at.w, at.h, at.anchorX, at.anchorY = x, y, w, h, anchorX or 0, anchorY or 0
    if press == nil then
      place()
    end
  end

  function hold.held()
    return press ~= nil
  end

  -- Moves a held press with the cursor. Run every frame, it returns before reading the mouse unless one is held.
  function hold.follow()
    if press == nil then
      return
    end
    if handlers.lost ~= nil and handlers.lost() then
      hold.cancel()
      return
    end
    local mx, my = draw.cursor()
    if mx == nil or (mx == press.lastX and my == press.lastY) then
      return
    end
    press.lastX, press.lastY = mx, my
    handlers.move(mx - press.x, my - press.y)
  end

  -- Ends a press, returning whether one was held.
  function hold.cancel()
    if press == nil then
      return false
    end
    press = nil
    place()
    handlers.cancel()
    return true
  end

  draw.on(area, "ONCLICK", function(_, x, y)
    draw.pressAt(area, x)
    local mx, my = draw.cursor()
    if mx == nil or handlers.press(x, y) == false then
      return
    end
    press = { x = mx, y = my }
    local screen = draw.screen(area)
    draw.place(area, 0, 0, 0, 0)
    draw.size(area, tonumber(screen.width) or 0, tonumber(screen.height) or 0)
  end)
  -- The client also sends a release to an area under the pressed one as the cursor leaves it.
  draw.on(area, "ONRELEASE", function()
    if press ~= nil then
      press = nil
      place()
      handlers.release()
    end
  end)

  return hold
end

-- Holds a press on handle, a w by h hit area inside another layer. area, a rect straight on the screen layer, turns
-- clear and goes over handle as the mouse reaches it, to take the press in its place. handlers are grab.hold's with
-- hover(over), optional, run as the mouse reaches handle and as it leaves. Returns the hold, with the functions
-- below.
function grab.over(handle, area, w, h, handlers)
  local over = nil
  local shown = false

  local function show(on)
    shown = on
    set(area, "hidden", not on)
    -- A window raised since area was built sits over it, so each show raises it again.
    if on then
      area:MoveToFront()
    end
  end

  local function hover(on)
    show(on)
    if handlers.hover ~= nil then
      handlers.hover(on)
    end
  end

  -- Runs handler as a press ends. Unless that dropped area, it goes back over handle while the cursor is still on it,
  -- and away otherwise.
  local function ending(handler)
    return function()
      handler()
      if not shown then
        return
      end
      local at = handle.xyGlobal
      local mx, my = draw.cursor()
      if at ~= nil and mx ~= nil and mx >= at.x and mx < at.x + w and my >= at.y and my < at.y + h then
        over.rest(at.x, at.y, w, h)
      else
        hover(false)
      end
    end
  end

  draw.hitArea(area)
  set(area, "alpha", 0)
  show(false)
  over = grab.hold(area, {
    press = handlers.press,
    move = handlers.move,
    release = ending(handlers.release),
    cancel = ending(handlers.cancel),
    lost = handlers.lost,
  })

  draw.on(handle, "ONMOUSEOVER", function()
    local at = handle.xyGlobal
    if over.held() or at == nil then
      return
    end
    over.rest(at.x, at.y, w, h)
    hover(true)
  end)
  draw.on(area, "ONMOUSELEAVE", function()
    if not over.held() then
      hover(false)
    end
  end)

  -- Takes handle's new size.
  function over.size(width, height)
    w, h = width, height
  end

  -- Puts area away without running a handler, as when handle hides or moves.
  function over.drop()
    show(false)
  end

  function over.destroy()
    area:Destroy()
  end

  return over
end

return grab
