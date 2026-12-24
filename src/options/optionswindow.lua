-- The options window: a src/ui/popupwindow with the src/options/modulelist of pages down its left, the
-- src/options/pageview of the one picked beside it and a footer of buttons, under the popups they open.
local catalog = require("src/data/catalog")
local context = require("src/options/context")
local controls = require("src/ui/controls")
local copydialog = require("src/options/copydialog")
local draw = require("src/ui/draw")
local finder = require("src/options/finder")
local itemindex = require("src/options/itemindex")
local modulelist = require("src/options/modulelist")
local namedialog = require("src/options/namedialog")
local pages = require("src/options/pages")
local pageview = require("src/options/pageview")
local picklist = require("src/ui/picklist")
local popupwindow = require("src/ui/popupwindow")
local rowpopups = require("src/options/rowpopups")

local optionswindow = {}

local WIDTH, HEIGHT = 1084, 680
local W, H = WIDTH - 2 * popupwindow.BORDER, HEIGHT - popupwindow.TITLE_H - popupwindow.BORDER
local LIST_W, FOOTER_H, BUTTON_H = 176, 36, 26
local BODY_H = H - FOOTER_H
-- The space at the footer's ends, and between its buttons.
local FOOTER_PAD, FOOTER_GAP = 10, 8
-- The highest item id the searches read, and how many they read a frame while the window is open.
local ITEM_LAST, ITEM_BATCH = 100000, 300
-- The action bar slots an ability is drawn with where only its name and icon show.
local NO_SLOTS = {}

