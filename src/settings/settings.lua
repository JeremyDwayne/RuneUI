-- Everything RuneUI saves, loaded as one table with every saved part's functions, each part read from the
-- src/settings/profiles profile in use, or the one the guided setup tries. Switching profile reloads them into the same
-- table, so its holders see the new profile at once. Pure: reads and writes go through a store with get(key),
-- set(key, table) and delete(key), so specs use a fake.
local bardefs = require("src/settings/bardefs")
local grows = require("src/lib/grows")
local modules = require("src/data/modules")
local profiles = require("src/settings/profiles")
local resetmodules = require("src/settings/resetmodules")
local savedammo = require("src/settings/savedammo")
local savedappearance = require("src/settings/savedappearance")
local savedbooks = require("src/settings/savedbooks")
local savedbuffrows = require("src/settings/savedbuffrows")
local savedbuffs = require("src/settings/savedbuffs")
local savedcooldownbars = require("src/settings/savedcooldownbars")
local savedknown = require("src/settings/savedknown")
local savedlayout = require("src/settings/savedlayout")
local savedmatches = require("src/settings/savedmatches")
local savednpcs = require("src/settings/savednpcs")
local savedparty = require("src/settings/savedparty")
local savedresourcebars = require("src/settings/savedresourcebars")
local savedscale = require("src/settings/savedscale")
local savedstacks = require("src/settings/savedstacks")
local savedupgrade = require("src/settings/savedupgrade")
local savedwindows = require("src/settings/savedwindows")
local templates = require("src/settings/templates")

local settings = {}

-- The saved parts that nothing in settings.load builds on.
local ALONE = {
  savedknown,
  savedappearance,
  savedresourcebars,
  savedparty,
  savedwindows,
  savednpcs,
  savedbooks,
  savedammo,
  savedmatches,
}

-- How far down the right side of the stack bars group a bar taken out of it starts, clear of those already there. s is
-- what settings.load returns.
local function besideGroup(s)
  local y = 0
  for name, anchor in pairs(s.anchors()) do
    if s.stackAlone(name) and anchor.target == bardefs.GROUP and anchor.side == "right" then
      y = math.max(y, anchor.offset + s.resourceBars()[name].height + 4)
    end
  end
  return y
end

-- Whether name is an added cooldown bar or buff row no longer in use in s, what settings.load returns.
local function gone(s, name)
  if savedcooldownbars.customNumber(name) ~= nil then
    return s.cooldownBar(name) == nil
  end
  return savedbuffrows.rowNumber(name) ~= nil and s.addedBuffRow(name) == nil
end

