-- The options window, a src/popupwindow with a Profile dropdown over a src/pagenav list of pages, src/pageset's pages
-- beside it and a footer, with the src/ribbon panel that opens it and the src/editmode it opens.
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
local pageset = require("src/pageset")
local partypage = require("src/partypage")
local popupwindow = require("src/popupwindow")
local profilepage = require("src/profilepage")
local ribbon = require("src/ribbon")
local templates = require("src/templates")

local options = {}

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
-- Footer game buttons from the right with their widths, and the gap between them and at the window's edge.
local FOOTER_BUTTONS = { { "Done", 90 }, { "Reset positions", 150 }, { "Reset defaults", 150 }, { "Edit mode", 110 } }
local FOOTER_GAP = 12
-- The action bar slots an ability's model is built with on the Buffs page: none, as its keybind is not shown.
local NO_SLOTS = {}
local BUTTON_H = 28
-- The highest item id the searches read, and how many it reads a frame while the window is open.
local ITEM_LAST = 100000
local ITEM_BATCH = 300
-- The pages in the order the sidebar lists them, a heading over the first of each group, each as src/pageset takes it.
local HUD, GAME = "RuneUI HUD", "Game interfaces"
local PAGES = {
  { id = "profiles", label = "Manage profiles", create = profilepage.create },
  { id = "appearance", label = "Style", group = HUD, create = appearancepage.create, settings = true },
  { id = "bars", label = "Bars", group = HUD, create = barspage.create },
  { id = "nameplates", label = "Nameplates", group = HUD, create = appearancepage.nameplates, settings = true },
  { id = "cooldowns", label = "Cooldown manager", group = HUD, create = cooldownpage.create },
  { id = "buffs", label = "Buffs", group = HUD, create = buffspage.create },
  { id = "party", label = "Party", group = HUD, create = partypage.create },
  { id = "meter", label = "Damage meter", group = HUD, create = appearancepage.meter, settings = true },
  { id = "windows", label = "Windows", group = GAME, create = appearancepage.windows, settings = true },
  { id = "actionbars", label = "Action bars", group = GAME, create = appearancepage.actionBars, settings = true },
  { id = "hidden", label = "Hidden interfaces", group = GAME, create = appearancepage.hidden, settings = true },
}

