-- The guided setup: a src/options/setupwindow over the HUD that a character RuneUI has not been set up on gets once,
-- and the options window opens again. What is picked loads as src/settings/settings' trial, so the HUD shows it at
-- once, with src/track/samplefight in place of the player's own fight, and only Save writes it.
--
-- A fight takes the window away and gives the HUD its real values back, and both return after it. Not now, and opening
-- the options or edit mode, put the settings back as they were and count the character as set up. Leaving the game does
-- not, so the setup opens again at the next login.
local draw = require("src/ui/draw")
local layout = require("src/lib/layout")
local profiles = require("src/settings/profiles")
local setuplooks = require("src/settings/setuplooks")
local setupwindow = require("src/options/setupwindow")
local templates = require("src/settings/templates")
local util = require("src/lib/util")

local setup = {}

-- The space between the window and the part of the HUD under it.
local CLEAR = 12

-- The setup on root, closed at first. deps:
--
-- saved, view, elements    src/settings/settings, src/elements/view and its elements by name
-- inCombat()               whether the player is in a fight
-- busy()                   whether the options or edit mode are open
-- refresh()                redraws the HUD, after a setting changed
-- reload()                 redraws and places it, after other settings were loaded
-- saveDone(opens)          run once a profile was put in use, with what opens then: "tour", edit mode and its tour,
--                          "options", or nil for neither
function setup.create(root, deps)
  local saved = deps.saved
  local s = {}
  -- What is picked: template, or profile, the id of one the player has, look and own, as src/settings/setuplooks takes
  -- them, font and textStep once changed, and the name typed.
  local picks = nil
  -- The step shown, and where the window goes, nil until it first opens.
  local step, position = 1, nil
  -- Whether the setup is open, and its src/options/setupwindow, nil while a fight has it away.
  local open, window = false, nil
  -- Whether the player was fighting when last asked.
  local fighting = false
  -- Whether the client refused to draw it, so it does not try again each tick.
  local refused = false

  local function startOver()
    picks, step, position = { template = templates.START, look = "game", own = setuplooks.OWN }, 1, nil
  end
  startOver()

  -- The boxes of the parts of the HUD on the screen, from its bottom middle, and the screen's size, all in the units of
  -- the setup's window, which draws at 100%.
  local function shown()
    local resolved = deps.view.resolve(deps.elements, saved.positions(), saved.anchors(), saved.homes())
    local boxes = layout.scaled(deps.view.shown(deps.elements, resolved), saved.hudScale() / 100)
    return boxes, tonumber(root.width) or setupwindow.W, tonumber(root.height) or setupwindow.H
  end

  -- How the HUD sits on the screen, a src/options/setupwindow note's name: "off" where part of it is outside, "covers"
  -- over a window the game has open, "clear" beside them, and nil with no window open or nothing shown.
  local function fits()
    local boxes, w, h = shown()
    local windows = saved.openWindows()
    local covers = false
    for _, b in ipairs(boxes) do
      if b.x < -w / 2 or b.x + b.w > w / 2 or b.y < -h or b.y + b.h > 0 then
        return "off"
      end
      for _, r in ipairs(windows) do
        covers = covers or layout.touches(b.x, b.y, b.w, b.h, r, 0)
      end
    end
    return covers and "covers" or #windows > 0 and #boxes > 0 and "clear" or nil
  end

  -- The middle of the screen, or higher to clear the parts of the HUD under the window.
  local function place()
    local boxes, w, h = shown()
    local half = setupwindow.W // 2
    local y = (h - setupwindow.H) // 2
    for _, b in ipairs(boxes) do
      if b.x < half and b.x + b.w > -half then
        y = math.min(y, math.floor(h + b.y) - CLEAR - setupwindow.H)
      end
    end
    return { x = w // 2 - half, y = y }
  end

  -- Loads what is picked in place of the profile in use, and draws the HUD from it. The template takes the place of a
  -- profile since deleted.
  local function load()
    if picks.profile ~= nil and saved.profiles().name(picks.profile) == nil then
      picks.profile = nil
    end
    if picks.profile ~= nil then
      saved.tryProfile(picks.profile)
    else
      saved.tryTemplate(picks.template)
      setuplooks.apply(saved, picks.look, picks.own)
      for _, field in ipairs({ "font", "textStep" }) do
        if picks[field] ~= nil then
          saved.setAppearance(field, picks[field])
        end
      end
    end
    deps.reload()
  end

  -- Takes the window away, if it is there, keeping where it was.
  local function drop()
    if window ~= nil then
      position = window.position()
      window.destroy()
      window = nil
    end
  end

  -- Goes back to the profile in use.
  local function finish()
    open = false
    saved.endTrial()
    saved.profiles().markSeen()
    deps.reload()
  end

  local controls = {
    saved = saved,
    fits = fits,
    sampling = function()
      return open and not fighting
    end,
    closed = function()
      position, window = window.position(), nil
      finish()
    end,
    pickTemplate = function(template)
      picks.template, picks.profile = template, nil
      load()
      window.show()
    end,
    pickProfile = function(id)
      picks.profile = id
      load()
      window.show()
    end,
    -- The template is written again, as where its parts go depends on the scale.
    pickScale = function(percent)
      saved.setHudScale(percent)
      load()
      window.show()
    end,
    pickLook = function(id, own)
      picks.look, picks.own = id, own
      setuplooks.apply(saved, id, own)
      deps.refresh()
      window.show()
    end,
    pickText = function(field, value)
      picks[field] = value
      saved.setAppearance(field, value)
      deps.refresh()
      window.show()
    end,
    useProfile = function()
      drop()
      open = false
      saved.useProfile(picks.profile)
      startOver()
      deps.saveDone()
    end,
    save = function()
      -- Blank has no parts to move yet, only options to turn on.
      local opens = picks.template == templates.BLANK and "options" or "tour"
      drop()
      open = false
      saved.keepTrial(util.title(picks.name, profiles.NAME_MAX) or picks.template.name)
      startOver()
      deps.saveDone(opens)
    end,
  }

  local function build()
    controls.picks = picks
    local whole = draw.whole(function()
      window = setupwindow.open(root, step, position, controls)
    end)
    if not whole then
      log("cannot open the guided setup: the plugin layer has no ids left")
      refused = true
      s.reset()
    end
  end

  function controls.go(to)
    drop()
    step = to
    build()
  end

  -- Opens the setup on what was last picked, or on Leveling in the game's colours.
  function s.open()
    if open then
      return
    end
    open, fighting = true, deps.inCombat()
    templates.fitInstall(saved)
    load()
    position = position or place()
    build()
  end

  -- Whether the HUD draws the sample fight.
  s.sampling = controls.sampling

  -- Runs each server tick once the character is known. The combat var is read only while the setup waits or is open.
  function s.tick()
    if not open then
      if saved.profiles().isNew() and not refused and not deps.busy() and not deps.inCombat() then
        s.open()
      end
      return
    end
    local now = deps.inCombat()
    if now == fighting then
      return
    end
    fighting = now
    if fighting then
      drop()
    elseif window == nil then
      deps.refresh()
      build()
    else
      window.show()
    end
  end

  -- Closes the setup as Not now does, or before it opened on a new character, as the player goes to the options, edit
  -- mode or another profile.
  function s.close()
    drop()
    if open then
      finish()
    else
      saved.profiles().markSeen()
    end
  end

  -- Closes the setup as the character leaves the game, forgetting what was picked. A new one stays new.
  function s.reset()
    drop()
    startOver()
    if open then
      open = false
      saved.endTrial()
      deps.reload()
    end
  end

  -- Closes the colour popup, or the setup with none open. Returns whether the window was there to close.
  function s.escape()
    if window == nil then
      return false
    end
    window.escape()
    return true
  end

  -- Frees the window as the plugin shuts down.
  s.destroy = drop

  return s
end

return setup
