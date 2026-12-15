-- Tracks the key the player last pressed, written as the game's action bars write a keybind, such as "Q", "F5" or
-- "c-E", so the cooldown tile bound to it can light up. Pure: main.lua feeds it key events and time.
local keypress = {}

-- Seconds a press shows at least, so a quick tap is seen.
keypress.SHOWN = 0.15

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

-- Returns a tracker. down(gameKey, modifiers) and up(gameKey) take the key events, release() drops a key whose
-- KeyUp went to another window, and step(seconds) runs each logic tick. shown() is the label of the key held, or
-- tapped less than SHOWN seconds ago, or nil.
function keypress.tracker()
  local key, label = nil, nil
  local held = false
  local age = 0
  local tracker = {}

  function tracker.down(gameKey, modifiers)
    local name = NAMES[gameKey]
    if name == nil or (held and gameKey == key) then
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
    if label == nil then
      return
    end
    age = age + seconds
    if not held and age >= keypress.SHOWN then
      key, label = nil, nil
    end
  end

  function tracker.shown()
    return label
  end

  return tracker
end

return keypress