-- Loads saved settings from store, dropping unknown keys and malformed values. windowHeight and windowWidth,
-- the game window's size in UI units, and openWindows, as src/settings/savedscale takes it, place the default HUD, and
-- specs leave them out. Returns every part's functions in one table, with the profile functions below.
function settings.load(store, windowHeight, windowWidth, openWindows)
  local list = profiles.load(store)
  -- Everything saved, starting with the scales, which every profile shares.
  local s = savedscale.load(store, windowHeight, windowWidth, openWindows)
  local setScale, setWindow = s.setHudScale, s.setWindow
  -- The store of the settings tried in place of the profile in use, or nil.
  local trial = nil

  -- The parts the functions in joined build on, as loaded, and those functions, which take the place of a part's own of
  -- the same name in s because they need another part as well.
  local layout, stacks, cooldownBars, buffs
  local joined = {}

  -- Hands what is anchored to an added cooldown bar or buff row no longer in use to that one's own anchor.
  local function pruneAnchors()
    local targets = {}
    for name, anchor in pairs(layout.anchors()) do
      if not gone(s, name) and gone(s, anchor.target) then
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

  -- Loads every part from the profile in use, or the one tried, into s, upgrading it first, then settles anchors
  -- between them.
  local function reload()
    local scoped = trial or list.store(list.active())
    savedupgrade.run(scoped, s.window())
    layout, stacks = savedlayout.load(scoped, s.hudWindow()), savedstacks.load(scoped)
    cooldownBars, buffs = savedcooldownbars.load(scoped), savedbuffs.load(scoped)
    local parts = { layout, stacks, cooldownBars, buffs }
    for _, module in ipairs(ALONE) do
      parts[#parts + 1] = module.load(scoped, s)
    end
    local seen = {}
    for _, part in ipairs(parts) do
      for name, fn in pairs(part) do
        assert(seen[name] == nil, "two saved parts define " .. name)
        seen[name] = true
        s[name] = joined[name] or fn
      end
    end
    pruneAnchors()
  end

  -- Every element's position, with the Major bar's rows, which the rest of the HUD hangs from, centred at their own
  -- width until the bar is placed. Columns keep the default place.
  function joined.positions()
    local major = s.cooldownBar("major")
    local rows = not grows.BY_ID[major.grow].column
    return layout.positions(rows and major.perRow * (major.size + major.gap) - major.gap or nil)
  end

  -- Every element's anchor, with the upkeep buffs and the player debuffs' icons in the middle while neither the player
  -- frame they sit on nor a cooldown bar beside it is on. Debuffs shown as timer bars keep that frame's place, and take
  -- their width from it.
  function joined.anchors()
    local beside = modules.shows(s, "cooldownBars") and s.anyCooldownBar()
    local alone = not beside and not modules.shows(s, "playerFrame")
    return layout.anchors(alone, s.buffTimers("playerDebuffs").show ~= "bars")
  end

  -- Restores the positions and anchors a new profile starts with, around the bars in use, and the stack bars group.
  function joined.resetPositions()
    layout.resetPositions()
    s.resetMatches()
    templates.place(s, s.hudRoom())
    s.resetStacks()
    pruneAnchors()
  end

  -- Forgets a deleted bar's place, and what is as wide as it.
  function joined.removeElement(name)
    layout.removeElement(name)
    s.forgetMatch(name)
  end

  -- Takes the game window's height and width in UI units as they change, which move what is kept from its edges.
  -- Returns whether they did.
  function joined.setWindow(height, width)
    local changed = setWindow(height, width)
    if changed then
      layout.setWindow(s.hudWindow())
    end
    return changed
  end

  -- Takes stack bar name out of the group, starting at its right, or puts it back, forgetting the place it had.
  function joined.setStackAlone(name, out)
    if out == s.stackAlone(name) then
      return
    end
    stacks.setStackAlone(name, out)
    if out then
      local at = { target = bardefs.GROUP, side = "right", align = "top", gap = 4, offset = besideGroup(s) }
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

  -- Puts name, a cooldown bar or buff row just added or nil, free in the middle of the window, where it is easy to find
  -- and move, following the width that from does, the one it is a copy of. Returns name.
  local function placed(name, from)
    if name ~= nil then
      s.placeAdded(name)
      s.copyMatch(from or name, name)
    end
    return name
  end
  function joined.addCooldownBar()
    return placed(cooldownBars.addCooldownBar())
  end
  function joined.duplicateCooldownBar(name)
    return placed(cooldownBars.duplicateCooldownBar(name), name)
  end
  function joined.addBuffRow()
    return placed(buffs.addBuffRow())
  end
  function joined.duplicateBuffRow(name)
    return placed(buffs.duplicateBuffRow(name), name)
  end

  -- Deletes an added cooldown bar and its place.
  function joined.deleteCooldownBar(name)
    if cooldownBars.deleteCooldownBar(name) then
      s.removeElement(name)
    end
  end

  -- Deletes an added buff row and its place.
  function joined.deleteBuffRow(name)
    if buffs.deleteBuffRow(name) then
      s.removeElement(name)
    end
  end

  reload()

  -- Has the HUD draw at percent, as src/settings/savedscale takes it, unsaved while settings are being tried.
  function s.setHudScale(percent)
    setScale(percent, trial ~= nil)
    layout.setWindow(s.hudWindow())
  end

  -- Puts the settings of the profile in use back to template's, a src/settings/templates entry, and loads them: those
  -- of the src/settings/resetmodules modules in chosen, { [id] = true }, or of every one with none given. What every
  -- profile shares stays: the abilities learned, the recent colours, the buff family members seen and the bars seen.
  -- Every holder of a part's table takes the new one after this, as after useProfile.
  function s.resetDefaults(template, chosen)
    local bars, rows, had = s.cooldownBarNames(), s.addedBuffRowNames(), {}
    local own, made = list.store(list.active()), templates.made(template, s.hudRoom())
    local look = savedappearance.load(made).appearance()
    for _, module in ipairs(resetmodules.LIST) do
      if chosen == nil or chosen[module.id] then
        s.takeAppearance(look, module.id)
        resetmodules.copyKeys(module, made, own)
      end
    end
    reload()
    for _, names in ipairs({ bars, rows }) do
      for _, name in ipairs(names) do
        had[name] = true
        if gone(s, name) then
          s.removeElement(name)
        end
      end
    end
    for _, name in ipairs(s.cooldownBarNames()) do
      if not had[name] then
        s.setAnchor(name, savedlayout.load(made).anchors()[name])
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
  -- list, takes the new one after this. A new character stays new with staysNew. A HUD scale being tried is kept.
  function s.useProfile(id, staysNew)
    trial = nil
    s.keepHudScale(true)
    list.use(id, staysNew)
    reload()
  end

  -- Loads a profile started from template, a src/settings/templates entry, without saving it: it, every change to it
  -- and a HUD scale set are kept in memory until keepTrial, or dropped by endTrial. Every holder of a part's table
  -- takes the new one after this, as after useProfile.
  function s.tryTemplate(template)
    trial = list.trial()
    templates.write(trial, template, s.hudRoom())
    reload()
  end

  -- Loads a copy of profile id's settings without putting it in use, until endTrial or useProfile. Changes to it are
  -- not saved, but for a HUD scale set, which useProfile saves.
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
    s.keepHudScale(false)
    reload()
    return true
  end

  -- Saves the template being tried, with the changes made to it, as a profile named name, and puts it in use.
  function s.keepTrial(name)
    s.useProfile(list.keep(trial, name))
  end

  -- Adds a profile and puts it in use: one starting from template, a src/settings/templates entry, or with none a copy
  -- of the one in use. It is named name or, for nil, after what it starts from.
  function s.newProfile(template, name)
    if template == nil then
      s.useProfile(list.copy(list.active(), name))
      return
    end
    local id = list.add(name or template.name)
    templates.write(list.store(id), template, s.hudRoom())
    s.useProfile(id)
  end

  -- Deletes profile id, putting a new one of templates.BLANK in its place when it is the only one, and loads the one
  -- that takes over when id was in use. Returns whether it was deleted.
  function s.deleteProfile(id)
    local only = list.heir(id) == nil
    if only then
      s.newProfile(templates.BLANK)
    end
    local inUse, deleted = id == list.active(), list.delete(id)
    if only then
      -- The name is free now where the deleted one had it.
      list.rename(list.active(), templates.BLANK.name)
    elseif inUse then
      reload()
    end
    return deleted
  end

  -- Adds the profile a src/settings/profilestring string holds and puts it in use. Returns its id, or nil and the
  -- reason.
  function s.importProfile(text)
    local id, reason = list.import(text)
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
