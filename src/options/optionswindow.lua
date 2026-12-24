-- The options window: a src/ui/popupwindow with the src/options/modulelist of pages down its left, the
-- src/options/pageview of the one picked beside it and a footer of buttons, under the popups they open.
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
local pages = require("src/options/pages")
local pageview = require("src/options/pageview")
local picklist = require("src/ui/picklist")
local popupwindow = require("src/ui/popupwindow")
local rowpopups = require("src/options/rowpopups")
local searchbox = require("src/options/searchbox")

local optionswindow = {}

-- The size inside the frame: the sidebar beside a page, over the footer.
local LIST_W, FOOTER_H = modulelist.W, 36
local W, H = LIST_W + grid.W + 2 * grid.PAD, 584
local BODY_H = H - FOOTER_H
local WIDTH, HEIGHT = W + 2 * popupwindow.BORDER, H + popupwindow.TITLE_H + popupwindow.BORDER
-- The highest item id the searches read, and how many they read a frame while the window is open.
local ITEM_LAST, ITEM_BATCH = 100000, 300
-- The action bar slots an ability is drawn with where only its name and icon show.
local NO_SLOTS = {}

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
  -- What the window shows, as src/options/pageview takes it, and where it was as it closed. Both are kept while the
  -- plugin runs, so that it opens as it closed.
  local showing = { page = "global", tabs = {}, parts = {}, lit = false }
  local position = nil
  local items = itemindex.create(deps.readItem, ITEM_LAST)
  -- The window and what is on it, all nil while it is closed.
  local window = nil -- the src/ui/popupwindow
  local markSidebar = nil -- marks the page shown in the src/options/modulelist
  local page = nil -- the src/options/pageview
  local popups = nil -- the src/options/rowpopups
  local dropList = nil -- the src/ui/picklist
  local dialogs = nil -- finder, copying, naming and search: a src/options/finder, copydialog, namedialog and searchbox
  -- Whether a setting changed since the last frame.
  local changed = false
  -- Whether what is drawn is out of date, and what the game said as it was drawn.
  local stale, drawnFrom = false, nil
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
      page.show(...)
    end,
    pick = function(icon)
      page.pick(icon)
    end,
    find = function(what)
      dialogs.finder.open(what)
    end,
    name = function(...)
      dialogs.naming.open(...)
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
  end

  -- Forgets the window and all on it. A list's scrollbar and a held colour reach past it, so those are closed first.
  local function forget()
    if page ~= nil then
      page.close()
      popups.close()
      dropList.close()
      for _, dialog in pairs(dialogs) do
        dialog.close()
      end
    end
    window, markSidebar, page, popups, dropList, dialogs = nil, nil, nil, nil, nil, nil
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

  -- Under the sidebar's rows a button for the setup, and under the page's last column the rest.
  local function footer(content)
    local y, setupW = BODY_H + (FOOTER_H - controls.H) // 2, modulelist.ROW_W
    controls.button(content, "Guided setup", modulelist.PAD, y, setupW, controls.H, "dark", deps.guidedSetup)
    controls.buttonLine(content, W - grid.PAD, y, {
      { label = "Done", press = w.close },
      { label = "Reset HUD", press = deps.resetDefaults },
      {
        label = "Edit mode",
        press = function()
          deps.edit()
        end,
      },
    })
  end

  -- A layer over all of the window's content, for popups, over those made before it.
  local function over(content)
    local layer = draw.new(ui.Layer, content)
    draw.size(layer, W, H)
    return layer
  end

  local function build()
    window = popupwindow.create(root, "RuneUI", WIDTH, HEIGHT, closing, position)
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
    -- What the search finds lists over the page and under every other popup.
    dialogs = {
      search = searchbox.create(over(content), content, W - grid.PAD, groups, function(...)
        page.show(...)
      end, function()
        page.cancel()
      end),
    }
    popups = rowpopups.create(over(content), W, H, saved, function()
      changed = true
    end)
    dropList = picklist.create(over(content))
    dialogs.finder = finder.create(over(content))
    dialogs.copying = copydialog.create(over(content))
    dialogs.naming = namedialog.create(over(content))
    markSidebar = modulelist.create(sidebar, BODY_H, groups, function(box)
      page.listProfiles(box)
    end, function(id)
      page.show(id)
    end)
    page = pageview.create(pageLayer, LIST_W, W - LIST_W, BODY_H, {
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
    page.show(byID[showing.page] and showing.page or "global")
    redraw()
  end

  -- Opens the window on the page called pageID, or on the one it last showed. An open one is built again, so it comes
  -- to the front with its popups over it.
  function w.open(pageID)
    showing.page = pageID or showing.page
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

  -- Runs every frame. A change is drawn here, however many settings it was made of. The rest returns before reading the
  -- mouse unless something is held.
  function w.follow()
    if window == nil then
      return
    end
    window.follow()
    page.follow()
    popups.follow()
    dropList.follow()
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
    return window ~= nil and (window.cancel() or dropList.cancel() or popups.cancel() or page.cancel())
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
    for _, open in ipairs({ dialogs.naming, dialogs.copying, dialogs.finder, dropList, dialogs.search }) do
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
