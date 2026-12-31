-- The options window: a src/ui/popupwindow with the src/options/modulelist of pages down its left, the
-- src/options/pageview of the one picked beside it and a footer of buttons, under the popups they open. It draws at a
-- src/options/windowsize, and with one column its sidebar folds into a list over the page.
local catalog = require("src/data/catalog")
local context = require("src/options/context")
local controls = require("src/ui/controls")
local copydialog = require("src/options/copydialog")
local draw = require("src/ui/draw")
local finder = require("src/options/finder")
local grid = require("src/options/grid")
local itemindex = require("src/options/itemindex")
local modulelist = require("src/options/modulelist")
local namedialog = require("src/options/namedialog")
local newprofile = require("src/options/newprofile")
local pages = require("src/options/pages")
local pageview = require("src/options/pageview")
local partlists = require("src/options/partlists")
local picklist = require("src/ui/picklist")
local popupwindow = require("src/ui/popupwindow")
local rowpopups = require("src/options/rowpopups")
local searchbox = require("src/options/searchbox")
local tabstrip = require("src/options/tabstrip")
local windowsize = require("src/options/windowsize")

local optionswindow = {}

local FOOTER_H = 36
-- The width of the box that names the page where there is no sidebar.
local PAGES_W = 200
-- The highest item id the searches read, how many they read a frame, and the pages that search them.
local ITEM_LAST, ITEM_BATCH, ITEM_PAGES = 100000, 300, { buffs = true, cooldowns = true }
-- The action bar slots an ability is drawn with where only its name and icon show.
local NO_SLOTS = {}

-- The footer of the window on content, size being its src/options/windowsize: under the sidebar's rows a button for the
-- setup and under the page's last column the rest, or all of them under the one column. close() is what Done runs, and
-- deps is as create takes it.
local function footer(content, size, close, deps)
  local y, right = size.h - FOOTER_H + (FOOTER_H - controls.H) // 2, size.w - grid.RIGHT
  local buttons = {
    { label = "Done", press = close },
    { label = "Reset HUD", press = deps.resetDefaults },
    {
      label = "Edit mode",
      press = function()
        deps.edit()
      end,
    },
  }
  if size.sidebar == 0 then
    buttons[4] = { label = "Setup", press = deps.guidedSetup }
    -- The four fill the column, with more room for the longer names.
    for i, w in ipairs({ 64, 88, 88, 64 }) do
      buttons[i].w = w
    end
    controls.buttonLine(content, right, y, buttons)
    return
  end
  -- As far from the window's left as Done is from its right, clear of the mark in that corner.
  local x = grid.RIGHT
  local w = modulelist.PAD + modulelist.ROW_W - x
  controls.button(content, "Guided setup", x, y, w, controls.H, "dark", deps.guidedSetup)
  controls.buttonLine(content, right, y, buttons)
end

