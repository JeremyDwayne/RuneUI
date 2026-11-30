-- Everything RuneUI saves, loaded as one table: the HUD layout from src/savedlayout, cooldown groups and
-- learned abilities from src/savedgroups, the appearance and adrenaline markers from src/savedappearance, aura
-- rows, tracking and order from src/savedauras, party roles and tiers from src/savedparty, and window opacities
-- from src/savedwindows. Pure: reads and writes go through a store with get(key) and set(key, table), so specs
-- use a fake.
local savedappearance = require("src/savedappearance")
local savedauras = require("src/savedauras")
local savedgroups = require("src/savedgroups")
local savedlayout = require("src/savedlayout")
local savedparty = require("src/savedparty")
local savedwindows = require("src/savedwindows")

local settings = {}

-- Loads saved settings from store, dropping unknown keys and malformed values. windowHeight and windowWidth,
-- the game window's size in UI units, place the default HUD; specs leave them out. Returns every part's
-- functions in one table.
function settings.load(store, windowHeight, windowWidth)
  local s = {}
  local parts = {
    savedlayout.load(store, windowHeight, windowWidth),
    savedgroups.load(store),
    savedappearance.load(store),
    savedauras.load(store),
    savedparty.load(store),
    savedwindows.load(store),
  }
  for _, part in ipairs(parts) do
    for name, fn in pairs(part) do
      assert(s[name] == nil, "two saved parts define " .. name)
      s[name] = fn
    end
  end
  -- Puts every setting back to its default: the appearance, positions, cooldown groups, aura choices, party
  -- layout and window opacities. Party tags, role presets and the names learned for abilities stay.
  function s.resetDefaults()
    s.resetAppearance()
    s.resetPositions()
    s.resetGroups()
    s.resetAuras()
    s.resetPartyLayout()
    s.resetWindowOpacities()
  end

  return s
end

return settings
