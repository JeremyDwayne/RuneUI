-- Dragging the icons of a bar, or the entries of a list. A press becomes a drag once the cursor has gone a few pixels,
-- and src/ui/grab holds it wherever in the game window the cursor goes.
local grab = require("src/ui/grab")

local dragdrop = {}

-- Pixels the cursor must travel after a press before it counts as a drag.
local START = 3

-- Drags of src/ui/grab handles on layer. handlers, where x and y are the cursor on layer: move(handle, x, y), from when
-- a press becomes a drag; drop(handle) as that is let go; finish(handle) after any press ends; and, each optional,
-- press(handle, x, y), click(handle) for a press let go before it became a drag, and grab.over's hover(handle). Returns
-- what grab.over does, with dragging(), whether a drag is under way.
function dragdrop.create(layer, handlers)
  -- The press held, or nil: { handle, x, y, moved }, with where it began and whether it became a drag.
  local press = nil

  local function finish(handler)
    local handle = press.handle
    press = nil
    if handler ~= nil then
      handler(handle)
    end
    handlers.finish(handle)
  end

  local drags = grab.over(layer, {
    press = function(handle, x, y)
      press = { handle = handle, x = handle.box.x + x, y = handle.box.y + y, moved = false }
      if handlers.press ~= nil then
        handlers.press(handle, press.x, press.y)
      end
    end,
    move = function(dx, dy)
      press.moved = press.moved or math.abs(dx) + math.abs(dy) > START
      if press.moved then
        handlers.move(press.handle, press.x + dx, press.y + dy)
      end
    end,
    release = function()
      finish(press.moved and handlers.drop or handlers.click)
    end,
    cancel = function()
      finish()
    end,
    hover = handlers.hover,
  })

  function drags.dragging()
    return press ~= nil and press.moved
  end

  return drags
end

return dragdrop
