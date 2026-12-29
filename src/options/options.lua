-- Setting RuneUI up in the game: the src/options/optionswindow, the src/options/ribbon panel that opens it, the
-- src/editmode/editmode it opens, the dialogs over them and the src/options/setup a new character gets, with the
-- profile switches any of them makes.
local draw = require("src/ui/draw")
local editmode = require("src/editmode/editmode")
local grab = require("src/ui/grab")
local optionsdialogs = require("src/options/optionsdialogs")
local optionswindow = require("src/options/optionswindow")
local ribbon = require("src/options/ribbon")
local setup = require("src/options/setup")

local options = {}

-- deps: what src/options/context says main.lua gives the options window's pages, and
--
-- saved, elements     src/settings/settings, and src/elements/view's elements by name
-- refresh()           redraws the HUD, after a setting changed
-- reloadHud()         redraws and places it, after another profile was put in use
-- configured()        run as the window or edit mode opens or closes
-- inCombat()          whether the player is in a fight
-- markMinimap(on)     rings the minimap button for the guided setup
-- readItem            as src/options/itemindex takes it
-- escape()            optional, run on Esc with nothing held, and true when it took the key
-- typed()             optional, how many characters wait in chat
function options.create(root, deps)
  local saved = deps.saved
  local window, dialogs, guided
  -- Redraws the ribbon panel's switches, once the client has built it.
  local showRibbon = function() end
  -- Edit mode, nil while it is closed, and whether the window opened it, which its Done then opens again.
  local editMode = nil
  local fromWindow = false

  local function editing()
    return editMode ~= nil and editMode.editing()
  end

  -- Enters edit mode, in place of one already open, with the element called name picked when given.
  local function openEditMode(name)
    if editMode ~= nil then
      editMode.destroy()
    end
    editMode = editmode.create(root, {
      saved = saved,
      elements = deps.elements,
      -- The window's own fields take typed keys too, so nudging waits while it is open.
      typed = function()
        return (window.isOpen() and 1 or 0) + (deps.typed and deps.typed() or 0)
      end,
      view = deps.view,
      label = function(element)
        local record = saved.cooldownBar(element) or saved.addedBuffRow(element)
        return record and record.title
      end,
      reset = dialogs.resetPositions,
      done = function()
        dialogs.close()
        if fromWindow then
          window.open()
        end
      end,
      changed = function()
        if not editing() then
          editMode = nil
        end
        deps.configured()
        deps.refresh()
      end,
      style = deps.tracker.style,
      barAway = deps.barAway,
      refresh = deps.refresh,
    })
    editMode.open(name)
  end

  -- Places the HUD from the saved positions and anchors, through edit mode while it is open so its overlays
  -- follow.
  local function placeAll()
    if editing() and editMode.stale() then
      openEditMode()
    elseif editing() then
      editMode.placeAll()
    else
      deps.view.arrange(deps.elements, saved.positions(), saved.anchors(), saved.homes())
    end
  end

  -- Redraws the HUD and the ribbon from the profile now in use.
  local function reloadHudAndRibbon()
    deps.reloadHud()
    showRibbon()
  end

  -- The same, building the window again when it is open.
  local function reloadAll()
    reloadHudAndRibbon()
    if window.isOpen() then
      window.open()
    end
  end

  -- Puts profile id in use, as either Profile dropdown does.
  local function useProfile(id)
    if id ~= saved.profiles().active() then
      -- What is held is of the profile in use until now.
      grab.cancel()
      guided.close()
      saved.useProfile(id)
      reloadAll()
    end
  end
  -- The profile picked in the window, put in use on the next frame, as that destroys the list being clicked.
  local pickedProfile = nil

  dialogs = optionsdialogs.create(root, saved, function()
    window.closePopups()
  end, placeAll, reloadAll)

  window = optionswindow.create(
    root,
    setmetatable({
      -- After a page saves a change.
      refresh = function()
        deps.refresh()
        showRibbon()
      end,
      pickProfile = function(id)
        pickedProfile = id
      end,
      reloadAll = reloadAll,
      confirm = dialogs.confirm,
      resetDefaults = dialogs.resetDefaults,
      -- The window covers the HUD, so it closes for edit mode, whose Done opens it again.
      edit = function(name)
        window.close()
        fromWindow = true
        openEditMode(name)
      end,
      guidedSetup = function()
        window.close()
        if editMode ~= nil then
          editMode.destroy()
          editMode = nil
        end
        guided.open()
      end,
      closing = dialogs.close,
    }, { __index = deps })
  )

  local function configuring()
    return window.isOpen() or editing()
  end

  -- Enters edit mode from outside the window. Does nothing while editing.
  local function edit()
    if not editing() then
      guided.close()
      window.close()
      fromWindow = false
      openEditMode()
    end
  end

  -- Opens the window on page pageID, or the one it last showed, and on its tab tabID when given.
  local function open(pageID, tabID)
    guided.close()
    window.open(pageID, tabID)
  end

  guided = setup.create(root, {
    saved = saved,
    view = deps.view,
    elements = deps.elements,
    inCombat = deps.inCombat,
    busy = configuring,
    refresh = deps.refresh,
    reload = reloadHudAndRibbon,
    saveDone = function(move)
      reloadAll()
      if move then
        edit()
      end
    end,
    mark = deps.markMinimap,
  })

  Event.Draw.Subscribe("runeuiOptions", function()
    -- What is held moves first, for the window to draw what that changes in the same frame.
    grab.follow()
    if pickedProfile ~= nil then
      local id = pickedProfile
      pickedProfile = nil
      useProfile(id)
    end
    window.frame()
  end)

  Event.KeyDown.Subscribe("runeuiOptions", function(e)
    if e.gameKey ~= GameKey.ESCAPE then
      return
    end
    -- What is held goes back before anything closes, whatever of the plugin it is.
    if grab.cancel() or (deps.escape ~= nil and deps.escape()) then
      return
    elseif dialogs.isOpen() then
      dialogs.close()
    elseif editing() then
      editMode.escape()
    elseif not guided.escape() then
      window.escape()
    end
  end)

  -- Redraws the HUD and the open page after a setting is saved from outside the window.
  local function switched()
    deps.refresh()
    window.redraw()
  end

  -- The client builds the ribbon's content layer afresh each time it opens, so the panel is built each time.
  local ribbonLayer = nil
  Event.ContentLayerReady.Subscribe("runeuiRibbon", function(e)
    if ribbonLayer ~= nil then
      draw.forget(ribbonLayer)
    end
    ribbonLayer = e.component
    showRibbon = ribbon.create(ribbonLayer, {
      saved = saved,
      open = open,
      useProfile = useProfile,
      changed = switched,
    })
  end)

  placeAll()

  return {
    -- Places the HUD, and edit mode's overlays, from the saved positions and anchors.
    placeAll = placeAll,
    open = open,
    editing = editing,
    edit = edit,
    switched = switched,
    -- Whether the HUD draws the guided setup's sample fight.
    sampling = guided.sampling,
    -- Runs each server tick once the character playing is known, for the guided setup.
    setupTick = guided.tick,
    -- Runs as the character leaves the game or enters it.
    changeCharacter = guided.reset,
    -- Flips one of ribbon.SWITCHES from outside the panel, as the minimap button's menu does.
    flip = function(switch)
      ribbon.flip(saved, switch)
      switched()
      showRibbon()
    end,
    -- Runs each time the HUD is redrawn. Draws the page again when what the game says for it changed.
    checkPage = window.checkPage,
    -- Whether the window or edit mode is open.
    configuring = configuring,
    -- The combat style whose stack bars edit mode is showing, or nil for the one in hand.
    stackStyle = function()
      return editing() and editMode.stackStyle() or nil
    end,
    shutdown = function()
      dialogs.close()
      window.destroy()
      guided.destroy()
      if editMode ~= nil then
        editMode.destroy()
      end
    end,
  }
end

return options