-- Every plugin on the plugin layer shares its 4096 dynamic ids, so the window builds as it opens, each page builds on
-- its first visit, and closing destroys them all. A window whose build is refused logs and stays closed. deps is what
-- the pages take and { elements = src/view elements by name, configured(), run as the window or edit mode opens or
-- closes, profileChanged(), run after another profile is put in use, and optionally escape(), run first on Esc and
-- true when it took the key, typed(), how many characters wait in chat, and readItem for src/itemindex }.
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

  -- The window, its list's show(id), its src/pageset pages and the icons' tooltip while the window is open, nil
  -- otherwise.
  local window, showNav, pages, tooltip
  local currentPage = "appearance"
  local windowOpen = false
  -- Where the window last sat, { x, y }, and what src/pageset keeps of each page, kept while the plugin runs so the
  -- window opens as it closed.
  local windowAt = nil
  local states = {}
  -- Set under Profiles below: the profile picked on a list, to put in use next frame, and what a switch and the
  -- Delete confirm run.
  local pickedProfile, profileSwitched, confirmFor
  -- Closes the window for edit mode, whose Done opens it again. Set under Edit mode below.
  local editFromWindow

  local function pickProfile(id)
    pickedProfile = id
  end

  local function closePopups()
    if pages ~= nil then
      pages.closePopups()
    end
  end

  local function showPage(pageID)
    currentPage = pageID
    showNav(pageID)
    pages.show(pageID)
  end

  -- What the pages take: deps, and what the window adds to them.
  local function pageDeps()
    return setmetatable({
      refresh = refresh,
      tooltip = tooltip,
      -- The screen position of the point x, y on the page shown.
      toScreen = function(x, y)
        return window.root.x + PAGE_X + x, window.root.y + PAGE_Y + y
      end,
      widthOf = function(name)
        return elements[name].width()
      end,
      -- An ability's { name, icon }.
      ability = function(key)
        return tracker.tiles({ key }, NO_SLOTS)[1]
      end,
      catalog = catalog.rows,
      items = function()
        return items and items.rows() or {}
      end,
      readingItems = function()
        return items ~= nil and not items.done()
      end,
      findIcons = function(query)
        return iconsearch.find(query, deps.book.rows(), catalog.rows, items)
      end,
      edit = editFromWindow,
      pickProfile = pickProfile,
      profileSwitched = profileSwitched,
      confirm = confirmFor,
    }, { __index = deps })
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

  -- Destroys the tooltip, which sits on root, and forgets the window and its pages.
  local function forgetWindow()
    if tooltip ~= nil then
      tooltip.destroy()
    end
    -- A page's scrollbars hold a grab area on root, which destroying the window does not reach.
    if pages ~= nil then
      pages.destroy()
    end
    window, showNav, pages, tooltip = nil, nil, nil, nil
  end

  -- Runs as the window closes, before it is destroyed.
  local function closeWindow()
    closeConfirm()
    pages.close()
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
    local dropdown = controls.dropdown(parent, PROFILE_PAD, 34, innerW, BUTTON_H, pickProfile)
    dropdown.show(saved.profiles().list(), saved.profiles().active())
  end

  -- Window --------------------------------------------------------------------------------------------

  -- Builds the window, its list of pages, the pages and the footer. Closing destroys it.
  local function build()
    window = popupwindow.create(root, "RuneUI", WIDTH, HEIGHT, closeWindow, windowAt)

    local nav = draw.new(ui.Layer, window.content)
    draw.pos(nav, 0, PROFILE_H)
    draw.size(nav, NAV_W, PAGE_H - PROFILE_H)
    showNav = pagenav.create(nav, NAV_W, PAGE_H - PROFILE_H, PAGES, showPage)

    tooltip = deps.view.tooltip(root)
    pages = pageset.create(window.content, NAV_W, PAGE_W, PAGE_H, PAGES, pageDeps(), states)
    -- Built after the list of pages, so the dropdown's open list draws over it.
    local profilePart = draw.new(ui.Layer, window.content)
    draw.size(profilePart, NAV_W, PROFILE_H)
    buildProfiles(profilePart)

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
    pages.build(currentPage)
  end

  -- Opens the window on the page whose id is pageID, or on the page it last showed, Style at first.
  function openWindow(pageID)
    currentPage = pageID or currentPage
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
    showPage(currentPage)
  end

  -- Ticks ---------------------------------------------------------------------------------------------

  -- Puts a profile picked on the window's dropdown or list in use, and moves a drag with the cursor, on every rendered
  -- frame. A page returns before reading the mouse unless a press is held, and no page is built while the window
  -- is closed.
  Event.Draw.Subscribe("runeuiOptions", function()
    if pickedProfile ~= nil then
      local id = pickedProfile
      pickedProfile = nil
      useProfile(id)
    end
    if pages ~= nil then
      pages.follow()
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
    elseif pages ~= nil and pages.popupOpen() then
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
    -- Places the HUD, and edit mode's overlays, from the saved positions and anchors.
    placeAll = placeAll,
    -- Opens the window on page pageID, or the one it last showed.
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
    -- Adds the right click menu's entries over the shown page's icon under the mouse to e, through
    -- add(e, text, action, arg).
    menuEntries = function(e, add)
      if windowOpen then
        pages.menuEntries(e, add)
      end
    end,
    -- Runs each server tick.
    redrawPage = function()
      if windowOpen then
        pages.tick()
      end
    end,
    -- Whether the window or edit mode is open.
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
