-- Setting RuneUI up in the game: the src/options/optionswindow, the src/options/ribbon panel that opens it, the
-- src/editmode/editmode it opens, the dialogs over them and the src/options/setup a new character gets, with the
-- profile switches any of them makes.
local editmode = require("src/editmode/editmode")
local optionsdialogs = require("src/options/optionsdialogs")
local optionswindow = require("src/options/optionswindow")
local ribbon = require("src/options/ribbon")
local setup = require("src/options/setup")

local options = {}

-- deps is what the options window's pages take and { elements = src/elements/view elements by name, stackAway for
-- src/editmode/editmode, configured(), run as the window or edit mode opens or closes, profileChanged(), run after
-- another profile is put in use, inCombat() and markMinimap(on) for src/options/setup, and optionally escape(), run
-- first on Esc and true when it took the key, typed(), how many characters wait in chat, and readItem for
-- src/options/itemindex }.
function options.create(root, deps)
  local saved = deps.saved
  local window, dialogs, guided
  -- Redraws the ribbon panel's switches, once the client has built it.
  local showRibbon = function() end
  -- Edit mode while it is open, nil otherwise, and whether its Done returns to the window.
  local editMode = nil
  local returns = false

  local function editing()
    return editMode ~= nil and editMode.editing()
  end

  -- Enters edit mode, in place of one already open. Its Done returns to the window when back is true, and only leaves
  -- it otherwise.
  local function openEditMode(back)
    if editMode ~= nil then
      editMode.destroy()
    end
    returns = back
    editMode = editmode.create(root, {
      saved = saved,
      elements = deps.elements,
      -- The window's own fields take typed keys too, so nudging waits while it is open.
      typed = function()
        return (window.isOpen() and 1 or 0) + (deps.typed and deps.typed() or 0)
      end,
      view = deps.view,
      label = function(name)
        local group = saved.group(name) or saved.buffGroup(name)
        return group and group.title
      end,
      reset = dialogs.resetPositions,
      done = function()
        dialogs.close()
        if back then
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
      stackAway = deps.stackAway,
      refresh = deps.refresh,
    })
    editMode.open()
  end

  -- Places the HUD from the saved positions and anchors, through edit mode while it is open so its overlays
  -- follow.
  local function placeAll()
    if editing() and editMode.stale() then
      openEditMode(returns)
    elseif editing() then
      editMode.placeAll()
    else
      deps.view.arrange(deps.elements, saved.positions(), saved.anchors(), saved.homes())
    end
  end

  -- Redraws the HUD from the profile now in use, and builds the window again from it when it is open.
  local function profileSwitched()
    deps.profileChanged()
    showRibbon()
    if window.isOpen() then
      window.open()
    end
  end

  -- Puts profile id in use, as either Profile dropdown does.
  local function useProfile(id)
    if id ~= saved.profiles().active() then
      guided.close()
      saved.useProfile(id)
      profileSwitched()
    end
  end
  -- The profile picked in the window, put in use on the next frame.
  local pickedProfile = nil

  dialogs = optionsdialogs.create(root, saved, function()
    window.closePopups()
  end, placeAll, profileSwitched)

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
      profileSwitched = profileSwitched,
      confirm = dialogs.confirm,
      resetPositions = dialogs.resetPositions,
      resetDefaults = dialogs.resetDefaults,
      -- The window covers the HUD, so it closes for edit mode, whose Done opens it again.
      edit = function()
        window.close()
        openEditMode(true)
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
      openEditMode(false)
    end
  end

  -- Opens the window on page pageID, or the one it last showed.
  local function open(pageID)
    guided.close()
    window.open(pageID)
  end

  guided = setup.create(root, {
    saved = saved,
    view = deps.view,
    elements = deps.elements,
    inCombat = deps.inCombat,
    busy = configuring,
    refresh = deps.refresh,
    profileChanged = function()
      deps.profileChanged()
      showRibbon()
    end,
    saveDone = function(move)
      profileSwitched()
      if move then
        edit()
      end
    end,
    mark = deps.markMinimap,
  })

  Event.Draw.Subscribe("runeuiOptions", function()
    if pickedProfile ~= nil then
      local id = pickedProfile
      pickedProfile = nil
      useProfile(id)
    end
    window.follow()
    dialogs.follow()
    guided.follow()
  end)

  Event.KeyDown.Subscribe("runeuiOptions", function(e)
    if e.gameKey ~= GameKey.ESCAPE or (deps.escape ~= nil and deps.escape()) then
      return
    end
    -- Esc first puts a dragged window back.
    if dialogs.cancel() or window.cancel() or guided.cancel() then
      return
    end
    if dialogs.isOpen() then
      dialogs.close()
    elseif editing() then
      editMode.escape()
    elseif not guided.escape() then
      window.escape()
    end
  end)

  -- Redraws the HUD and the open page after a ribbon switch saves.
  local function switched()
    deps.refresh()
    window.redraw()
  end

  -- The client builds the ribbon's content layer afresh each time it opens, so the panel is built each time.
  Event.ContentLayerReady.Subscribe("runeuiRibbon", function(e)
    showRibbon = ribbon.create(e.component, {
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
    -- Adds the right click menu's entries over the shown page's icon under the mouse to e, through
    -- add(e, text, action, arg).
    menuEntries = window.menuEntries,
    -- Runs each server tick.
    redrawPage = window.tick,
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
