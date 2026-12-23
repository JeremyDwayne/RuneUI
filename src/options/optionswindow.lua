-- The options window: a src/ui/popupwindow with a Profile dropdown over a src/options/pagenav list of pages,
-- src/options/pageset's pages beside it and a footer.
local appearancepage = require("src/options/appearancepage")
local barspage = require("src/options/barspage")
local buffspage = require("src/options/buffspage")
local catalog = require("src/data/catalog")
local controls = require("src/ui/controls")
local cooldownpage = require("src/options/cooldownpage")
local draw = require("src/ui/draw")
local framespage = require("src/options/framespage")
local iconsearch = require("src/options/iconsearch")
local itemindex = require("src/options/itemindex")
local nameplatespage = require("src/options/nameplatespage")
local pagenav = require("src/options/pagenav")
local pageset = require("src/options/pageset")
local partypage = require("src/options/partypage")
local popupwindow = require("src/ui/popupwindow")
local profilepage = require("src/options/profilepage")
local stylepage = require("src/options/stylepage")

local optionswindow = {}

local rect = draw.rect
local COLOURS = draw.WINDOW

-- The list of pages' width.
local NAV_W = 184
local WIDTH = 900 + NAV_W
local HEIGHT = 680
-- The window's content sits inside its border under its title bar. The list of pages runs down its left above
-- the footer, and each page fills the rest.
local CONTENT_X = popupwindow.BORDER
local CONTENT_Y = popupwindow.TITLE_H
local CONTENT_W = WIDTH - 2 * CONTENT_X
local CONTENT_H = HEIGHT - CONTENT_Y - CONTENT_X
local FOOTER = 46
-- The profile part above the list of pages: its heading and dropdown.
local PROFILE_H = 68
local PROFILE_PAD = 6
local PAGE_X = CONTENT_X + NAV_W
local PAGE_Y = CONTENT_Y
local PAGE_W = CONTENT_W - NAV_W
local PAGE_H = CONTENT_H - FOOTER
local BUTTON_H = 28
-- The gap between the footer's buttons and at the window's edge.
local FOOTER_GAP = 12
-- The action bar slots an ability's model is built with on the Buffs page: none, as its keybind is not shown.
local NO_SLOTS = {}
-- The highest item id the searches read, and how many it reads a frame while the window is open.
local ITEM_LAST = 100000
local ITEM_BATCH = 300
-- The pages in the order the sidebar lists them, a heading over the first of each group, each as src/options/pageset
-- takes it.
local WHOLE, PARTS, GAME = "Whole HUD", "Parts of the HUD", "Game interfaces"
local PAGES = {
  { id = "profiles", label = "Manage profiles", create = profilepage.create },
  -- A window of its own, which deps.guidedSetup opens in place of this one.
  { id = "setup", label = "Guided setup" },
  { id = "appearance", label = "Style", group = WHOLE, create = stylepage.create },
  { id = "frames", label = "Player and target", group = PARTS, create = framespage.create },
  { id = "party", label = "Party", group = PARTS, create = partypage.create },
  { id = "cooldowns", label = "Cooldown manager", group = PARTS, create = cooldownpage.create },
  { id = "bars", label = "Resource bars", group = PARTS, create = barspage.create },
  { id = "buffs", label = "Buffs", group = PARTS, create = buffspage.create },
  { id = "nameplates", label = "Nameplates", group = PARTS, create = nameplatespage.create },
  { id = "meter", label = "Damage meter", group = PARTS, create = appearancepage.meter, settings = true },
  { id = "windows", label = "Windows", group = GAME, create = appearancepage.windows, settings = true },
  { id = "actionbars", label = "Action bars", group = GAME, create = appearancepage.actionBars, settings = true },
}

-- The profile part at content's top left: a heading and a dropdown that runs onPick(id). Returns what lists the
-- profiles again.
local function profilePart(content, profiles, onPick)
  local part = draw.new(ui.Layer, content)
  draw.size(part, NAV_W, PROFILE_H)
  rect(part, COLOURS.sidebar, 0, 0, NAV_W, PROFILE_H)
  rect(part, COLOURS.line, NAV_W - 1, 0, 1, PROFILE_H)
  local heading = draw.windowText(part, draw.FONTS.small, ui.AlignMode.TOPLEFT, PROFILE_PAD + 6, 12, NAV_W, 16)
  draw.set(heading, "content", "Profile")
  draw.set(heading, "rgb", COLOURS.accent)
  local dropdown = controls.dropdown(part, PROFILE_PAD, 34, NAV_W - 2 * PROFILE_PAD - 1, BUTTON_H, onPick)
  local function show()
    dropdown.show(profiles.list(), profiles.active())
  end
  show()
  return show
end

