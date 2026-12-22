-- The options window and the src/ribbon panel that opens it: a src/popupwindow with a Profile dropdown over a
-- src/pagenav list of pages down its left side, the src/profilepage Manage profiles page, the src/appearancepage
-- Style page, the src/barspage Bars page, the src/cooldownpage Cooldown manager, the src/buffspage Buffs
-- page, the src/partypage Party page, and a footer with Edit mode into src/editmode, Reset defaults, Reset
-- positions and Done.
local appearancepage = require("src/appearancepage")
local barspage = require("src/barspage")
local buffspage = require("src/buffspage")
local catalog = require("src/catalog")
local controls = require("src/controls")
local cooldownpage = require("src/cooldownpage")
local draw = require("src/draw")
local editmode = require("src/editmode")
local iconsearch = require("src/iconsearch")
local itemindex = require("src/itemindex")
local pagenav = require("src/pagenav")
local partypage = require("src/partypage")
local popupwindow = require("src/popupwindow")
local profilepage = require("src/profilepage")
local ribbon = require("src/ribbon")
local templates = require("src/templates")

local options = {}

local rect = draw.rect
local hitArea = draw.hitArea
local on = draw.on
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
-- Footer game buttons from the right with their widths, and the gap between them and at the window's edge.
local FOOTER_BUTTONS = { { "Done", 90 }, { "Reset positions", 150 }, { "Reset defaults", 150 }, { "Edit mode", 110 } }
local FOOTER_GAP = 12
-- The action bar slots an ability's model is built with on the Buffs page: none, as its keybind is not shown.
local NO_SLOTS = {}
local BUTTON_H = 28
-- deps: { saved = src/settings, tracker = src/cooldowns tracker, elements = src/view elements by name,
-- view = src/view, book = src/abilitybook, cooldown(struct) reading an ability's cooldown in seconds, room(tiles)
-- saying whether the game has room for that many more cooldown tiles, auraInfo(sprite) naming an aura icon,
-- describe(struct) reading a struct's description, windows = function returning the game windows the Windows page
-- lists, each { name, label }, refresh = function redrawing the HUD, configured = function run as the window or edit
-- mode opens or closes, profileChanged = function redrawing the HUD from a profile just put in use, escape =
-- optional function run first on Esc, returning true when a popup above the window took the key, history = function
-- opening the fight history, run from the Damage meter page, typed = optional function counting the characters typed
-- into chat and not sent; edit mode's nudge keys do nothing while it is above 0 or the window is open, readItem =
-- optional function giving an item id's name and whether it can be worn, for src/itemindex }.
-- Returns { placeAll, open, editing, edit, flip, menuEntries, redrawPage, configuring, stackStyle, shutdown }; placeAll
-- places the HUD and edit mode's overlays from the saved positions and anchors, open(pageID) opens the window on that
-- page, editing says whether edit mode is open, edit enters it, flip(switch) flips a ribbon switch, menuEntries adds
-- the right click menu's entries over the shown page's icon, redrawPage redraws the Buffs page while it is shown, each
-- server tick, configuring says whether the window or edit mode is open, and stackStyle whose stack bars edit mode
-- shows. Every plugin on the plugin layer shares its 4096 dynamic ids, so the window builds as it opens, with the Style
-- page, each other page builds on the first visit to it, and closing destroys them all. A window whose build is refused
-- logs and stays closed.
-- The highest item id the searches read, and how many it reads a frame while the window is open.
local ITEM_LAST = 100000
local ITEM_BATCH = 300

function options.create(root, deps)
  local saved = deps.saved
  -- Every named item for the icon search, and the wearable ones for the Buffs search, built a batch a frame from the
  -- window's first open.
  local items = nil
  local tracker = deps.tracker
  local elements = deps.elements
  local configured = deps.configured
  -- Redraws the ribbon panel's switches, once the client has built it.
  local showRibbon = function() end

  -- Redraws the HUD and the ribbon's switches after a page saves a change.
  local function refresh()
    deps.refresh()
    showRibbon()
  end

  -- The window, its list's show(id), each page's layer by id and the Buffs tooltip while the window is open, nil
  -- otherwise, and each page's module by id once built in the window's life.
  local window, showNav, pageLayers, buffsTooltip
  local pages = {}
  local currentPage = nil
  local windowOpen = false
  -- Where the window last sat, { x, y }, and each settings page's last scroll by id, kept while the plugin runs so
  -- the window opens as it closed.
  local windowAt = nil
  local scrolls = {}

  -- What the Style page and the others src/appearancepage builds take.
  local function settingsDeps()
    return {
      saved = saved,
      view = deps.view,
      tooltip = buffsTooltip,
      auraInfo = deps.auraInfo,
      tracker = tracker,
      refresh = refresh,
      history = deps.history,
    }
  end

  local function open(page)
    page.open()
  end

  -- The screen position of the point px, py on the page shown.
  local function toScreen(px, py)
    return window.root.x + PAGE_X + px, window.root.y + PAGE_Y + py
  end

  -- The pages. build(layer) builds one on its layer, once per window, and show(page), when given, redraws it as
  -- it is chosen. A settings page is a src/appearancepage page, whose scrollbar drag cancel ends.
  -- Set under Profiles below: the profile picked on a list, to put in use next frame, and what a switch and the
  -- Delete confirm run.
  local pickedProfile, profileSwitched, confirmFor
  -- Closes the window for edit mode, whose Done opens it again. Set under Edit mode below.
  local editFromWindow
  local PAGE_LIST = {
    {
      id = "profiles",
      label = "Manage profiles",
      build = function(layer)
        return profilepage.create(layer, PAGE_W, PAGE_H, {
          saved = saved,
          pick = function(id)
            pickedProfile = id
          end,
          switched = profileSwitched,
          changed = refresh,
          confirm = confirmFor,
        })
      end,
      show = function(page)
        page.redraw()
      end,
    },
    {
      id = "appearance",
      label = "Style",
      settings = true,
      build = function(layer)
        return appearancepage.create(layer, PAGE_W, PAGE_H, settingsDeps())
      end,
      show = open,
    },
    {
      id = "cooldowns",
      label = "Cooldown manager",
      build = function(layer)
        local page = cooldownpage.create(layer, PAGE_W, PAGE_H, {
          saved = saved,
          tracker = tracker,
          book = deps.book,
          view = deps.view,
          tooltip = buffsTooltip,
          toScreen = toScreen,
          describe = deps.describe,
          cooldown = deps.cooldown,
          findIcons = function(query)
            return iconsearch.find(query, deps.book.rows(), catalog.rows, items)
          end,
          readingItems = function()
            return items ~= nil and not items.done()
          end,
          room = deps.room,
          refresh = refresh,
        })
        page.open()
        return page
      end,
      show = function(page)
        page.rebuild()
      end,
    },
    {
      id = "buffs",
      label = "Buffs",
      build = function(layer)
        return buffspage.create(layer, PAGE_W, PAGE_H, {
          saved = saved,
          room = deps.room,
          info = deps.auraInfo,
          ability = function(key)
            return tracker.tiles({ key }, NO_SLOTS)[1]
          end,
          wielded = tracker.style,
          catalog = catalog.rows,
          items = function()
            return items and items.rows() or {}
          end,
          describe = deps.describe,
          tooltip = buffsTooltip,
          toScreen = toScreen,
          refresh = refresh,
        })
      end,
      show = function(page)
        page.redraw()
      end,
    },
    {
      id = "bars",
      label = "Bars",
      build = function(layer)
        return barspage.create(layer, PAGE_W, PAGE_H, {
          saved = saved,
          tracker = tracker,
          view = deps.view,
          refresh = refresh,
          widthOf = function(name)
            return elements[name].width()
          end,
          edit = editFromWindow,
        })
      end,
      show = open,
    },
    {
      id = "nameplates",
      label = "Nameplates",
      settings = true,
      build = function(layer)
        return appearancepage.nameplates(layer, PAGE_W, PAGE_H, settingsDeps())
      end,
      show = open,
    },
    {
      id = "party",
      label = "Party",
      build = function(layer)
        return partypage.create(layer, PAGE_W, PAGE_H, {
          saved = saved,
          tracker = tracker,
          view = deps.view,
          refresh = refresh,
        })
      end,
      show = open,
    },
    {
      id = "meter",
      label = "Damage meter",
      settings = true,
      build = function(layer)
        return appearancepage.meter(layer, PAGE_W, PAGE_H, settingsDeps())
      end,
      show = open,
    },
    {
      id = "windows",
      label = "Windows",
      settings = true,
      build = function(layer)
        local pageDeps = settingsDeps()
        pageDeps.windows = deps.windows
        return appearancepage.windows(layer, PAGE_W, PAGE_H, pageDeps)
      end,
      show = open,
    },
    {
      id = "actionbars",
      label = "Action bars",
      settings = true,
      build = function(layer)
        return appearancepage.actionBars(layer, PAGE_W, PAGE_H, settingsDeps())
      end,
      show = open,
    },
    {
      id = "hidden",
      label = "Hidden interfaces",
      settings = true,
      build = function(layer)
        return appearancepage.hidden(layer, PAGE_W, PAGE_H, settingsDeps())
      end,
      show = open,
    },
  }
  local PAGES = {}
  for _, entry in ipairs(PAGE_LIST) do
    PAGES[entry.id] = entry
  end
  -- The list of pages' groups, each { label, pages = { { id, label } } } in list order.
  local NAV_GROUPS = {}
  for i, group in ipairs({
    { pages = { "profiles" } },
    {
      label = "RuneUI HUD",
      pages = { "appearance", "bars", "nameplates", "cooldowns", "buffs", "party", "meter" },
    },
    { label = "Game interfaces", pages = { "windows", "actionbars", "hidden" } },
  }) do
    NAV_GROUPS[i] = { label = group.label, pages = {} }
    for j, pageID in ipairs(group.pages) do
      NAV_GROUPS[i].pages[j] = { id = pageID, label = PAGES[pageID].label }
    end
  end

  -- Builds page pageID on its layer unless it is built.
  local function buildPage(pageID)
    if pages[pageID] == nil then
      pages[pageID] = PAGES[pageID].build(pageLayers[pageID])
      if scrolls[pageID] ~= nil then
        pages[pageID].scrollTo(scrolls[pageID])
      end
    end
  end

  -- Closes the popups of every built page, as a click on a page's background or Esc does.
  local function closePopups()
    if pages.buffs ~= nil then
      pages.buffs.close()
    end
    for id, page in pairs(pages) do
      if page.closePopups ~= nil then
        page.closePopups()
      elseif PAGES[id].settings then
        page.closePopup()
      end
    end
  end

  -- Whether a built page shows a popup.
  local function popupOpen()
    for _, page in pairs(pages) do
      if page.popupOpen ~= nil and page.popupOpen() then
        return true
      end
    end
    return false
  end

  -- Shows page pageID, building it on its first visit, and hides the rest.
  local function showPage(pageID)
    buildPage(pageID)
    closePopups()
    currentPage = pageID
    for id, layer in pairs(pageLayers) do
      draw.set(layer, "hidden", id ~= pageID)
    end
    showNav(pageID)
    local show = PAGES[pageID].show
    if show ~= nil then
      show(pages[pageID])
    end
  end

  -- Edit mode ----------------------------------------------------------------------------------------

  local resetPositions, resetDefaults, openWindow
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
      elements = elements,
      -- The window's own fields take typed keys too, so nudging waits while it is open.
      typed = function()
        return (windowOpen and 1 or 0) + (deps.typed and deps.typed() or 0)
      end,
      view = deps.view,
      label = function(name)
        local group = saved.group(name) or saved.buffGroup(name)
        return group and group.title
      end,
      reset = function()
        resetPositions()
      end,
      done = function()
        if back then
          openWindow()
        end
      end,
      changed = function()
        if not editing() then
          editMode = nil
        end
        configured()
        deps.refresh()
      end,
      style = deps.tracker.style,
      stackAway = deps.stackAway,
      refresh = deps.refresh,
    })
    editMode.open()
  end

  function editFromWindow()
    window.close()
    openEditMode(true)
  end

  -- Places the HUD from the saved positions and anchors, through edit mode while it is open so its overlays
  -- follow.
  local function placeAll()
    if editing() and editMode.stale() then
      openEditMode(returns)
    elseif editing() then
      editMode.placeAll()
    else
      deps.view.arrange(elements, saved.positions(), saved.anchors(), saved.homes())
    end
  end

  -- The open dialog, Reset positions, Reset defaults or a Manage profiles confirm, or nil. It sits over the screen, so
  -- edit mode's toolbar can open Reset positions too.
  local confirm = nil

  local function closeConfirm()
    if confirm ~= nil then
      confirm.destroy()
      confirm = nil
    end
  end

  -- Destroys the Buffs tooltip, which sits on root, and forgets the window and its pages.
  local function forgetWindow()
    if buffsTooltip ~= nil then
      buffsTooltip.destroy()
    end
    -- A page's scrollbars hold a grab area on root, which destroying the window does not reach.
    for _, page in pairs(pages) do
      if page.destroy ~= nil then
        page.destroy()
      end
    end
    window, showNav, pageLayers, buffsTooltip = nil, nil, nil, nil
    pages = {}
  end

  -- Runs as the window closes, before it is destroyed.
  local function closeWindow()
    closeConfirm()
    if pages.cooldowns ~= nil then
      pages.cooldowns.close()
    end
    for id, page in pairs(pages) do
      if PAGES[id].settings then
        page.cancel()
        scrolls[id] = page.scroll()
      end
    end
    closePopups()
    windowAt = window.at()
    forgetWindow()
    windowOpen = false
    configured()
  end

  function resetPositions()
    closePopups()
    closeConfirm()
    confirm = popupwindow.confirm(root, {
      title = "Reset positions?",
      body = "Every frame, bar, ability group and buff and debuff row goes back to its default spot, "
        .. "and every stack bar into the stack bars group. Your ability groups and settings stay.",
      cancelLabel = "Cancel",
      confirmLabel = "Reset positions",
      onConfirm = function()
        confirm = nil
        saved.resetPositions()
        placeAll()
      end,
      onCancel = function()
        confirm = nil
      end,
    })
  end

  -- Asks which src/templates template to put the profile in use back to, then writes it and builds the HUD and the
  -- window again from it.
  function resetDefaults()
    closePopups()
    closeConfirm()
    local list = saved.profiles()
    confirm = popupwindow.choose(root, {
      title = "Reset " .. list.name(list.active()) .. "?",
      body = "Every setting in this profile goes back to the one you pick, the Buffs page lists included. Learned "
        .. "abilities stay.",
      choices = templates.LIST,
      cancelLabel = "Cancel",
      onPick = function(template)
        confirm = nil
        saved.resetDefaults(template)
        profileSwitched()
      end,
      onCancel = function()
        confirm = nil
      end,
    })
  end

  -- Profiles ------------------------------------------------------------------------------------------

  -- Redraws the HUD from the profile now in use, and builds the window again from it when it is open.
  function profileSwitched()
    deps.profileChanged()
    showRibbon()
    if windowOpen then
      window.close()
      openWindow()
    end
  end

  -- Puts profile id in use, as either Profile dropdown does.
  local function useProfile(id)
    if id ~= saved.profiles().active() then
      saved.useProfile(id)
      profileSwitched()
    end
  end

  -- Opens a confirm over the screen for the Manage profiles page.
  function confirmFor(opts)
    closeConfirm()
    local onConfirm = opts.onConfirm
    opts.onConfirm = function()
      confirm = nil
      onConfirm()
    end
    opts.onCancel = function()
      confirm = nil
    end
    confirm = popupwindow.confirm(root, opts)
  end

  -- Builds the profile part on parent: a heading and the dropdown.
  local function buildProfiles(parent)
    rect(parent, COLOURS.sidebar, 0, 0, NAV_W, PROFILE_H)
    rect(parent, COLOURS.line, NAV_W - 1, 0, 1, PROFILE_H)
    local heading = draw.windowText(parent, draw.FONTS.small, ui.AlignMode.TOPLEFT, PROFILE_PAD + 6, 12, NAV_W, 16)
    draw.set(heading, "content", "Profile")
    draw.set(heading, "rgb", COLOURS.accent)
    local innerW = NAV_W - 2 * PROFILE_PAD - 1
    local dropdown = controls.dropdown(parent, PROFILE_PAD, 34, innerW, BUTTON_H, function(id)
      pickedProfile = id
    end)
    dropdown.show(saved.profiles().list(), saved.profiles().active())
  end

  -- Window --------------------------------------------------------------------------------------------

  -- Builds the window, its list of pages, a layer per page, the footer and the Style page. Closing destroys it.
  local function build()
    window = popupwindow.create(root, "RuneUI", WIDTH, HEIGHT, closeWindow, windowAt)

    local nav = draw.new(ui.Layer, window.content)
    draw.pos(nav, 0, PROFILE_H)
    draw.size(nav, NAV_W, PAGE_H - PROFILE_H)
    showNav = pagenav.create(nav, NAV_W, PAGE_H - PROFILE_H, NAV_GROUPS, showPage)

    -- Each page is a layer beside the list, which the page's module draws on.
    pageLayers = {}
    for _, entry in ipairs(PAGE_LIST) do
      local page = draw.new(ui.Layer, window.content)
      draw.pos(page, NAV_W, 0)
      draw.size(page, PAGE_W, PAGE_H)
      -- A click on the page's background closes its popups. A settings page's backdrop takes the wheel instead.
      if not entry.settings then
        on(hitArea(rect(page, COLOURS.panel, 0, 0, PAGE_W, PAGE_H)), "ONCLICK", function()
          closePopups()
        end)
      end
      pageLayers[entry.id] = page
    end
    -- Built after the list of pages, so the dropdown's open list draws over it.
    local profilePart = draw.new(ui.Layer, window.content)
    draw.size(profilePart, NAV_W, PROFILE_H)
    buildProfiles(profilePart)
    buffsTooltip = deps.view.tooltip(root)

    -- Edit mode closes the window, which covers the HUD, and its toolbar's Done returns to the window.
    local footerActions = {
      Done = function()
        window.close()
      end,
      ["Reset positions"] = resetPositions,
      ["Reset defaults"] = resetDefaults,
      ["Edit mode"] = editFromWindow,
    }
    local footerX = CONTENT_W - FOOTER_GAP
    for _, button in ipairs(FOOTER_BUTTONS) do
      local label, w = button[1], button[2]
      footerX = footerX - w
      controls.gameButton(
        window.content,
        label,
        footerX,
        CONTENT_H - FOOTER + (FOOTER - BUTTON_H) // 2,
        w,
        BUTTON_H,
        footerActions[label]
      )
      footerX = footerX - FOOTER_GAP
    end
    buildPage("appearance")
  end

  -- Opens the window on the page whose id is pageID, or on the page it last showed, Style at first.
  function openWindow(pageID)
    -- An open window is built again, so its popups and tooltip stay over it as it comes to the front.
    if window ~= nil then
      window.close()
    end
    draw.refused()
    local ok, err = pcall(build)
    if not ok or draw.refused() then
      log("cannot open the options window:", ok and "the plugin layer has no ids left" or err)
      if window ~= nil then
        window.destroy()
      end
      forgetWindow()
      return
    end
    windowOpen = true
    if items == nil and deps.readItem ~= nil then
      items = itemindex.create(deps.readItem, ITEM_LAST)
    end
    configured()
    showPage(PAGES[pageID] and pageID or currentPage or "appearance")
  end

  -- Ticks ---------------------------------------------------------------------------------------------

  -- Puts a profile picked on the window's dropdown or list in use, and moves a drag with the cursor, on every rendered
  -- frame. Each page returns before reading the mouse unless a press is held, and no page is built while the
  -- window is closed.
  Event.Draw.Subscribe("runeuiOptions", function()
    if pickedProfile ~= nil then
      local id = pickedProfile
      pickedProfile = nil
      useProfile(id)
    end
    for _, page in pairs(pages) do
      page.follow()
    end
    if windowOpen and items ~= nil and not items.done() then
      items.step(ITEM_BATCH)
    end
    if window ~= nil then
      window.follow()
    end
    if confirm ~= nil then
      confirm.follow()
    end
  end)

  Event.KeyDown.Subscribe("runeuiOptions", function(e)
    if e.gameKey ~= GameKey.ESCAPE or (deps.escape ~= nil and deps.escape()) then
      return
    end
    -- Esc first puts a dragged window back.
    if (confirm ~= nil and confirm.cancel()) or (window ~= nil and window.cancel()) then
      return
    end
    if confirm ~= nil then
      closeConfirm()
    elseif editing() then
      editMode.escape()
    elseif popupOpen() then
      closePopups()
    elseif windowOpen then
      window.close()
    end
  end)

  -- Redraws the HUD and the open page after a ribbon switch saves.
  local function switched()
    deps.refresh()
    if windowOpen then
      showPage(currentPage)
    end
  end

  -- The client builds the ribbon's content layer afresh each time it opens, so the panel is built each time.
  Event.ContentLayerReady.Subscribe("runeuiRibbon", function(e)
    showRibbon = ribbon.create(e.component, {
      saved = saved,
      open = openWindow,
      useProfile = useProfile,
      changed = switched,
    })
  end)

  placeAll()

  return {
    placeAll = placeAll,
    open = openWindow,
    editing = editing,
    -- Enters edit mode from outside the window, closing the window first. Does nothing while editing.
    edit = function()
      if editing() then
        return
      end
      if windowOpen then
        window.close()
      end
      openEditMode(false)
    end,
    -- Flips one of ribbon.SWITCHES from outside the panel, as the minimap button's menu does.
    flip = function(switch)
      ribbon.flip(saved, switch)
      switched()
      showRibbon()
    end,
    -- Adds the right click menu's entries over the shown page's icon under the mouse to e through
    -- add(e, text, action, arg): Remove on the Buffs page and in the Cooldown manager, Bar colour on the Buffs page,
    -- and Change icon and Background colour in the Cooldown manager.
    menuEntries = function(e, add)
      local page = windowOpen and pages[currentPage] or nil
      if page ~= nil and page.menuEntries ~= nil then
        page.menuEntries(e, add)
      end
    end,
    redrawPage = function()
      if windowOpen and currentPage == "buffs" then
        pages.buffs.redraw()
      end
    end,
    configuring = function()
      return windowOpen or editing()
    end,
    -- The combat style whose stack bars edit mode is showing, or nil for the one in hand.
    stackStyle = function()
      return editing() and editMode.stackStyle() or nil
    end,
    shutdown = function()
      closeConfirm()
      if window ~= nil then
        window.destroy()
        forgetWindow()
      end
      if editMode ~= nil then
        editMode.destroy()
      end
    end,
  }
end

return options
