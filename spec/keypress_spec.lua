require("spec/support/fake_ui")
local keypress = require("src/keypress")

-- A tracker over a chat line of chat.length characters, whose down(...) also runs the moment a press waits to show.
local function tracker()
  local chat = { length = 0 }
  local press = keypress.tracker(function()
    chat.reads = (chat.reads or 0) + 1
    return chat.length
  end)
  local function down(key, modifiers)
    press.down(key, modifiers)
    press.step(keypress.DELAY)
  end
  return press, down, chat
end

describe("keypress.tracker", function()
  it("names a key with its modifiers as an action bar label does, and skips keys no label names", function()
    local press, down = tracker()
    down(GameKey.SHIFT, 1)
    assert.is_nil(press.shown())
    press.up(GameKey.SHIFT)
    local labels = {}
    local keys = {
      { GameKey.Q, 0 },
      { GameKey.E, 2 },
      { GameKey.F5, 4 },
      { GameKey.PAGE_DOWN, 0 },
      { GameKey.HOME, 0 },
    }
    for _, e in ipairs(keys) do
      down(e[1], e[2])
      labels[#labels + 1] = press.shown()
    end
    assert.are.same({ "Q", "c-E", "a-F5", "PgDn", "Hm" }, labels)
  end)

  it("takes a held modifier from its own key events when the pressed key's event leaves it out", function()
    local press, down = tracker()
    for _, e in ipairs({ { GameKey.ALT, "a-F5" }, { GameKey.CONTROL, "c-F5" }, { GameKey.SHIFT, "s-F5" } }) do
      press.down(e[1], 0)
      down(GameKey.F5, 0)
      assert.are.equal(e[2], press.shown())
      press.up(GameKey.F5)
      press.up(e[1])
    end
    down(GameKey.F5, 0)
    assert.are.equal("F5", press.shown())
    press.up(GameKey.F5)
    -- A window switch with Alt held loses its KeyUp.
    press.down(GameKey.ALT, 0)
    press.release()
    down(GameKey.F5, 0)
    assert.are.equal("F5", press.shown())
  end)

  it("shows a held key until it is let go, and a tap for a moment", function()
    local press = tracker()
    press.down(GameKey.Q, 0)
    press.step(1)
    assert.are.equal("Q", press.shown())
    press.up(GameKey.E)
    press.up(GameKey.Q)
    press.step(0.02)
    assert.is_nil(press.shown())
    press.down(GameKey.Q, 0)
    press.up(GameKey.Q)
    press.step(keypress.SHOWN / 2)
    assert.are.equal("Q", press.shown())
    press.step(keypress.SHOWN / 2)
    assert.is_nil(press.shown())
    press.down(GameKey.Q, 0)
    press.release()
    press.step(1)
    assert.is_nil(press.shown())
  end)

  it("shows no key typed into a chat line, and reads the line only just after a press", function()
    local press, down, chat = tracker()
    press.down(GameKey.Q, 0)
    assert.is_nil(press.shown())
    chat.length = 1
    press.step(keypress.DELAY)
    assert.is_nil(press.shown())
    press.up(GameKey.Q)
    -- F5 leaves the line as it was, and Esc empties it, after which Q casts again.
    down(GameKey.F5, 0)
    assert.are.equal("F5", press.shown())
    press.up(GameKey.F5)
    press.step(1)
    press.down(GameKey.ESCAPE, 0)
    chat.length = 0
    press.step(1)
    down(GameKey.Q, 0)
    assert.are.equal("Q", press.shown())
    press.step(1)
    chat.reads = 0
    press.step(1)
    assert.are.equal(0, chat.reads)
  end)
end)
