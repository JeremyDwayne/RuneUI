-- The keys the HUD follows: Shift, which shows its tooltips while held, and the last key pressed, which lights the
-- cooldown tile bound to it.
local adapter = require("src/game/adapter")
local controls = require("src/ui/controls")
local keypress = require("src/hud/keypress")

local keys = {}

-- Follows the keys. shift(held) runs as Shift goes down and up. Returns a function to run each logic tick with the
-- seconds since the last, giving the key held or just tapped as a keybind is written, or nil, as for one typed into
-- chat, one of RuneUI's text fields or a game window that takes the keyboard.
function keys.follow(shift)
  local presses = keypress.tracker(function()
    return adapter.typedLength() + controls.edits()
  end)
  Event.KeyDown.Subscribe("keys", function(e)
    if not e.isRepeat and not adapter.keysTaken() then
      presses.down(e.gameKey)
    end
    if e.gameKey == GameKey.SHIFT then
      shift(true)
    end
  end)
  Event.KeyUp.Subscribe("keys", function(e)
    presses.up(e.gameKey)
    if e.gameKey == GameKey.SHIFT then
      shift(false)
    end
  end)
  -- A key let go in another window sends no KeyUp here.
  Event.WindowFocusChanged.Subscribe("keys", function(e)
    if not e.hasFocus then
      presses.release()
      shift(false)
    end
  end)
  return function(seconds)
    presses.step(seconds)
    return presses.shown()
  end
end

return keys
