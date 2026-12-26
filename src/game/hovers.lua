-- Follows the mouse over parts of the game's own interfaces, through hooks of RuneUI's own on each. A part at alpha 0
-- still takes the mouse.
local interfaces = require("src/game/interfaces")

local hovers = {}

-- The name RuneUI's hooks on game components go by.
local HOOK_NAME = "runeui"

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

-- Notes in spot, a table the caller keeps for one interface, where the mouse rests while it is on any of hovered, a set
-- of statics of interfaceID, for hovers.resting. Runs each rendered frame, and takes the same place on two of them as
-- rest, as the mouse can be off a part a frame before the client says so.
function hovers.track(interfaceID, hovered, spot)
  for staticID in pairs(hovered) do
    if interfaces.read(interfaces.component(interfaceID, staticID), "isMouseOver") == true then
      local x, y = Mouse.GetX(), Mouse.GetY()
      if x == spot.seenX and y == spot.seenY then
        spot.restX, spot.restY = x, y
      end
      spot.seenX, spot.seenY = x, y
      return
    end
  end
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

-- Drops from hovered, a set of statics of interfaceID, each that closed, and each that the mouse left without an
-- ONMOUSELEAVE unless it rests at spot, when one is given. Reads only the statics in it.
function hovers.dropLeft(interfaceID, hovered, spot)
  local still = spot ~= nil and hovers.resting(spot)
  for staticID in pairs(hovered) do
    local over = interfaces.read(interfaces.component(interfaceID, staticID), "isMouseOver")
    if over == nil or (over == false and not still) then
      hovered[staticID] = nil
    end
  end
end

return hovers
