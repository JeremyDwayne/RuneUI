-- Everything RuneUI saves, loaded as one table with every saved part's functions, each part read from the
-- src/settings/profiles profile in use, or the one the guided setup tries. Switching profile reloads them into the same
-- table, so its holders see the new profile at once. Pure: reads and writes go through a store with get(key),
-- set(key, table) and delete(key), so specs use a fake.
local bardefs = require("src/settings/bardefs")
local grows = require("src/lib/grows")
local profiles = require("src/settings/profiles")
local resetmodules = require("src/settings/resetmodules")
local savedammo = require("src/settings/savedammo")
local savedappearance = require("src/settings/savedappearance")
local savedauras = require("src/settings/savedauras")
local savedbars = require("src/settings/savedbars")
local savedgroups = require("src/settings/savedgroups")
local savedlayout = require("src/settings/savedlayout")
local savednpcs = require("src/settings/savednpcs")
local savedparty = require("src/settings/savedparty")
local savedstacks = require("src/settings/savedstacks")
local savedupgrade = require("src/settings/savedupgrade")
local savedwindows = require("src/settings/savedwindows")
local templates = require("src/settings/templates")

local settings = {}

-- The share of a part's change count each load of the parts takes, far above the changes one profile sees.
local LOAD_STEP = 1 << 32