-- The window on root, which builds as it opens and is destroyed as it closes, as every plugin on root's layer shares
-- its 4096 dynamic ids. One whose build is refused logs and stays closed. deps: what src/options/options and its
-- pages take, with refresh() redrawing the HUD and ribbon, edit(), guidedSetup(), pickProfile(id), confirm(opts),
-- resetPositions() and resetDefaults(), run from its pages, their list and footer, and closing(), run first as it
-- closes.
function optionswindow.create(root, deps)
  local saved = deps.saved
  -- Every named item for the icon search, and the wearable ones for the Buffs search, built a batch a frame from the
  -- window's first open.
  local items = nil
  -- The popup window, its list's show(id), what lists the profiles again, its src/options/pageset pages and the icons'
  -- tooltip while it is open, nil otherwise.
  local window, showNav, showProfiles, pages, tooltip
  local currentPage = "appearance"
  local isOpen = false
  -- Where the window last sat, { x, y }, and what src/options/pageset keeps of each page, kept while the plugin runs
  -- so the window opens as it closed.
  local windowAt = nil
  local states = {}
  local w = {}
  -- The worn weapon's combat style as the page shown was last drawn.
  local drawnStyle = nil

  local function showPage(pageID)
    currentPage, drawnStyle = pageID, deps.tracker.style()
    showNav(pageID)
    pages.show(pageID)
  end

  -- What the pages take: deps, and what the window adds to them.
  local function pageDeps()
    return setmetatable({
      tooltip = tooltip,
      profileMoved = function()
        showProfiles()
        deps.refresh()
      end,
      -- The screen position of the point x, y on the page shown.
      toScreen = function(x, y)
        return window.root.x + PAGE_X + x, window.root.y + PAGE_Y + y
      end,
      -- How wide the bars of a resource bar or aura row draw, or nil for a custom buff group with no buffs, which has
      -- no element.
      widthOf = function(name)
        return deps.elements[name] and deps.elements[name].width()
      end,
      -- An ability's { name, icon }.
      ability = function(key)
        return deps.tracker.tiles({ key }, NO_SLOTS)[1]
      end,
      catalog = catalog.rows,
      items = function()
        return items and items.rows() or {}
      end,
      readingItems = function()
        return items ~= nil and not items.done()
      end,
      findIcons = function(query)
        return iconsearch.find(query, deps.book.names(), catalog.rows, items)
      end,
    }, { __index = deps })
  end

  -- Destroys the tooltip, which sits on root, and forgets the window and its pages.
  local function forget()
    if tooltip ~= nil then
      tooltip.destroy()
    end
    -- A page's scrollbars hold a grab area on root, which destroying the window does not reach.
    if pages ~= nil then
      pages.destroy()
    end
    window, showNav, showProfiles, pages, tooltip = nil, nil, nil, nil, nil
  end

  -- Runs as the window closes, before it is destroyed.
  local function closing()
    deps.closing()
    pages.close()
    windowAt = window.at()
    forget()
    isOpen = false
    deps.configured()
  end

  local function build()
    window = popupwindow.create(root, "RuneUI", WIDTH, HEIGHT, closing, windowAt)
    local content = window.content
    local nav = draw.new(ui.Layer, content)
    draw.pos(nav, 0, PROFILE_H)
    draw.size(nav, NAV_W, PAGE_H - PROFILE_H)
    showNav = pagenav.create(nav, NAV_W, PAGE_H - PROFILE_H, PAGES, function(pageID)
      if pageID == "setup" then
        deps.guidedSetup()
      else
        showPage(pageID)
      end
    end)
    tooltip = deps.view.tooltip(root)

    local x = CONTENT_W - FOOTER_GAP
    for _, button in ipairs({
      { "Done", 90, w.close },
      { "Reset positions", 150, deps.resetPositions },
      { "Reset defaults", 150, deps.resetDefaults },
      { "Edit mode", 110, deps.edit },
    }) do
      local label, buttonW, onClick = table.unpack(button)
      x = x - buttonW
      controls.gameButton(content, label, x, CONTENT_H - (FOOTER + BUTTON_H) // 2, buttonW, BUTTON_H, onClick)
      x = x - FOOTER_GAP
    end
    -- Built after the footer and the list of pages, so a dropdown's open list draws over them.
    pages = pageset.create(content, NAV_W, PAGE_W, PAGE_H, PAGES, pageDeps(), states)
    showProfiles = profilePart(content, saved.profiles(), deps.pickProfile)
    pages.build(currentPage)
  end

  -- Opens the window on the page whose id is pageID, or on the page it last showed, Style at first.
  function w.open(pageID)
    currentPage = pageID or currentPage
    -- An open window is built again, so its popups and tooltip stay over it as it comes to the front.
    w.close()
    draw.refused()
    local ok, err = pcall(build)
    if not ok or draw.refused() then
      log("cannot open the options window:", ok and "the plugin layer has no ids left" or err)
      w.destroy()
      return
    end
    isOpen = true
    if items == nil and deps.readItem ~= nil then
      items = itemindex.create(deps.readItem, ITEM_LAST)
    end
    deps.configured()
    showPage(currentPage)
  end

  function w.close()
    if window ~= nil then
      window.close()
    end
  end

  -- Frees the window without saving where it sat or running anything.
  function w.destroy()
    if window ~= nil then
      window.destroy()
    end
    forget()
    isOpen = false
  end

  function w.isOpen()
    return isOpen
  end

  -- Shows the page again after a change from outside the window.
  function w.redraw()
    if isOpen then
      showPage(currentPage)
    end
  end

  -- Runs each server tick.
  function w.tick()
    if not isOpen then
      return
    end
    local worn = deps.tracker.style()
    if worn ~= drawnStyle then
      drawnStyle = worn
      pages.restyle()
    end
    pages.tick()
  end

  function w.menuEntries(e, add)
    if isOpen then
      pages.menuEntries(e, add)
    end
  end

  -- Runs every frame. A page returns before reading the mouse unless a press is held.
  function w.follow()
    if window == nil then
      return
    end
    pages.follow()
    if items ~= nil and not items.done() then
      items.step(ITEM_BATCH)
    end
    window.follow()
  end

  function w.closePopups()
    if pages ~= nil then
      pages.closePopups()
    end
  end

  -- Puts a dragged window back where the drag began. Returns whether one was held.
  function w.cancel()
    return window ~= nil and window.cancel()
  end

  -- Closes the page's popups, or the window when none is open.
  function w.escape()
    if pages ~= nil and pages.popupOpen() then
      pages.closePopups()
    else
      w.close()
    end
  end

  return w
end

return optionswindow
