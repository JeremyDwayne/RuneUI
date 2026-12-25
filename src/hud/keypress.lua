-- Tracks the key the player last pressed, written as the game's action bars write a keybind, such as "Q", "F5" or
-- "c-E", so the cooldown tile bound to it can light up. Pure: src/hud/keys feeds it key events and time.
local keypress = {}

-- Seconds a press waits before it shows, for a text field to take a typed key, and seconds after the press until a
-- key let go stops showing, so a quick tap is seen.
keypress.DELAY = 0.04
keypress.SHOWN = 0.2
-- Seconds after a press in which a change to typedLength means the key was typed. While the player is likely typing, a
-- press waits as long before it shows.
local TYPING = 0.1

-- The label of each key a keybind can use, by GameKey.
local NAMES = {}
local function named(key, label)
  if GameKey[key] ~= nil then
    NAMES[GameKey[key]] = label
  end
end
for letter in ("ABCDEFGHIJKLMNOPQRSTUVWXYZ"):gmatch(".") do
  named(letter, letter)
end
for digit = 0, 9 do
  named("_" .. digit, tostring(digit))
end
for n = 1, 12 do
  named("F" .. n, "F" .. n)
end
for key, label in pairs({
  MINUS = "-",
  EQUALS = "=",
  LEFT_BRACKET = "[",
  RIGHT_BRACKET = "]",
  SEMICOLON = ";",
  APOSTROPHE = "'",
  HASH = "#",
  COMMA = ",",
  FULLSTOP = ".",
  SLASH = "/",
  BACKSLASH = "\\",
  HOME = "Hm",
  PAGE_UP = "PgUp",
  PAGE_DOWN = "PgDn",
}) do
  named(key, label)
end

-- Each modifier's GameKey name and the prefix it gives a keybind.
local MODIFIERS = { { "CONTROL", "c-" }, { "ALT", "a-" }, { "SHIFT", "s-" } }

-- Returns a tracker. typedLength() is a number that a typed key changes. down(gameKey) and up(gameKey) take the key
-- events but no repeats, and a modifier counts while its own key is held, since the bits in an event's modifiers
-- swap Ctrl and Alt. release() drops the keys whose KeyUp went to another window, and step(seconds) runs each logic
-- tick, reading typedLength only just after a press. shown() is the label of the key held or just tapped, or nil,
-- as for a key typed into a text field.
function keypress.tracker(typedLength)
  local key, label = nil, nil
  local held = false
  -- Every key down, by GameKey.
  local keysDown = {}
  local age = 0
  local length = typedLength()
  -- Whether a press is likely typed too, as after one that was and after Enter, which opens the chat line, and how long
  -- typedLength has stayed the same since the first press after that, nil before one.
  local typing, unchanged = false, nil
  -- Seconds left to watch typedLength after the last press.
  local watching = 0
  local tracker = {}

  function tracker.down(gameKey)
    if held and gameKey == key then
      return
    end
    watching = TYPING
    keysDown[gameKey] = true
    if gameKey == GameKey.ENTER then
      typing, unchanged = true, nil
    end
    local name = NAMES[gameKey]
    if name == nil then
      return
    end
    local prefix = ""
    for _, modifier in ipairs(MODIFIERS) do
      if keysDown[GameKey[modifier[1]]] then
        prefix = prefix .. modifier[2]
      end
    end
    key, label, held, age = gameKey, prefix .. name, true, 0
    unchanged = unchanged or 0
  end

  function tracker.up(gameKey)
    keysDown[gameKey] = nil
    if gameKey == key then
      held = false
    end
  end

  function tracker.release()
    held = false
    keysDown = {}
  end

  function tracker.step(seconds)
    if watching > 0 then
      watching = watching - seconds
      local now = typedLength()
      if now ~= length then
        length, label, typing, unchanged = now, nil, true, nil
      end
    end
    if label == nil then
      return
    end
    age = age + seconds
    if typing and unchanged ~= nil then
      unchanged = unchanged + seconds
      typing = unchanged < TYPING
    end
    if not held and age >= keypress.SHOWN then
      label = nil
    end
  end

  function tracker.shown()
    return not typing and age >= keypress.DELAY and label or nil
  end

  return tracker
end

return keypress