-- Loads saved settings from store, dropping unknown keys and malformed values. windowHeight and windowWidth,
-- the game window's size in UI units, place the default HUD; specs leave them out. Returns every part's
-- functions in one table, with the profile functions below.
function settings.load(store, windowHeight, windowWidth)
  local list = profiles.load(store)
  local s = {}
  local loads = 0
  -- The store of the settings tried in place of the profile in use, or nil.
  local trial = nil

  -- Loads every part from the profile in use, or the one tried, into s, upgrading it first.
  local function loadParts()
    local scoped = trial or list.store(list.active())
    savedupgrade.run(scoped, windowHeight, windowWidth)
    local parts = {
      savedlayout.load(scoped, windowHeight, windowWidth),
      savedgroups.load(scoped),
      savedappearance.load(scoped),
      savedbars.load(scoped),
      savedstacks.load(scoped),
      savedauras.load(scoped),
      savedparty.load(scoped),
      savedwindows.load(scoped),
      savednpcs.load(scoped),
      savedammo.load(scoped),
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

  -- Whether name is an added bar or custom buff group no longer in use.
  local function gone(name)
    if savedgroups.customNumber(name) ~= nil then
      return s.group(name) == nil
    end
    return savedauras.groupNumber(name) ~= nil and s.buffGroup(name) == nil
  end

  -- Hands what is anchored to an added bar or custom buff group no longer in use to that one's own anchor.
  local function pruneAnchors()
    local targets = {}
    for name, anchor in pairs(s.anchors()) do
      if not gone(name) and gone(anchor.target) then
        targets[#targets + 1] = anchor.target
      end
    end
    for _, target in ipairs(targets) do
      s.removeElement(target)
    end
    if #targets > 0 then
      pruneAnchors()
    end
  end

  -- Loads every part, then settles anchors and the bars' names between them.
  local function reload()
    loadParts()
    pruneAnchors()
    -- Each part's change count starts again from 0 as it loads, so each load adds its own share on top, and a
    -- holder that compares a count, such as the HUD's look, never takes a reloaded part for the one it drew.
    loads = loads + 1
    local base = loads * LOAD_STEP
    for name, fn in pairs(s) do
      if name:match("Version$") then
        s[name] = function()
          return base + fn()
        end
      end
    end
    local positions = s.positions
    -- Every element's position, with the Major bar's rows, which the rest of the HUD hangs from, centred at their own
    -- width until the bar is placed. Columns keep the default place.
    function s.positions()
      local major = s.group("major")
      local rows = not grows.BY_ID[major.grow].column
      return positions(rows and major.perRow * (major.size + major.gap) - major.gap or nil)
    end
    local anchors = s.anchors
    -- Every element's anchor, with the upkeep buffs in the middle while neither the player frame they sit on nor the
    -- cooldown bars beside it are on.
    function s.anchors()
      local look = s.appearance()
      return anchors(not look.playerFrame and not look.cooldownBars)
    end
    local resetPositions = s.resetPositions
    -- Restores the positions and anchors a new profile starts with, around the bars in use, and the stack bars group.
    function s.resetPositions()
      resetPositions()
      templates.place(s, windowWidth)
      s.resetStacks()
      pruneAnchors()
    end
    local setStackAlone = s.setStackAlone
    -- How far down the group's right side a bar taken out starts, clear of those already there.
    local function besideGroup()
      local y = 0
      for name, anchor in pairs(s.anchors()) do
        if s.stackAlone(name) and anchor.target == bardefs.GROUP and anchor.side == "right" then
          y = math.max(y, anchor.offset + s.bars()[name].height + 4)
        end
      end
      return y
    end
    -- Takes stack bar name out of the group, starting at its right, or puts it back, forgetting the place it had.
    function s.setStackAlone(name, out)
      if out == s.stackAlone(name) then
        return
      end
      setStackAlone(name, out)
      if out then
        local at = { target = bardefs.GROUP, side = "right", align = "top", gap = 4, offset = besideGroup() }
        -- It goes beside the group itself, not where the group first was.
        at.follow = true
        s.setAnchor(name, at)
      else
        s.rejoinStacks(name)
      end
    end
    -- Puts every stack bar back in the group.
    function s.regroupStacks()
      for _, name in ipairs(s.stackOrder()) do
        s.setStackAlone(name, false)
      end
    end
    -- A bar or buff group added starts free in the middle of the window, where it is easy to find and move.
    for _, add in ipairs({ "addGroup", "duplicateGroup", "addBuffGroup" }) do
      local make = s[add]
      s[add] = function(from)
        local name = make(from)
        if name ~= nil then
          s.placeAdded(name)
        end
        return name
      end
    end
    local deleteGroup = s.deleteGroup
    -- Deletes an added bar and its place, as src/settings/savedgroups and src/settings/savedlayout do.
    function s.deleteGroup(name)
      if deleteGroup(name) then
        s.removeElement(name)
      end
    end
    local deleteBuffGroup = s.deleteBuffGroup
    -- Deletes a custom buff group and its place, as src/settings/savedauras and src/settings/savedlayout do.
    function s.deleteBuffGroup(name)
      if deleteBuffGroup(name) then
        s.removeElement(name)
      end
    end
  end
  reload()

  -- Puts the settings of the profile in use back to template's, a src/settings/templates entry, and loads them: those
  -- of the src/settings/resetmodules modules in chosen, { [id] = true }, or of every one with none given. What every
  -- profile shares stays: the abilities learned, the recent colours, the buff family members seen and the bars seen.
  -- Every holder of a part's table takes the new one after this, as after useProfile.
  function s.resetDefaults(template, chosen)
    local bars, groups, had = s.groupNames(), s.buffGroupNames(), {}
    local own, made = list.store(list.active()), templates.made(template, windowWidth)
    local look = savedappearance.load(made).appearance()
    for _, module in ipairs(resetmodules.LIST) do
      if chosen == nil or chosen[module.id] then
        if module.look ~= nil then
          s.takeAppearance(look, module.look, module.labels)
        end
        resetmodules.copyKeys(module, made, own)
      end
    end
    reload()
    for _, names in ipairs({ bars, groups }) do
      for _, name in ipairs(names) do
        had[name] = true
        if gone(name) then
          s.removeElement(name)
        end
      end
    end
    for _, name in ipairs(s.groupNames()) do
      if not had[name] then
        s.returnElement(name)
      end
    end
    -- By the sizes the profile now has, which the template's own may not be.
    if chosen == nil or chosen.positions then
      s.resetPositions()
    end
  end

  -- The src/settings/profiles list, for reading profiles, renaming one and exporting one.
  function s.profiles()
    return list
  end

  -- Puts profile id in use and loads its settings. Every holder of a part's table, such as the HUD's Keep up
  -- list, takes the new one after this. A new character stays new with staysNew.
  function s.useProfile(id, staysNew)
    trial = nil
    list.use(id, staysNew)
    reload()
  end

  -- Loads a profile started from template, a src/settings/templates entry, without saving it: it and every change to it
  -- are kept in memory until keepTrial, or dropped by endTrial. Every holder of a part's table takes the new one after
  -- this, as after useProfile.
  function s.tryTemplate(template)
    trial = list.trial()
    templates.write(trial, template, windowWidth)
    reload()
  end

  -- Loads a copy of profile id's settings without putting it in use, until endTrial or useProfile. Changes to it are
  -- not saved.
  function s.tryProfile(id)
    trial = list.trial(id)
    reload()
  end

  -- Whether the settings loaded are only being tried.
  function s.trying()
    return trial ~= nil
  end

  -- Goes back to the profile in use. Returns whether another was being tried.
  function s.endTrial()
    if trial == nil then
      return false
    end
    trial = nil
    reload()
    return true
  end

  -- Saves the template being tried, with the changes made to it, as a profile named name, and puts it in use.
  function s.keepTrial(name)
    s.useProfile(list.keep(trial, name))
  end

  -- Adds a profile and puts it in use: one starting from template, a src/settings/templates entry, named after it, or
  -- with none a copy of the one in use.
  function s.newProfile(template)
    if template == nil then
      s.useProfile(list.copy(list.active()))
      return
    end
    local id = list.add(template.name)
    templates.write(list.store(id), template, windowWidth)
    s.useProfile(id)
  end

  -- Deletes profile id, loading Default when id was in use. Returns whether it was deleted.
  function s.deleteProfile(id)
    local inUse = id == list.active()
    local deleted = list.delete(id)
    if deleted and inUse then
      reload()
    end
    return deleted
  end

  -- Adds the profile a src/settings/profilestring string holds, named name or the string's own name, and puts it in
  -- use. Returns its id, or nil and the reason.
  function s.importProfile(text, name)
    local id, reason = list.import(text, name)
    if id ~= nil then
      s.useProfile(id)
    end
    return id, reason
  end

  -- Sets the character playing by its display name and puts the profile it last used in use. Returns whether
  -- that changed the settings loaded.
  function s.setCharacter(name)
    local id = list.setCharacter(name)
    if id == list.active() then
      return s.endTrial()
    end
    s.useProfile(id, list.isNew())
    return true
  end

  return s
end

return settings
