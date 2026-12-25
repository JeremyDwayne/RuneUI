-- Loaded before the fake, whose id table holds fewer kinds of names than the game interfaces need.
require("src/game/interfaces")
local fake = require("spec/support/fake_ui")
local keypress = require("src/hud/keypress")
local keys = require("src/hud/keys")

-- A tracker over a chat line of chat.length characters, whose down(...) also runs the moment a press waits to show.
local function tracker()
  local chat = { length = 0 }
  local press = keypress.tracker(function()
    chat.reads = (chat.reads or 0) + 1
    return chat.length
  end)
  local function down(key)
    press.down(key)
    press.step(keypress.DELAY)
  end
  return press, down, chat
end

describe("keypress.tracker", function()
  it("names a key with the modifiers held as an action bar label does, and skips keys no label names", function()
    local press, down = tracker()
    local labels = {}
    for _, modifier in ipairs({ "CONTROL", "ALT", "SHIFT" }) do
      down(GameKey[modifier])
      assert.is_nil(press.shown())
      -- Two taps under one held modifier.
      for _, key in ipairs({ GameKey.F5, GameKey.E }) do
        down(key)
        labels[#labels + 1] = press.shown()
        press.up(key)
      end
      press.up(GameKey[modifier])
      press.step(1)
    end
    for _, key in ipairs({ GameKey.Q, GameKey.PAGE_DOWN, GameKey.HOME }) do
      down(key)
      labels[#labels + 1] = press.shown()
    end
    assert.are.same({ "c-F5", "c-E", "a-F5", "a-E", "s-F5", "s-E", "Q", "PgDn", "Hm" }, labels)
  end)

  it("forgets a modifier whose KeyUp went to another window", function()
    local press, down = tracker()
    press.down(GameKey.ALT)
    press.release()
    down(GameKey.F5)
    assert.are.equal("F5", press.shown())
  end)

  it("shows a held key until it is let go, and a tap for a moment", function()
    local press = tracker()
    press.down(GameKey.Q)
    press.step(1)
    assert.are.equal("Q", press.shown())
    press.up(GameKey.E)
    press.up(GameKey.Q)
    press.step(0.02)
    assert.is_nil(press.shown())
    press.down(GameKey.Q)
    press.up(GameKey.Q)
    press.step(keypress.SHOWN / 2)
    assert.are.equal("Q", press.shown())
    press.step(keypress.SHOWN / 2)
    assert.is_nil(press.shown())
    press.down(GameKey.Q)
    press.release()
    press.step(1)
    assert.is_nil(press.shown())
  end)

  it("shows no key typed into a chat line, and reads the line only just after a press", function()
    local press, _, chat = tracker()
    press.down(GameKey.Q)
    assert.is_nil(press.shown())
    chat.length = 1
    press.step(keypress.DELAY)
    assert.is_nil(press.shown())
    press.up(GameKey.Q)
    -- F5 leaves the line as it was, and Esc empties it, after which Q casts again.
    press.down(GameKey.F5)
    press.step(1)
    assert.are.equal("F5", press.shown())
    press.up(GameKey.F5)
    press.step(1)
    press.down(GameKey.ESCAPE)
    chat.length = 0
    press.step(1)
    press.down(GameKey.Q)
    press.step(1)
    assert.are.equal("Q", press.shown())
    chat.reads = 0
    press.step(1)
    assert.are.equal(0, chat.reads)
  end)

  it("gives the chat line longer to take a key after Enter and after a typed one, as in a slow frame", function()
    local press, _, chat = tracker()
    -- What shows over the four logic ticks before the line takes key, and after them.
    local function typing(key)
      press.down(key)
      local seen = nil
      for _ = 1, 4 do
        press.step(0.02)
        seen = seen or press.shown()
      end
      chat.length = chat.length + 1
      press.step(0.02)
      press.up(key)
      return seen or press.shown()
    end
    press.down(GameKey.ENTER)
    press.step(1)
    assert.are.same({}, { typing(GameKey.H), typing(GameKey.E) })
    -- The line stays as it is once the player has left it, and the keys light as before.
    press.down(GameKey.Q)
    press.step(keypress.DELAY)
    assert.is_nil(press.shown())
    press.step(0.06)
    assert.are.equal("Q", press.shown())
    press.up(GameKey.Q)
    press.down(GameKey.E)
    press.step(keypress.DELAY)
    assert.are.equal("E", press.shown())
  end)

  it("holds back the first key after a message and none of those that follow it fast", function()
    local press = tracker()
    press.down(GameKey.ENTER)
    local lit = {}
    for i, key in ipairs({ GameKey.Q, GameKey.E, GameKey.F5 }) do
      press.down(key)
      press.up(key)
      press.step(0.07)
      lit[i] = press.shown() or false
    end
    assert.are.same({ false, "E", "F5" }, lit)
  end)

  it("still waits for a letter typed after an Enter that came just after an ability's key", function()
    local press, _, chat = tracker()
    press.down(GameKey.Q)
    press.up(GameKey.Q)
    press.step(0.09)
    press.down(GameKey.ENTER)
    press.step(0.5)
    press.down(GameKey.E)
    press.step(0.08)
    assert.is_nil(press.shown())
    chat.length = 1
    press.step(0.02)
    press.step(1)
    assert.is_nil(press.shown())
  end)
end)

describe("keys.follow", function()
  it("lights no key while a game window takes the keyboard, and every key otherwise", function()
    fake.reset()
    _G.var = { VarPlayer = {}, VarClient = {} }
    local pressed = keys.follow(function() end)
    -- What a press shows with the game's keyboard manager reading systems, nil when the client has no such var.
    local function lit(systems)
      _G.var.VarClient.KEYBOARD_MANAGER_SECONDARY_SYSTEMS_1 = systems and { value = systems }
      fake.fire("KeyDown", { gameKey = GameKey._1 })
      local label = pressed(1)
      fake.fire("KeyUp", { gameKey = GameKey._1 })
      pressed(1)
      return label or "none"
    end
    -- A number prompt reads 3604498 and a message box 12.
    assert.are.same({ "1", "none", "none", "1", "1" }, { lit(0), lit(3604498), lit(12), lit(0), lit(nil) })
  end)
end)
