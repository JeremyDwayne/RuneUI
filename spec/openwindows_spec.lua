require("spec/support/fake_ui")
local interfaces = require("src/game/interfaces")
local openwindows = require("src/game/openwindows")
local windowskin = require("src/game/windowskin")

describe("openwindows", function()
  local windows, combined = windowskin.windows, interfaces.combined
  after_each(function()
    windowskin.windows, interfaces.combined = windows, combined
  end)

  it("gives the boxes of the windows that stay open, from the bottom middle of the game window", function()
    local open = {
      { name = "CHAT_WINDOW", tabs = 1, window = { x = 0, y = 815 } },
      { name = "ACTION_WINDOW", fades = true, window = { x = 696, y = 966 } },
      { name = "MINIMAP_WINDOW", window = { x = 1660, y = 0 } },
      -- A menu, a window that is there with nothing in it, and one the client gives no size.
      { name = "PARENT_WINDOW", tabs = 1, menu = true, window = { x = 500, y = 200 } },
      { name = "XP_POPUP_WINDOW", window = { x = 900, y = 100 } },
      { name = "STATS_WINDOW", tabs = 1, window = { x = 1500, y = 600, w = 0 } },
    }
    windowskin.windows = function()
      return { open = open, closed = {} }
    end
    interfaces.combined = function(at)
      return { visibleGlobal = true, xyGlobal = at, width = at.w or 200, height = 100 }
    end
    assert.are.same({
      { x = -960, y = -265, w = 200, h = 100 },
      { x = -264, y = -114, w = 200, h = 100 },
      { x = 700, y = -1080, w = 200, h = 100 },
    }, openwindows.boxes(1080, 1920))
    assert.are.same({}, openwindows.boxes(nil, nil))
  end)
end)
