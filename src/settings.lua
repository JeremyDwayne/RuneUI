-- Everything RuneUI saves, loaded as one table: the HUD layout from src/savedlayout, cooldown groups and
-- learned abilities from src/savedgroups, the appearance and adrenaline markers from src/savedappearance, buff
-- and debuff rows, tracking and order from src/savedauras, party tiers and grid from src/savedparty, window
-- opacities from src/savedwindows and hidden NPC names from src/savednpcs, each read from the src/profiles profile
-- in use. Switching profile reloads every part into the same table, so its holders see the new profile at once.
-- Pure: reads and writes go through a store with get(key), set(key, table) and delete(key), so specs use a fake.
local profiles = require("src/profiles")
local savedappearance = require("src/savedappearance")
local savedauras = require("src/savedauras")
local savedgroups = require("src/savedgroups")
local savedlayout = require("src/savedlayout")
local savednpcs = require("src/savednpcs")
local savedparty = require("src/savedparty")
local savedupgrade = require("src/savedupgrade")
local savedwindows = require("src/savedwindows")

local settings = {}

-- Loads saved settings from store, dropping unknown keys and malformed values. windowHeight and windowWidth,
-- the game window's size in UI units, place the default HUD; specs leave them out. Returns every part's
-- functions in one table, with the profile functions below.
function settings.load(store, windowHeight, windowWidth)
  local list = profiles.load(store)
  local s = {}

  -- Loads every part from the profile in use into s, upgrading the profile first.
  local function loadParts()
    local scoped = list.store(list.active())
    savedupgrade.run(scoped)
    local parts = {
      savedlayout.load(scoped, windowHeight, windowWidth),
      savedgroups.load(scoped),
      savedappearance.load(scoped),
      savedauras.load(scoped),
      savedparty.load(scoped),
      savedwindows.load(scoped),
      savednpcs.load(scoped),
    }
    local seen = {}
    for _, part in ipairs(parts) do
      for name, fn in pairs(part) do
        assert(seen[name] == nil, "two saved parts define " .. name)
        seen[name] = true
        s[name] = fn
      end
    end
  end
  loadParts()

  -- Puts every setting of the profile in use back to its default: the appearance, positions, cooldown groups,
  -- buff and debuff choices, party layout, window opacities and hidden NPC names. The names learned for abilities
  -- stay.
  function s.resetDefaults()
    s.resetAppearance()
    s.resetPositions()
    s.resetGroups()
    s.resetAuras()
    s.resetPartyLayout()
    s.resetWindowOpacities()
    s.showNpcs()
  end

  -- The src/profiles list, for reading profiles, renaming one and exporting one.
  function s.profiles()
    return list
  end

  -- Puts profile id in use and loads its settings. Every holder of a part's table, such as the HUD's Keep up
  -- list, takes the new one after this.
  function s.useProfile(id)
    list.use(id)
    loadParts()
  end

  -- Adds a profile starting as a copy of the one in use and puts it in use.
  function s.newProfile()
    s.useProfile(list.copy(list.active()))
  end

  -- Deletes profile id, loading Default when id was in use. Returns whether it was deleted.
  function s.deleteProfile(id)
    local inUse = id == list.active()
    local deleted = list.delete(id)
    if deleted and inUse then
      loadParts()
    end
    return deleted
  end

  -- Adds the profile a src/profilestring string holds, named name or the string's own name, and puts it in use.
  -- Returns its id, or nil and the reason.
  function s.importProfile(text, name)
    local id, reason = list.import(text, name)
    if id ~= nil then
      s.useProfile(id)
    end
    return id, reason
  end

  -- Sets the character playing by its display name and puts the profile it last used in use. Returns whether
  -- that changed the profile.
  function s.setCharacter(name)
    local id = list.setCharacter(name)
    if id == list.active() then
      return false
    end
    s.useProfile(id)
    return true
  end

  return s
end

return settings