-- The window on root, built as it opens and destroyed as it closes, as every plugin on root's layer shares its 4096
-- dynamic ids. One whose build is refused logs and stays closed. deps: what src/options/context says main.lua and
-- src/options/options give a page, and
--
-- saved, elements     src/settings/settings, and src/elements/view's elements by name
-- readItem            as src/options/itemindex takes it
-- refresh()           redraws the HUD and the ribbon
-- configured()        run as the window opens or closes
-- closing()           run first as it closes
-- guidedSetup(), resetDefaults()    open the guided setup, and the dialog of Reset HUD
function optionswindow.create(root, deps)
  local saved = deps.saved
  -- What the window shows, as src/options/pageview takes it, and where it was as it closed, in pixels. Both are kept
  -- while the plugin runs, so that it opens as it closed.
  local showing = { page = "global", tabs = {}, parts = {}, lit = false }
  local position = nil
  -- The window and what is on it, all nil while it is closed.
  local window = nil -- the src/ui/popupwindow
  local markSidebar = nil -- marks the page shown in the src/options/modulelist
  local page = nil -- the src/options/pageview
  local popups = nil -- the src/options/rowpopups
  local dropList = nil -- the src/ui/picklist
  -- finder, copying, naming, starting and search: a src/options/finder, copydialog, namedialog, newprofile and
  -- searchbox.
  local dialogs = nil
  local sizer = nil -- the src/ui/slider of its size
  -- What saves the size its slider or a corner was let go at, as src/options/windowsize gives it, or nil. The next
  -- frame runs it and builds the window again, as what was let go goes with the window.
  local resizing = nil
  -- Whether a setting changed since the last frame.
  local changed = false
  -- Whether what is drawn is out of date, and what the game said as it was drawn.
  local stale, drawnFrom = false, nil
  local w = {}

  -- What every page is given, whichever profile it is made over.
  local shared
  shared = setmetatable({
    catalog = catalog.rows,
    style = deps.tracker.style,
    readingItems = function()
      return not shared.items.done()
    end,
    ability = function(key)
      return deps.tracker.tiles({ key }, NO_SLOTS)[1]
    end,
    open = function(...)
      page.show(...)
    end,
    pick = function(icon)
      page.pick(icon)
    end,
    refuse = function(why)
      page.refuse(why)
    end,
    find = function(what)
      dialogs.finder.open(what)
    end,
    name = function(...)
      dialogs.naming.open(...)
    end,
    newProfile = function()
      dialogs.starting.open()
    end,
  }, { __index = deps })

  -- What the game says that a page can show, as one string.
  local function gameState()
    local versions = ("%d %d %d"):format(deps.unlocks.version(), saved.buffsVersion(), saved.hiddenNpcCount())
    return ("%s %s %s %s"):format(shared.style(), deps.targetDocked(), deps.groupSize(), versions)
  end

  -- Marks the page shown in the sidebar, with the modules that are on and the profile in use.
  local function showSidebar()
    local profiles = saved.profiles()
    markSidebar(showing.page, profiles.name(profiles.active()))
  end

  local function redraw()
    stale, drawnFrom = false, gameState()
    showSidebar()
    page.redraw()
    popups.redraw()
    dropList.redraw()
  end

  -- Forgets the window and all on it. A list's scrollbar, a held colour and the slider reach past it, so those are
  -- closed first.
  local function forget()
    if sizer ~= nil then
      sizer.close()
    end
    if page ~= nil then
      page.close()
      popups.close()
      dropList.close()
      for _, dialog in pairs(dialogs) do
        dialog.close()
      end
    end
    window, markSidebar, page, popups, dropList, dialogs, sizer = nil, nil, nil, nil, nil, nil, nil
    resizing = nil
  end

  -- Runs as the window closes, before it is destroyed.
  local function closing()
    deps.closing()
    position = window.position()
    forget()
    if changed then
      changed = false
      deps.refresh()
    end
    deps.configured()
  end

  local function resized(save)
    resizing = save
  end

  local function build()
    local size = windowsize.of(root, saved)
    local bodyH, folded = size.h - FOOTER_H, size.sidebar == 0
    shared.items = shared.items or itemindex.create(deps.readItem, ITEM_LAST)
    window = popupwindow.create(root, "RuneUI", size.frameW, size.frameH, closing, {
      position = position,
      scale = size.percent / 100,
      aside = size.asideW,
      resize = windowsize.corners(root, size, saved, resized),
    })
    sizer = windowsize.slider(root, window.aside, size, saved, window.position, resized)
    local content = window.content
    -- A list that opens over what is under it is built after that, so the footer comes before the page.
    footer(content, size, w.close, deps)
    -- A layer over all of it, for popups, over those made before it.
    local function over()
      local layer = draw.new(ui.Layer, content)
      draw.size(layer, size.w, size.h)
      return layer
    end
    local ctx = context.create(saved, shared, function()
      changed = true
    end)
    local groups, byID = pages.create(ctx)
    local pageLayer, sidebar = draw.new(ui.Layer, content), draw.new(ui.Layer, content)
    draw.size(pageLayer, size.w, bodyH)
    draw.size(sidebar, folded and size.w or size.sidebar, folded and tabstrip.H or bodyH)
    -- The search is as wide as a control, or what is left beside the box that names the page.
    local searchW = folded and grid.COLUMN_W - PAGES_W - grid.GAP or controls.W
    -- What the search finds lists over the page and under every other popup.
    dialogs = {
      search = searchbox.create(over(), content, size, searchW, groups, function(...)
        page.show(...)
      end, function()
        page.cancel()
      end),
    }
    popups = rowpopups.create(over(), size.w, size.h, saved, function()
      changed = true
    end)
    dropList = picklist.create(over(), size)
    dialogs.finder = finder.create(over(), size)
    dialogs.copying = copydialog.create(over(), size)
    dialogs.naming = namedialog.create(over(), size)
    dialogs.starting = newprofile.create(over(), size, saved, deps.reloadAll)
    local function turn(id)
      page.show(id)
    end
    if folded then
      markSidebar = modulelist.fold(sidebar, grid.PAD, PAGES_W, groups, dropList.open, turn)
    else
      markSidebar = modulelist.create(sidebar, bodyH, groups, function(box)
        local profiles = saved.profiles()
        dropList.open(box, partlists.profiles(profiles), { chosen = profiles.active(), pick = ctx.pickProfile })
      end, turn)
    end
    if byID[showing.page] == nil then
      pageview.turn(showing, "global")
    end
    local top = folded and tabstrip.H or 0
    page = pageview.create(pageLayer, size.sidebar, top, size.w - size.sidebar, bodyH - top, {
      showing = showing,
      byID = byID,
      ctx = ctx,
      shared = shared,
      popups = popups,
      dropList = dropList,
      finder = dialogs.finder,
      copying = dialogs.copying,
      shown = showSidebar,
    })
    redraw()
  end

  -- Builds the window on what it is showing. An open one is closed first.
  local function reopen()
    w.close()
    local ok, whole = pcall(draw.whole, build)
    if not ok or not whole then
      log("cannot open the options window:", ok and "the plugin layer has no ids left" or whole)
      w.destroy()
      return
    end
    deps.configured()
  end

  -- Opens the window on the page called pageID, or on the one it last showed, on that page's tab called tabID, or on
  -- the one it last showed, and on that tab's part called partID, when given. An open one is built again, so it comes
  -- to the front with its popups over it.
  function w.open(pageID, tabID, partID)
    pageview.turn(showing, pageID or showing.page, tabID, partID)
    reopen()
  end

  function w.close()
    if window ~= nil then
      window.close()
    end
  end

  -- Frees the window without saving where it sat or running anything.
  function w.destroy()
    local open = window
    forget()
    if open ~= nil then
      open.destroy()
    end
  end

  function w.isOpen()
    return window ~= nil
  end

  -- Draws the page again on the next frame, after a change from outside the window.
  function w.redraw()
    stale = true
  end

  -- Runs each time the HUD is redrawn. Draws the page again when what the game says for it changed.
  function w.checkPage()
    if window ~= nil and (gameState() ~= drawnFrom or page.outdated()) then
      stale = true
    end
  end

  -- Builds the window again at the size it was let go at.
  local function resize()
    local save = resizing
    w.close()
    position = save()
    reopen()
  end

  -- Runs every frame. A change is drawn here, however many settings it was made of. The items read so far go once the
  -- window is closed, but not as it is built again, which takes no frame.
  function w.frame()
    if window == nil then
      shared.items = nil
      return
    end
    if resizing ~= nil then
      resize()
      return
    end
    page.frame()
    popups.frame()
    dialogs.finder.frame()
    dialogs.naming.frame()
    if changed then
      changed, stale = false, true
      deps.refresh()
    end
    if stale then
      redraw()
    end
    if ITEM_PAGES[showing.page] and shared.readingItems() then
      shared.items.step(ITEM_BATCH)
    end
    -- Last, as a profile made here builds the window again.
    dialogs.starting.frame()
  end

  function w.closePopups()
    if window ~= nil then
      popups.close()
      dropList.close()
    end
  end

  -- Closes the popup on top, or the window when none is open.
  function w.escape()
    if window == nil then
      return
    end
    local over = { dialogs.starting, dialogs.naming, dialogs.copying, dialogs.finder, dropList, dialogs.search }
    for _, open in ipairs(over) do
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