-- The window on root, built as it opens and destroyed as it closes, as every plugin on root's layer shares its 4096
-- dynamic ids. One whose build is refused logs and stays closed. deps: what src/options/options passes on from
-- main.lua, with refresh(), redrawing the HUD and the ribbon; edit(name), opening edit mode, with the element called
-- name picked when given; guidedSetup(), pickProfile(id), profileSwitched() and resetDefaults(); confirm(opts), as
-- src/options/optionsdialogs has it; and closing(), run first as it closes.
function optionswindow.create(root, deps)
  local saved = deps.saved
  -- What the window shows, as src/options/pageview takes it, and where it last sat, kept while the plugin runs so that
  -- it opens as it closed.
  local at, spot = { page = "global", tabs = {}, parts = {}, lit = false }, nil
  local items = itemindex.create(deps.readItem, ITEM_LAST)
  -- The popup window, what src/options/modulelist returned, the page and the popups over them, nil while closed.
  local window, showList, view, popups, list, dialogs = nil, nil, nil, nil, nil, nil
  -- Whether a setting changed since the last frame, whether the page is out of date, and what the game said as it was
  -- last drawn.
  local changed, stale, drawnFrom = false, false, nil
  local w = {}

  -- What every page is given, whichever profile it is made over.
  local shared = setmetatable({
    catalog = catalog.rows,
    items = items,
    style = deps.tracker.style,
    readingItems = function()
      return not items.done()
    end,
    widthOf = function(name)
      return deps.elements[name] and deps.elements[name].width()
    end,
    ability = function(key)
      return deps.tracker.tiles({ key }, NO_SLOTS)[1]
    end,
    open = function(...)
      view.show(...)
    end,
    pick = function(icon)
      view.pick(icon)
    end,
    find = function(what)
      dialogs.finder.open(what)
    end,
  }, { __index = deps })

  -- What the game says that a page can show, as one string.
  local function gameState()
    local state, docked, size = deps.state(), deps.targetDocked(), deps.groupSize()
    local versions = ("%d %d %d"):format(deps.unlocks.version(), saved.auraVersion(), saved.hiddenNpcCount())
    local now = ("%s %s %s %s"):format(state.style, state.hands, state.inCombat, state.hasTarget)
    return ("%s %s %s %s"):format(now, docked, size, versions)
  end

  -- Marks the page shown in the sidebar, with the modules that are on and the profile in use.
  local function showPages()
    local profiles = saved.profiles()
    showList(at.page, profiles.name(profiles.active()))
  end

  local function redraw()
    stale, drawnFrom = false, gameState()
    showPages()
    view.redraw()
    popups.redraw()
  end

  -- Forgets the window and all on it. A list's scrollbar and a held colour reach past it, so those are closed first.
  local function forget()
    if view ~= nil then
      view.close()
      popups.close()
      list.close()
      for _, dialog in pairs(dialogs) do
        dialog.close()
      end
    end
    window, showList, view, popups, list, dialogs = nil, nil, nil, nil, nil, nil
  end

  -- Runs as the window closes, before it is destroyed.
  local function closing()
    deps.closing()
    spot = window.at()
    forget()
    if changed then
      changed = false
      deps.refresh()
    end
    deps.configured()
  end

  local function footer(content)
    local y = BODY_H + (FOOTER_H - BUTTON_H) // 2
    local function button(label, x, width, press)
      controls.button(content, label, x, y, width, BUTTON_H, "dark", press)
    end
    button("Guided setup", FOOTER_PAD, 120, deps.guidedSetup)
    local doneX = W - FOOTER_PAD - 84
    local resetX = doneX - FOOTER_GAP - 98
    button("Edit mode", resetX - FOOTER_GAP - 104, 104, function()
      deps.edit()
    end)
    button("Reset HUD", resetX, 98, deps.resetDefaults)
    button("Done", doneX, 84, w.close)
  end

  -- A layer over all of the window's content, for popups, over those made before it.
  local function over(content)
    local layer = draw.new(ui.Layer, content)
    draw.size(layer, W, H)
    return layer
  end

  local function build()
    window = popupwindow.create(root, "RuneUI", WIDTH, HEIGHT, closing, spot)
    local content = window.content
    -- A list that opens over what is under it is built after that, so the footer comes before the page.
    footer(content)
    local ctx = context.create(saved, shared, function()
      changed = true
    end)
    local groups, byID = pages.create(ctx)
    local pageLayer, sidebar = draw.new(ui.Layer, content), draw.new(ui.Layer, content)
    draw.size(pageLayer, W, BODY_H)
    draw.size(sidebar, LIST_W, BODY_H)
    popups = rowpopups.create(over(content), W, H, saved, function()
      changed = true
    end)
    list = picklist.create(over(content))
    dialogs = { finder = finder.create(over(content)), copying = copydialog.create(over(content)) }
    dialogs.naming = namedialog.create(over(content))
    showList = modulelist.create(sidebar, LIST_W, BODY_H, groups, function(box)
      view.listProfiles(box)
    end, function(id)
      view.show(id)
    end)
    view = pageview.create(pageLayer, LIST_W, W - LIST_W, BODY_H, {
      at = at,
      groups = groups,
      byID = byID,
      ctx = ctx,
      shared = shared,
      popups = popups,
      list = list,
      finder = dialogs.finder,
      copying = dialogs.copying,
      naming = dialogs.naming,
      shown = showPages,
    })
    view.show(byID[at.page] and at.page or "global")
    redraw()
  end

  -- Opens the window on the page called pageID, or on the one it last showed. An open one is built again, so it comes
  -- to the front with its popups over it.
  function w.open(pageID)
    at.page = pageID or at.page
    w.close()
    local ok, whole = pcall(draw.whole, build)
    if not ok or not whole then
      log("cannot open the options window:", ok and "the plugin layer has no ids left" or whole)
      w.destroy()
      return
    end
    deps.configured()
  end

  function w.close()
    if window ~= nil then
      window.close()
    end
  end

  -- Frees the window without saving where it sat or running anything.
  function w.destroy()
    local held = window
    forget()
    if held ~= nil then
      held.destroy()
    end
  end

  function w.isOpen()
    return window ~= nil
  end

  -- Draws the page again on the next frame, after a change from outside the window.
  function w.redraw()
    stale = true
  end

  -- Draws the page again once what the game says for it changed. Runs each time the HUD is redrawn.
  function w.tick()
    if window ~= nil and gameState() ~= drawnFrom then
      stale = true
    end
  end

  -- Runs every frame. A change is drawn here, however many settings it was made of. The rest returns before reading the
  -- mouse unless something is held.
  function w.follow()
    if window == nil then
      return
    end
    window.follow()
    view.follow()
    popups.follow()
    list.follow()
    for _, dialog in pairs(dialogs) do
      dialog.follow()
      if window == nil then
        return
      end
    end
    if changed then
      changed, stale = false, true
      deps.refresh()
    end
    if stale then
      redraw()
    end
    if not items.done() then
      items.step(ITEM_BATCH)
    end
  end

  -- Puts back what is being dragged: the window, or an icon, a list's entry or a colour. Returns whether something was.
  function w.cancel()
    return window ~= nil and (window.cancel() or list.cancel() or popups.cancel() or view.cancel())
  end

  function w.closePopups()
    if window ~= nil then
      popups.close()
      list.close()
    end
  end

  -- Closes the popup on top, or the window when none is open.
  function w.escape()
    if window == nil then
      return
    end
    for _, open in ipairs({ dialogs.naming, dialogs.copying, dialogs.finder, list }) do
      if open.isOpen() then
        open.close()
        return
      end
    end
    if not popups.closeTop() then
      w.close()
    end
  end

  return w
end

return optionswindow
