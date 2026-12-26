-- Follows the mouse over parts of the game's own interfaces, through hooks of RuneUI's own on each. A part at alpha 0
-- still takes the mouse.
local interfaces = require("src/game/interfaces")

local hovers = {}

-- The name RuneUI's hooks on game components go by.
local HOOK_NAME = "runeui"
-- The rendered frames in a row off every part that count as the mouse having left, as the client can be a few late to
-- say it is back on one.
local OFF_FRAMES = 4

-- Subscribes fn to hook on the game component c, or unsubscribes it when fn is nil or false. A component that cannot
-- be read is skipped.
function hovers.hook(c, hook, fn)
  pcall(function()
    if fn then
      c:Subscribe(ui.Hook[hook], HOOK_NAME, fn)
    else
      c:Unsubscribe(ui.Hook[hook], HOOK_NAME)
    end
  end)
end

-- Runs fn(true) as the mouse enters the game component c and fn(false) as it leaves, or stops for no fn. Returns true
-- when the mouse is on c already, which sends no ONMOUSEOVER, and otherwise nil.
function hovers.follow(c, fn)
  hovers.hook(c, "ONMOUSEOVER", fn and function()
    fn(true)
  end)
  hovers.hook(c, "ONMOUSELEAVE", fn and function()
    fn(false)
  end)
  return fn and interfaces.read(c, "isMouseOver") == true or nil
end

-- Follows the mouse on hovered, a set of statics of interfaceID, each rendered frame, and returns whether it has left
-- them all, as the client sends no ONMOUSELEAVE once it has sent one under a still mouse. Takes out a static that
-- closed. Notes where the mouse rests in spot, a table the caller keeps for one interface, for hovers.resting: the
-- same place on two frames, as the mouse can be off a part a frame before the client says so.
function hovers.track(interfaceID, hovered, spot)
  for staticID in pairs(hovered) do
    local over = interfaces.read(interfaces.component(interfaceID, staticID), "isMouseOver")
    if over == true then
      local x, y = Mouse.GetX(), Mouse.GetY()
      if x == spot.seenX and y == spot.seenY then
        spot.restX, spot.restY = x, y
      end
      spot.seenX, spot.seenY, spot.off = x, y, 0
      return false
    elseif over == nil then
      hovered[staticID] = nil
    end
  end
  spot.off = next(hovered) ~= nil and not hovers.resting(spot) and (spot.off or 0) + 1 or 0
  return spot.off >= OFF_FRAMES
end

-- Notes in spot a press on a part, which the mouse is on for certain.
function hovers.pressed(spot)
  spot.restX, spot.restY = Mouse.GetX(), Mouse.GetY()
end

-- Whether the mouse has not moved since it rested where spot says. The client can say it left all the same, as it does
-- after a click, and says it is back once the mouse moves.
function hovers.resting(spot)
  return spot.restX ~= nil and Mouse.GetX() == spot.restX and Mouse.GetY() == spot.restY
end

-- Drops from hovered, a set of statics of interfaceID, each that the mouse left without an ONMOUSELEAVE, or that
-- closed. Reads only the statics in it.
function hovers.dropLeft(interfaceID, hovered)
  for staticID in pairs(hovered) do
    if interfaces.read(interfaces.component(interfaceID, staticID), "isMouseOver") ~= true then
      hovered[staticID] = nil
    end
  end
end

return hovers
