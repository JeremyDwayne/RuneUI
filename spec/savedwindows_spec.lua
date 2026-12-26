local fakeStore = require("spec/support/fake_store")
local savedwindows = require("src/settings/savedwindows")

-- A window's style with changes made to one that follows all windows.
local function following(changes)
  local own = {
    windowFrameColour = "hud",
    windowFrameBrightness = "hud",
    windowBackgroundColour = "hud",
    windowBackgroundBrightness = "hud",
    windowOpacity = "hud",
  }
  for field, value in pairs(changes) do
    own[field] = value
  end
  return own
end

describe("savedwindows", function()
  it(
    "reads each window's own style, dropping unknown windows and held frames, and following all for the rest",
    function()
      local s = savedwindows.load(fakeStore({
        windows = {
          CHAT_WINDOW = { windowOpacity = 40, windowFrameColour = "blue", restyleWindows = false },
          INVENTORY_WINDOW = { windowOpacity = 42, windowBackgroundColour = "nope" },
          ACTION_WINDOW = { windowOpacity = 50 },
          GROUP_LIST_WINDOW = { windowOpacity = 50 },
          NOPE = { windowOpacity = 10 },
        },
      }))
      assert.are.same({
        CHAT_WINDOW = following({ windowOpacity = 40, windowFrameColour = "blue" }),
        INVENTORY_WINDOW = following({}),
        ACTION_WINDOW = following({ windowOpacity = 50 }),
      }, s.windowStyles())
    end
  )

  it("saves only what a window sets for itself, and keeps one that sets nothing until it is removed", function()
    local store = fakeStore()
    local s = savedwindows.load(store)
    s.addWindow("CHAT_WINDOW")
    s.addWindow("GROUP_LIST_WINDOW")
    assert.are.same({ CHAT_WINDOW = {} }, store.data.windows)
    assert.is_true(s.setWindowStyle("CHAT_WINDOW", "windowOpacity", 40))
    assert.is_false(s.setWindowStyle("CHAT_WINDOW", "windowOpacity", 42))
    assert.is_true(s.setWindowStyle("CHAT_WINDOW", "windowFrameColour", 0x123456, true))
    assert.are.same({ CHAT_WINDOW = { windowOpacity = 40 } }, store.data.windows)
    assert.are.equal(0x123456, s.windowStyles().CHAT_WINDOW.windowFrameColour)
    s.setWindowStyle("CHAT_WINDOW", "windowFrameColour", 0x123456)
    s.setWindowStyle("CHAT_WINDOW", "windowOpacity", "hud")
    local own = following({ windowFrameColour = 0x123456 })
    assert.are.same({ CHAT_WINDOW = own }, savedwindows.load(store).windowStyles())
    s.removeWindow("CHAT_WINDOW")
    assert.are.same({}, savedwindows.load(store).windowStyles())
  end)
end)
