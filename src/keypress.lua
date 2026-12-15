-- Tracks the key the player last pressed, written as the game's action bars write a keybind, such as "Q", "F5" or
-- "c-E", so the cooldown tile bound to it can light up. Pure: main.lua feeds it key events and time.
local keypress = {}

-- Seconds a press waits before it shows, for the chat line to take a typed key, and seconds after the press until a
-- key let go stops showing, so a quick tap is seen.
keypress.DELAY = 0.04
keypress.SHOWN = 0.2
-- Seconds after a press in which a change to the chat line means the key was typed there.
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
}) do
  named(key, label)
end

-- Each ModifierKey bit and the prefix it gives a keybind.
local PREFIXES = { { 2, "c-" }, { 4, "a-" }, { 1, "s-" } }

-- Returns a tracker. typedLength is src/adapter's, which a typed key changes. down(gameKey, modifiers) and
-- up(gameKey) take the key events, release() drops a key whose KeyUp went to another window, and step(seconds) runs
-- each logic tick, reading typedLength only just after a press. shown() is the label of the key held or just tapped,
-- or nil, as for a key typed into chat.
function keypress.tracker(typedLength)
  local key, label = nil, nil
  local held = false
  local age = 0
  local length = typedLength()
  -- Seconds left to watch the chat line after the last press.
  local watching = 0
  local tracker = {}

  function tracker.down(gameKey, modifiers)
    if held and gameKey == key then
      return
    end
    watching = TYPING
    local name = NAMES[gameKey]
    if name == nil then
      return
    end
    local prefix = ""
    for _, modifier in ipairs(PREFIXES) do
      if modifiers & modifier[1] ~= 0 then
        prefix = prefix .. modifier[2]
      end
    end
    key, label, held, age = gameKey, prefix .. name, true, 0
  end

  function tracker.up(gameKey)
    if gameKey == key then
      held = false
    end
  end

  function tracker.release()
    held = false
  end

  function tracker.step(seconds)
    if watching > 0 then
      watching = watching - seconds
      local now = typedLength()
      if now ~= length then
        length, label = now, nil
      end
    end
    if label == nil then
      return
    end
    age = age + seconds
    if not held and age >= keypress.SHOWN then
      label = nil
    end
  end

  function tracker.shown()
    return age >= keypress.DELAY and label or nil
  end

  return tracker
end

return keypress
