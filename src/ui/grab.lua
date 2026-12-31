-- Drags that go on with the cursor anywhere in the game window. The client lets go of a press as the cursor leaves
-- the pressed component, or the layer it is in, so a hit area straight on a root layer covers that layer while it is
-- held. grab.hold makes a hit area do that, and grab.over does it for handles inside other layers.
--
-- The mouse holds one thing at a time, draw.held. src/options/options moves it with the cursor every frame, whatever
-- part of the plugin it is, and it goes back on Esc, as another mouse button clicks one of the plugin's hit areas, as
-- the game's right click menu opens, and as what holds it goes away.
local draw = require("src/ui/draw")

local grab = {}

local set = draw.set

-- Whether the game's right click menu is open.
local function menuOpen()
  local ok, open = pcall(MiniMenu.IsOpen)
  return ok and open == true
end

-- Moves what is held with the cursor. Run every frame, it returns before any client call with nothing held.
function grab.follow()
  if draw.held ~= nil then
    draw.held.follow()
  end
end

-- Puts back what is held, and returns whether something was.
function grab.cancel()
  return draw.held ~= nil and draw.held.cancel()
end

-- Makes area, a hit area, hold a press. handlers: press(x, y) as one begins there on area, returning false to refuse
-- it; move(dx, dy), how far the cursor is from where it began; release() as it ends; and cancel() as it is put back.
-- Returns { rest(x, y, w, h, anchorX, anchorY), follow(), cancel() }.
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

  -- Moves a held press with the cursor.
  function hold.follow()
    if press == nil then
      return
    end
    -- The client sends no release for a press whose component hid, or for a right click that opened the menu.
    if area.hidden or menuOpen() then
      hold.cancel()
      return
    end
    local mx, my = draw.cursor()
    if mx == nil or (mx == press.lastX and my == press.lastY) then
      return
    end
    press.lastX, press.lastY = mx, my
    handlers.move(draw.px(area, mx - press.x), draw.px(area, my - press.y))
  end

  -- Ends a press, returning whether one was held.
  function hold.cancel()
    if press == nil then
      return false
    end
    press, draw.held = nil, nil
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
    press, draw.held = { x = mx, y = my }, hold
    local w, h = draw.window(area)
    draw.place(area, 0, 0, 0, 0)
    draw.size(area, w or 0, h or 0)
  end)
  -- The client also sends a release to an area under the pressed one as the cursor leaves it.
  draw.on(area, "ONRELEASE", function()
    -- The cursor can have gone on since the last frame.
    hold.follow()
    if press ~= nil then
      press, draw.held = nil, nil
      place()
      handlers.release()
    end
  end)

  return hold
end

-- Holds a press on any of some handles on layer, itself inside another layer. Each handle is { edge, box }, a hit area
-- and where on layer it is, { x, y, w, h }, or nil while it is away. The area returned, straight on the screen layer,
-- is clear and goes over what shows of the handle the mouse reaches, to take the press in its place. A press that comes
-- sooner is held by the edge, as far as layer goes.
--
-- handlers are grab.hold's with three changes: it is press(handle, x, y), release and cancel are optional, and so is
-- hover(handle), run as the mouse reaches a handle, and with nil as it leaves. Returns { area, add(handle),
-- place(handle), cancel(), destroy() }.
function grab.over(layer, handlers)
  local over = { area = draw.hitArea(draw.rect(draw.screen(layer), 0, 0, 0, 0, 0)) }
  draw.scale(over.area, draw.scaleOf(layer))
  -- The hold of each handle's edge, and that of area.
  local near, far = {}, nil
  -- The handle area is over and the one held, each or nil, and how far into the first what shows of it starts.
  local last, pressed = nil, nil
  local cutX, cutY = 0, 0

  -- Where what shows of handle is on the screen, in pixels, or nil.
  local function shownBox(handle)
    local box = handle and handle.box
    if box == nil then
      return nil
    end
    return draw.shownPart(layer, box.x, box.y, box.w, box.h)
  end

  -- Puts area over handle, or away for nil.
  local function cover(handle)
    local x, y, w, h = shownBox(handle)
    last = handle
    set(over.area, "hidden", x == nil)
    if x ~= nil then
      local on = layer.xyGlobal
      cutX, cutY = draw.px(layer, x - on.x) - handle.box.x, draw.px(layer, y - on.y) - handle.box.y
      far.rest(draw.px(layer, x), draw.px(layer, y), draw.px(layer, w), draw.px(layer, h))
      -- A window raised since area was built sits over it.
      over.area:MoveToFront()
    end
    if handlers.hover ~= nil then
      handlers.hover(handle)
    end
  end

  local function isUnderCursor(handle)
    local x, y, w, h = shownBox(handle)
    local mx, my = draw.cursor()
    if x == nil or mx == nil then
      return false
    end
    return mx >= x and mx < x + w and my >= y and my < y + h
  end

  -- What ends a press with handler. Area grew for the press, so it may no longer be over the handle the mouse is on.
  local function ending(handler)
    return function()
      pressed = nil
      if handler ~= nil then
        handler()
      end
      if last ~= nil then
        cover(isUnderCursor(last) and last or nil)
      end
    end
  end

  -- Has hitArea hold a press on what handle() returns, with how far into that hitArea starts.
  local function holdOf(hitArea, handle)
    return grab.hold(hitArea, {
      press = function(x, y)
        local fromX, fromY
        pressed, fromX, fromY = handle()
        if pressed == nil then
          return false
        end
        handlers.press(pressed, fromX + x, fromY + y)
      end,
      move = handlers.move,
      release = ending(handlers.release),
      cancel = ending(handlers.cancel),
    })
  end

  -- Puts back a handle that is held, and puts area away, as when the window of the handles closes.
  function over.cancel()
    if pressed ~= nil then
      grab.cancel()
    end
    if last ~= nil then
      cover(nil)
    end
  end

  -- Puts handle where its box now is, once a press on it ends. One without a box goes away, ending a press on it.
  function over.place(handle)
    if handle.box == nil and handle == pressed then
      grab.cancel()
    end
    -- What a press runs as it ends can give the handle a box again.
    local box = handle.box
    set(handle.edge, "hidden", box == nil)
    if box ~= nil then
      near[handle].rest(box.x, box.y, box.w, box.h)
    end
    if handle == last and pressed == nil then
      cover(box and handle)
    end
  end

  -- Has presses on handle held too.
  function over.add(handle)
    near[handle] = holdOf(handle.edge, function()
      return handle, 0, 0
    end)
    over.place(handle)
    draw.on(handle.edge, "ONMOUSEOVER", function()
      -- A held edge has grown over the others, and meets the mouse again.
      if pressed == nil then
        cover(handle)
      else
        last = handle
      end
    end)
  end

  function over.destroy()
    over.cancel()
    draw.destroy(over.area)
  end

  set(over.area, "alpha", 0)
  set(over.area, "hidden", true)
  far = holdOf(over.area, function()
    return last, cutX, cutY
  end)
  draw.on(over.area, "ONMOUSELEAVE", function()
    -- It may have gone over the next handle already.
    if pressed == nil and last ~= nil and not isUnderCursor(last) then
      cover(nil)
    end
  end)
  return over
end

return grab
