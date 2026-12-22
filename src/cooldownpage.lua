-- The options window's Cooldown manager page: the list of cooldown bars, and the chosen bar's name, a preview, and
-- tabs for its abilities with a "+" that opens the ability picker, how it looks, its labels and when it shows. Both
-- lists scroll over a fixed set of parts, so any number of bars and abilities costs the page the same. The list ends
-- with an Ammo entry, the src/ammopane settings of the free-placed ammo icon and ammo text.
local abilitybook = require("src/abilitybook")
local ammo = require("src/ammo")
local ammopane = require("src/ammopane")
local aurasearch = require("src/aurasearch")
local colourpicker = require("src/colourpicker")
local controls = require("src/controls")
local cooldowngroup = require("src/cooldowngroup")
local dragdrop = require("src/dragdrop")
local draw = require("src/draw")
local editor = require("src/editor")
local iconeditor = require("src/iconeditor")
local labeltable = require("src/labeltable")
local presets = require("src/presets")
local listdrag = require("src/listdrag")
local ruleform = require("src/ruleform")
local savedgroups = require("src/savedgroups")
local scrollbar = require("src/scrollbar")
local showrules = require("src/showrules")
local style = require("src/style")
local timerform = require("src/timerform")
local util = require("src/util")
local zoomicon = require("src/zoomicon")

local cooldownpage = {}

local set = draw.set
local rect = draw.rect
local text = draw.windowText
local hideAll = draw.hideAll
local hitArea = draw.hitArea
local on = draw.on
local button = controls.button
local FONTS = draw.FONTS
local COLOURS = draw.WINDOW

-- The list of bars down the left.
local LIST_W = 150
local LIST_Y = 8
local LIST_ROW = 44
local LIST_ROWS = 11
-- The list's last entry, which is no bar.
local AMMO = "ammo"
-- The chosen bar's pane: a name row, the preview, then the tabs, whose settings sit in two columns, and its abilities
-- in TILE_ROWS rows of TILES_ACROSS.
local DETAIL_X = LIST_W + 14
local NAME_Y = 10
local NAME_W = 210
local BUTTON_H = 28
local STYLE_W = 170
local PREVIEW_Y = 48
local PREVIEW_H = 62
local PREVIEW_FILL = 0x3c4a40
local TABS_Y = PREVIEW_Y + PREVIEW_H + 8
local TAB_W = 116
local TAB_GAP = 6
local CONTENT_Y = TABS_Y + BUTTON_H + 10
local GAP = 3
local TILE = 36
local STEP = TILE + GAP
local GRID_Y = CONTENT_Y
local TILE_ROWS = 2
local TILES_ACROSS = 12
local GRID_H = TILE_ROWS * STEP - GAP
local LIST_CHOICE_W = 104
local ROWS_Y = CONTENT_Y
local ROW_H = 38
local TABS = {
  { id = "abilities", label = "Abilities" },
  { id = "look", label = "Look" },
  { id = "labels", label = "Labels" },
  { id = "show", label = "When to show" },
}
local COLUMN_GAP = 14
-- The search popup's place on the page.
local FIND = { x = 14, y = 12 }
-- The preview's cooling tiles, every third from the first, by the seconds each has left, its keybinds, and the
-- tile showing a count of charges.
local SAMPLE_SECONDS = { 24, 8, 71 }
-- How many seconds each cooling sample has come back, which its bar shows filled as bars.
local SAMPLE_BACK = 20
local SAMPLE_KEYS = { "Q", "W", "E", "R", "T", "F5", "F6" }
local SAMPLE_COUNT = 3
-- The running buff the preview's first icon shows, 22 s of 30 left.
local SAMPLE_BUFF = { sprite = 0, text = "22", left = 22, full = 30, fill = 22 / 30 }
-- The Ammo in use tile the editor and preview show: the sample ammo.
local AMMO_TILE = ammo.tile(ammo.SAMPLE)
-- The opacity of an ability the game no longer has.
local GONE = 0.3
-- The longest list of bars an ability's row names before it counts them.
local WHERE_CHARS = 24
-- What an icon's background can be: its bar's, a named colour or a picked one.
local BACKGROUNDS = {
  { id = "bar", label = "Bar default" },
  { id = "white", label = "White", rgb = 0xffffff },
  table.unpack(style.COLOURS),
}
local GROWS = {
  { id = "up", label = "Up" },
  { id = "down", label = "Down" },
  { id = "left", label = "Left" },
  { id = "right", label = "Right" },
}

-- "Major", "Major and Utility", "Major, Utility and Boss", or how many there are when that is too long.
local function listed(titles)
  if #titles == 0 then
    return nil
  end
  local line = table.concat(titles, ", ", 1, math.max(1, #titles - 1))
  if #titles > 1 then
    line = line .. " and " .. titles[#titles]
  end
  return #line <= WHERE_CHARS and "In " .. line or "On " .. #titles .. " bars"
end

-- page: the options window's page layer, width by height. deps: { saved = src/settings, tracker = src/cooldowns
-- tracker, book = src/abilitybook, view = src/view, tooltip, toScreen(x, y) giving a page position's place on the
-- screen, describe(struct) and cooldown(struct) reading an ability's description and its cooldown in seconds,
-- findIcons(query) returning src/iconsearch rows, readingItems() saying whether the game's items are still being read
-- for it, room(tiles) saying whether the game has room for that many more tiles, refresh() redrawing the HUD }.
-- Returns { open, rebuild, close, closePopups, popupOpen, menuEntries, follow, destroy }: open shows the page on the
-- wielded style; rebuild redraws it from settings; close ends a drag and closes its popups, as when the window closes;
-- popupOpen says whether the picker, the icon editor or the colour popup is open; follow runs every frame to move a
-- drag or a colour pick; destroy frees what the scrollbars and the colour popup hold outside the page. The Labels
-- tab's settings and the Ammo entry's pane build on their first visit.
function cooldownpage.create(page, width, height, deps)
  local saved = deps.saved
  local tracker = deps.tracker
  local book = deps.book
  local manager = {}
  local detailW = width - DETAIL_X - 14
  local detailRight = DETAIL_X + detailW
  local picker, iconEditor, editorDrag
  -- Looked up on each call, as a profile switch replaces it.
  local function tileIcon(key)
    return saved.tileIcon(key)
  end

  local function changed()
    manager.rebuild()
    deps.refresh()
  end

  -- The style whose lists the page edits, and of a per-style bar the hands whose list of it, "any" for the style's
  -- own; the bar chosen, whether its Delete button has been clicked once, and the tab shown.
  local editStyle = "magic"
  local editHands = "any"
  local function editList()
    return savedgroups.listId(editStyle, editHands)
  end
  local selected = "major"
  local confirmDelete = false
  local tab = "abilities"
  -- The first bar and the first row of abilities the two lists show.
  local firstBar = 0
  local firstRow = 0

  local notice
  local function say(line)
    set(notice, "content", line or "")
  end

  local function select(name)
    selected = name
    confirmDelete = false
    firstRow = 0
    say(nil)
    manager.closePopups()
  end

  -- Saves one of the chosen bar's settings.
  local function setting(field)
    return function(value)
      if saved.setGroup(selected, field, value) then
        changed()
      end
    end
  end

  -- The tile models of keys with no action bar slots, the Ammo in use tile showing the sample ammo.
  local function sampleTiles(keys)
    return tracker.tiles(keys, {}, nil, nil, { [ammo.KEY] = AMMO_TILE })
  end

  -- Bars ------------------------------------------------------------------------------------------------

  -- The list's entries: every bar's name, then the Ammo entry.
  local function listEntries()
    local names = saved.groupNames()
    names[#names + 1] = AMMO
    return names
  end

  rect(page, COLOURS.line, LIST_W, 0, 1, height)
  local listRows = {}
  local listBar
  local function scrollBars(to)
    firstBar = listBar.set(scrollbar.snap(to, firstBar * LIST_ROW, LIST_ROW), #listEntries() * LIST_ROW) // LIST_ROW
    manager.rebuild()
  end
  for i = 1, LIST_ROWS do
    local y = LIST_Y + (i - 1) * LIST_ROW
    local r = {
      hit = hitArea(rect(page, COLOURS.panel, 0, y, LIST_W, LIST_ROW)),
      title = text(page, FONTS.body, ui.AlignMode.TOPLEFT, listdrag.TEXT_X, y + 5, LIST_W - 40 - listdrag.TEXT_X, 20),
      note = text(page, FONTS.small, ui.AlignMode.TOPLEFT, listdrag.TEXT_X, y + 24, LIST_W - 28 - listdrag.TEXT_X, 14),
      count = text(page, FONTS.small, ui.AlignMode.BOTTOMRIGHT, LIST_W - 60, y, 40, LIST_ROW),
    }
    on(r.hit, "ONCLICK", function()
      if r.name ~= nil then
        select(r.name)
        manager.rebuild()
      end
    end)
    listRows[i] = r
  end
  -- A scrollbar h tall at x, y on parent in a layer of its own, hidden while there is nothing to scroll.
  local function addScrollbar(parent, x, y, h, onScroll)
    local layer = draw.new(ui.Layer, parent)
    draw.pos(layer, x, y)
    draw.size(layer, scrollbar.WIDTH, h)
    return scrollbar.create(layer, 0, 0, h, onScroll), layer
  end
  local listBarLayer, gridBarLayer
  listBar, listBarLayer = addScrollbar(page, LIST_W - scrollbar.WIDTH, LIST_Y, LIST_ROWS * LIST_ROW, scrollBars)
  for _, r in ipairs(listRows) do
    listBar.wheel(r.hit)
  end
  -- A grip on each bar's entry drags it to another place among the bars; Ammo, after them, has none.
  local listGrips = listdrag.create(page, 0, LIST_Y, LIST_W, LIST_ROW, LIST_ROWS, {
    count = function()
      return #saved.groupNames()
    end,
    first = function()
      return firstBar
    end,
    title = function(index)
      return saved.group(listEntries()[index]).title
    end,
    dim = function(row, dimmed)
      for _, part in ipairs({ listRows[row].title, listRows[row].note, listRows[row].count }) do
        set(part, "alpha", dimmed and 0.4 or 1)
      end
    end,
    move = function(from, to)
      if saved.moveGroup(listEntries()[from], to) then
        changed()
      end
    end,
  })
  for _, grip in ipairs(listGrips.grips) do
    listBar.wheel(grip)
  end

  -- Shows a bar just added, at the end of the list.
  local function chooseNew(name)
    select(name)
    firstBar = math.max(0, #listEntries() - LIST_ROWS)
    changed()
  end
  local newBar = button(page, "New bar", 12, 0, LIST_W - 24, 30, "dark", function()
    chooseNew(saved.addGroup())
  end)

  -- The chosen bar's settings, hidden while the Ammo entry is chosen, and the Ammo entry's pane, built on its first
  -- visit, both under the popups built after them.
  local detail = draw.new(ui.Layer, page)
  draw.size(detail, width, height)
  local ammoLayer = draw.new(ui.Layer, page)
  draw.size(ammoLayer, width, height)
  local ammoPane = nil

  -- Name row --------------------------------------------------------------------------------------------

  local nameField = controls.inputField(detail, DETAIL_X, NAME_Y, NAME_W, BUTTON_H, 20)
  -- The bar whose title the field shows; a change arriving after another bar was chosen is ignored.
  local nameFor = nil
  controls.onEdit(nameField, function(_, _, contents)
    if nameFor == selected and saved.setGroup(nameFor, "title", contents or "") then
      changed()
    end
  end)
  button(detail, "Duplicate", DETAIL_X + NAME_W + 10, NAME_Y, 96, BUTTON_H, "dark", function()
    if not deps.room(#saved.keys(selected, editList())) then
      say("The game has no room for more icons")
      return
    end
    chooseNew(saved.duplicateGroup(selected))
  end)
  local deleteButton
  deleteButton = button(detail, "Delete", DETAIL_X + NAME_W + 116, NAME_Y, 110, BUTTON_H, "dark", function()
    if not confirmDelete then
      confirmDelete = true
      set(deleteButton.label, "content", "Click to delete")
      return
    end
    local name = selected
    select("major")
    saved.deleteGroup(name)
    changed()
  end)

  -- Preview: the bar's first abilities in one row, as its settings draw them --------------------------------

  rect(detail, COLOURS.line, DETAIL_X, PREVIEW_Y, detailW, PREVIEW_H)
  local stage = draw.new(ui.Layer, detail)
  draw.pos(stage, DETAIL_X + 1, PREVIEW_Y + 1)
  draw.size(stage, detailW - 2, PREVIEW_H - 2)
  rect(stage, PREVIEW_FILL, 0, 0, detailW - 2, PREVIEW_H - 2)
  -- The page's tooltip for the preview's icons, which know only their place on the stage.
  local stageTooltip = setmetatable({
    show = function(content, x, y, size)
      local px, py = deps.toScreen(DETAIL_X + 1 + x, PREVIEW_Y + 1 + y)
      deps.tooltip.show(content, px, py, size)
    end,
  }, { __index = deps.tooltip })
  local preview = deps.view.cooldownGroup(stage, stageTooltip, nil, tileIcon)

  local function showPreview(group, models)
    local count = math.min(#models, (detailW - 20) // (group.size + group.gap))
    local tiles = {}
    for i = 1, count do
      local cooling = i % 3 == 1 and SAMPLE_SECONDS[i // 3 % #SAMPLE_SECONDS + 1] or nil
      tiles[i] = models[i].key == ammo.KEY and models[i]
        or {
          key = models[i].key,
          name = models[i].name,
          initials = models[i].initials,
          icon = models[i].icon,
          keybind = SAMPLE_KEYS[(i - 1) % #SAMPLE_KEYS + 1],
          count = i == SAMPLE_COUNT and "2" or nil,
          ready = cooling == nil,
          remaining = cooling,
          cooldown = cooling and cooling + SAMPLE_BACK,
          buff = i == 1 and SAMPLE_BUFF or nil,
        }
    end
    local shown = savedgroups.bar(group)
    shown.perRow, shown.grow, shown.readyFlash = math.max(1, count), "down", false
    -- As bars, the cooling samples that fit the stage, growing down.
    if shown.timers.show == "bars" then
      local fit = math.max(1, PREVIEW_H // (shown.timers.height + 2))
      local cooling = {}
      for _, tile in ipairs(tiles) do
        if tile.remaining ~= nil and #cooling < fit then
          cooling[#cooling + 1] = tile
        end
      end
      tiles = cooling
      shown.timers.grow = "down"
    end
    preview.setLook(style.look(saved.appearance(), editStyle))
    preview.configure(shown, saved.tileColours())
    preview.update(tiles)
    local b, o = preview.bounds, preview.origin
    draw.pos(preview.layer, (detailW - 2 - b.w) // 2 - b.x - o.x, (PREVIEW_H - 2 - b.h) // 2 - b.y - o.y)
  end

  -- Tabs ------------------------------------------------------------------------------------------------

  -- Each tab's settings on a layer of their own, all built under the style dropdown so it opens over them.
  local tabLayers = {}
  for _, t in ipairs(TABS) do
    tabLayers[t.id] = draw.new(ui.Layer, detail)
    draw.size(tabLayers[t.id], width, height)
  end
  local tabGroup = controls.optionGroup(detail)
  local tabButtons = {}
  for i, t in ipairs(TABS) do
    local x = DETAIL_X + (i - 1) * (TAB_W + TAB_GAP)
    tabButtons[i] = controls.option(detail, t.label, x, TABS_Y, TAB_W, BUTTON_H, function()
      manager.closePopups()
      tab = t.id
      manager.rebuild()
    end, tabGroup)
    tabButtons[i].id = t.id
  end
  local abilitiesTab = tabLayers.abilities

  -- Abilities -------------------------------------------------------------------------------------------

  -- Page position of the ith tile shown.
  local function slotPos(i)
    return DETAIL_X + (i - 1) % TILES_ACROSS * STEP, GRID_Y + (i - 1) // TILES_ACROSS * STEP
  end

  -- The area the tiles scroll over, which takes the wheel between them.
  local gridBack = hitArea(rect(abilitiesTab, COLOURS.panel, DETAIL_X, GRID_Y, TILES_ACROSS * STEP, GRID_H))
  local gridBar
  local function gridRows()
    return #saved.keys(selected, editList()) // TILES_ACROSS + 1
  end
  local function scrollGrid(to)
    if editorDrag.dragging() then
      return
    end
    local max = math.max(0, gridRows() - TILE_ROWS)
    firstRow = clamp(to > firstRow * STEP and math.ceil(to / STEP) or to // STEP, 0, max) // 1
    manager.rebuild()
  end
  gridBar, gridBarLayer = addScrollbar(abilitiesTab, DETAIL_X + TILES_ACROSS * STEP, GRID_Y, GRID_H, scrollGrid)
  gridBar.wheel(gridBack)

  -- An editor tile as a draw.group. Its edge is the hit area, which src/dragdrop drags.
  local function tile()
    local group = draw.group()
    local t = {
      group = group,
      size = TILE,
      edge = group.add(hitArea(rect(abilitiesTab, COLOURS.border, 0, 0, TILE, TILE)), 0, 0),
      bg = group.add(rect(abilitiesTab, savedgroups.TILE_COLOURS.background, 0, 0, TILE - 2, TILE - 2), 1, 1),
    }
    t.clip, t.icon = zoomicon.create(abilitiesTab)
    group.add(t.clip, 1, 1)
    draw.size(t.clip, TILE - 2, TILE - 2)
    t.initials = group.add(text(abilitiesTab, FONTS.small, ui.AlignMode.TOPLEFT, 0, 0, TILE - 6, 12), 4, TILE - 15)
    gridBar.wheel(t.edge)
    return t
  end
  local editorTiles = {}
  for i = 1, TILE_ROWS * TILES_ACROSS do
    editorTiles[i] = tile()
  end
  -- The number of abilities shown and the number scrolled past.
  local count = 0
  local skipped = 0

  local plus = draw.group()
  local plusEdge = plus.add(hitArea(rect(abilitiesTab, COLOURS.bronze, 0, 0, TILE, TILE)), 0, 0)
  plus.add(rect(abilitiesTab, COLOURS.sidebar, 0, 0, TILE - 2, TILE - 2), 1, 1)
  local glyph = plus.add(text(abilitiesTab, FONTS.seconds, ui.AlignMode.CENTRE, 0, 0, TILE, TILE), 0, 0)
  set(glyph, "content", "+")
  set(glyph, "rgb", COLOURS.accent)
  on(plusEdge, "ONCLICK", function()
    manager.openPicker()
  end)

  -- Whether the bar holds a list for each style or one for all of them.
  local listChoices = {}
  for i, choice in ipairs({ { false, "Per style" }, { true, "Every style" } }) do
    local x = detailRight - (3 - i) * LIST_CHOICE_W + 4
    listChoices[i] = controls.option(abilitiesTab, choice[2], x, GRID_Y, LIST_CHOICE_W - 4, BUTTON_H, function()
      setting("shared")(choice[1])
    end)
    listChoices[i].shared = choice[1]
  end

  -- Under them on a per-style bar, which hands' list of the style the grid edits: Any's shows unless the list for the
  -- hands wielded holds an ability.
  local handsParts = {}
  local handsX = detailRight - 2 * LIST_CHOICE_W + 4
  local handsW = 2 * LIST_CHOICE_W - 4
  local handsY = GRID_Y + BUTTON_H + 12
  local handsHeading = text(abilitiesTab, FONTS.body, ui.AlignMode.TOPLEFT, handsX, handsY, handsW, 22)
  set(handsHeading, "content", "Hands")
  handsParts[1] = handsHeading
  local handsChoices = {}
  for i, choice in ipairs(showrules.HANDS) do
    local y = handsY + 26 + (i - 1) * (BUTTON_H + 4)
    handsChoices[i] = controls.option(abilitiesTab, choice.label, handsX, y, handsW, BUTTON_H, function()
      editHands = choice.id
      firstRow = 0
      manager.closePopups()
      manager.rebuild()
    end)
    handsChoices[i].id = choice.id
    for _, part in ipairs({ handsChoices[i].bg, handsChoices[i].label, handsChoices[i].canvas }) do
      handsParts[#handsParts + 1] = part
    end
  end
  local handsNoteY = handsY + 26 + #showrules.HANDS * (BUTTON_H + 4) + 2
  local handsNote = text(abilitiesTab, FONTS.small, ui.AlignMode.TOPLEFT, handsX, handsNoteY, handsW, 36)
  set(handsNote, "rgb", COLOURS.mutedText)
  handsParts[#handsParts + 1] = handsNote
  local clearHands = button(
    abilitiesTab,
    "Clear this list",
    handsX,
    handsNoteY + 40,
    handsW,
    BUTTON_H,
    "dark",
    function()
      local list = editList()
      for _, key in ipairs({ table.unpack(saved.keys(selected, list)) }) do
        saved.remove(selected, list, key)
      end
      changed()
    end
  )

  -- Look and When to show -----------------------------------------------------------------------------

  local popup = colourpicker.create(page, {
    w = width,
    h = height,
    closed = function()
      manager.rebuild()
    end,
  })

  local columnW = (detailW - COLUMN_GAP) // 2
  local rightX = DETAIL_X + columnW + COLUMN_GAP
  local noticeX = DETAIL_X + #TABS * (TAB_W + TAB_GAP)
  notice = text(detail, FONTS.body, ui.AlignMode.BOTTOMRIGHT, noticeX, TABS_Y, detailRight - noticeX, BUTTON_H)
  set(notice, "rgb", COLOURS.accent)

  local function rowY(i)
    return ROWS_Y + (i - 1) * ROW_H
  end
  local lookTab, showTab = tabLayers.look, tabLayers.show
  -- The icons' settings, shown while the bar shows as icons, with the left column under Show as.
  local iconsLook = draw.new(ui.Layer, lookTab)
  draw.size(iconsLook, width, height)
  local function lookY(i, x)
    return rowY(x == DETAIL_X and i + 1 or i)
  end
  local function stepperRow(i, x, field, low, high, step)
    local left = x + columnW - 14 - controls.STEPPER_W
    return controls.stepper(iconsLook, left, lookY(i, x) + (ROW_H - 28) // 2, low, high, step, setting(field))
  end
  local controlsBy = {}
  local lookLabels = {}
  for i, label in ipairs({ "Icon size", "Icons per row", "Spacing", "Grow" }) do
    lookLabels[i] = ruleform.row(iconsLook, i + 1, DETAIL_X, lookY(i, DETAIL_X), columnW, ROW_H, label)
  end
  local perRowLabel = lookLabels[2]
  controlsBy.size = stepperRow(1, DETAIL_X, "size", savedgroups.SIZE_MIN, savedgroups.SIZE_MAX, 1)
  controlsBy.perRow = stepperRow(2, DETAIL_X, "perRow", 1, savedgroups.PER_ROW_MAX, 1)
  controlsBy.gap = stepperRow(3, DETAIL_X, "gap", 0, savedgroups.GAP_MAX, 1)
  for i, label in ipairs({ "Cooling opacity %", "Border when ready", "Flash when ready" }) do
    ruleform.row(iconsLook, i, rightX, rowY(i), columnW, ROW_H, label)
  end
  controlsBy.cooling = stepperRow(1, rightX, "cooling", 0, 100, 2)
  controlsBy.readyBorder = ruleform.check(iconsLook, rightX, rowY(2), columnW, ROW_H, setting("readyBorder"))
  controlsBy.readyFlash = ruleform.check(iconsLook, rightX, rowY(3), columnW, ROW_H, setting("readyFlash"))

  -- Tile colours: the chosen bar's, which follow every bar's on All bars, and every bar's, Default until set.
  local swatches = {}
  local function swatch(x, i, label, choice, value, rgbOf, save)
    local n = x == DETAIL_X and i + 1 or i
    ruleform.row(iconsLook, n, x, lookY(i, x), columnW, ROW_H, label)
    swatches[#swatches + 1] = ruleform.swatch(iconsLook, x, lookY(i, x), columnW, ROW_H, popup, {
      choices = { choice },
      value = value,
      rgbOf = rgbOf,
      preview = function(colour)
        save(colour, true)
      end,
      commit = function(colour)
        if type(colour) == "number" then
          saved.addRecentColour(colour)
        end
        save(colour)
      end,
      recent = saved.recentColours,
    }).show
  end
  for i, field in ipairs({ "background", "border" }) do
    local title = field == "background" and "Background" or "Border"
    swatch(DETAIL_X, 4 + i, title, { id = "all", label = "All bars" }, function()
      return saved.group(selected)[field]
    end, function(colour)
      return savedgroups.tileRgb({ [field] = colour }, saved.tileColours(), field)
    end, function(colour, unsaved)
      if saved.setGroup(selected, field, colour, unsaved) then
        changed()
      end
    end)
    swatch(rightX, 3 + i, title .. ", all bars", { id = "default", label = "Default" }, function()
      return saved.tileColours()[field]
    end, function(colour)
      return savedgroups.tileRgb({}, { [field] = colour }, field)
    end, function(colour, unsaved)
      if saved.setTileColour(field, colour, unsaved) then
        changed()
      end
    end)
  end
  -- Built after the rows under it, so it opens over them.
  controlsBy.grow = ruleform.dropdown(iconsLook, DETAIL_X, lookY(4, DETAIL_X), columnW, ROW_H, GROWS, setting("grow"))
  -- Show as, and the bars' settings while the bar shows as bars.
  local timers = timerform.create(lookTab, DETAIL_X, rightX, ROWS_Y, columnW, ROW_H, popup, {
    kind = "cooldown",
    value = function()
      return saved.group(selected).timers
    end,
    set = function(field, value, unsaved)
      if saved.setGroupTimer(selected, field, value, unsaved) then
        changed()
      end
    end,
    recent = saved.recentColours,
    addRecent = saved.addRecentColour,
  })

  ruleform.row(showTab, 1, rightX, rowY(1), columnW, ROW_H, "Show abilities")
  ruleform.row(showTab, 2, rightX, rowY(2), columnW, ROW_H, "Also show the buff in its buff row")
  controlsBy.buffRow = ruleform.check(showTab, rightX, rowY(2), columnW, ROW_H, setting("buffRow"))
  ruleform.row(showTab, 3, rightX, rowY(3), columnW, ROW_H, "Show debuff time on your target")
  controlsBy.targetTime = ruleform.check(showTab, rightX, rowY(3), columnW, ROW_H, setting("targetTime"))
  ruleform.row(showTab, 4, rightX, rowY(4), columnW, ROW_H, "Warn when missing or running out")
  controlsBy.warn = ruleform.check(showTab, rightX, rowY(4), columnW, ROW_H, setting("warn"))
  -- Built after the rows under it, so its list opens over them.
  controlsBy.abilities =
    ruleform.dropdown(showTab, rightX, rowY(1), columnW, ROW_H, savedgroups.ABILITIES, setting("abilities"))
  controlsBy.rule =
    ruleform.create(showTab, DETAIL_X, ROWS_Y, columnW, ROW_H, "Show bar", showrules.SHOWS, setting("rule"))

  -- Labels ----------------------------------------------------------------------------------------------

  local labelTable = nil
  local buffControls = {}

  -- Builds the Labels tab: the table of the chosen bar's labels, how its icons show a running buff, and buttons that
  -- copy them to every bar and put them back to their defaults.
  local function buildLabels()
    local layer = tabLayers.labels
    labelTable = labeltable.create(layer, DETAIL_X, CONTENT_Y, detailW, savedgroups.LABELS, {
      popup = popup,
      value = function(id)
        return saved.group(selected).labels[id]
      end,
      set = function(id, field, value, unsaved)
        if saved.setLabel(selected, id, field, value, unsaved) then
          changed()
        end
      end,
      points = function(id)
        return cooldowngroup.points(id, saved.group(selected).size, { step = saved.appearance().textStep })
      end,
      hudRgb = function()
        return style.find(style.TEXT_COLOURS, saved.appearance().textColour).rgb
      end,
      recent = saved.recentColours,
      addRecent = saved.addRecentColour,
    })
    local buffY = CONTENT_Y + labelTable.h + 8
    local buttonsY = buffY + ROW_H + 12
    ruleform.row(layer, 1, DETAIL_X, buffY, columnW, ROW_H, "While a buff runs")
    button(layer, "Copy to every bar", DETAIL_X, buttonsY, 170, BUTTON_H, "dark", function()
      popup.close()
      saved.copyLabels(selected)
      changed()
    end)
    button(layer, "Reset labels", DETAIL_X + 180, buttonsY, 130, BUTTON_H, "dark", function()
      popup.close()
      saved.resetLabels(selected)
      changed()
    end)
    local styles = savedgroups.BUFF_STYLES
    buffControls.buffStyle = ruleform.dropdown(layer, DETAIL_X, buffY, columnW, ROW_H, styles, setting("buffStyle"))
  end

  -- The style whose list a bar with one for each shows here.
  local styleList = controls.dropdown(detail, detailRight - STYLE_W, NAME_Y, STYLE_W, BUTTON_H, function(id)
    editStyle = id
    firstRow = 0
    manager.closePopups()
    manager.rebuild()
  end)

  -- Redraw ----------------------------------------------------------------------------------------------

  local function showBars()
    local names = listEntries()
    firstBar = math.min(firstBar, math.max(0, #names - LIST_ROWS))
    set(listBarLayer, "hidden", #names <= LIST_ROWS)
    listBar.set(firstBar * LIST_ROW, #names * LIST_ROW)
    for i, r in ipairs(listRows) do
      local name = names[firstBar + i]
      r.name = name
      hideAll({ r.hit, r.title, r.note, r.count }, name == nil)
      if name == AMMO then
        set(r.title, "content", "Ammo")
        set(r.note, "content", ammopane.note(saved.ammo()))
        set(r.count, "content", "")
      elseif name ~= nil then
        local group = saved.group(name)
        set(r.title, "content", group.title)
        set(r.note, "content", showrules.summary(group.rule) or (group.shared and "" or "Per style"))
        set(r.count, "content", tostring(#saved.keys(name, editStyle)))
      end
      if name ~= nil then
        local chosen = name == selected
        set(r.hit, "rgb", chosen and COLOURS.accent or COLOURS.panel)
        -- Clear of the scrollbar while it shows.
        draw.size(r.hit, LIST_W - (#names > LIST_ROWS and scrollbar.WIDTH or 0), LIST_ROW)
        draw.pos(r.count, LIST_W - (#names > LIST_ROWS and 60 or 50), r.hit.y)
        for _, label in ipairs({ r.title, r.note, r.count }) do
          set(label, "rgb", chosen and COLOURS.accentText or COLOURS.text)
          set(label, "isShadowed", not chosen)
        end
      end
    end
    listGrips.show()
    newBar.group.place(12, LIST_Y + math.min(#names, LIST_ROWS) * LIST_ROW + 10)
  end

  -- What the dropdown of styles was last drawn for.
  local stylesFor = {}
  local function showStyles(group)
    set(styleList.list, "hidden", group.shared)
    local wielded = tracker.style()
    if stylesFor.wielded == wielded and stylesFor.edited == editStyle then
      return
    end
    stylesFor.wielded, stylesFor.edited = wielded, editStyle
    local entries = {}
    for i, name in ipairs(showrules.STYLES) do
      entries[i] = { id = name, name = showrules.STYLE_LABELS[name] .. (name == wielded and ", wielded" or "") }
    end
    styleList.show(entries, editStyle)
  end

  -- The background the chosen bar gives its icons.
  local function barBackground()
    return savedgroups.tileRgb(saved.group(selected), saved.tileColours(), "background")
  end

  -- The background a tile model's icon shows on: its own, or else the chosen bar's.
  local function shownBackground(model)
    local art = saved.tileIcon(model.key)
    return art and art.background or barBackground()
  end

  -- The colour popup's setting for the background of one icon, the ability with key colouredKey.
  local colouredKey = nil
  local function saveBackground(value, unsaved)
    local choice = style.find(BACKGROUNDS, value)
    if choice == nil and not unsaved then
      saved.addRecentColour(value)
    end
    if saved.setTileBackground(colouredKey, choice == nil and value or choice.rgb, unsaved) then
      changed()
    end
  end
  local iconBackground = {
    choices = BACKGROUNDS,
    value = function()
      local art = saved.tileIcon(colouredKey)
      local rgb = art and art.background
      for _, choice in ipairs(BACKGROUNDS) do
        if choice.rgb == rgb then
          return choice.id
        end
      end
      return rgb
    end,
    rgbOf = function(value)
      local choice = style.find(BACKGROUNDS, value)
      return choice == nil and value or choice.rgb or barBackground()
    end,
    preview = function(value)
      saveBackground(value, true)
    end,
    commit = saveBackground,
    recent = saved.recentColours,
  }

  -- Rings the tile whose icon the icon editor or the colour popup is changing.
  local function markEdited()
    local coloured = popup.shows(iconBackground) and colouredKey or nil
    for _, t in ipairs(editorTiles) do
      local edited = t.key ~= nil and (t.key == coloured or iconEditor.shows(t.key))
      set(t.edge, "rgb", edited and COLOURS.ring or COLOURS.border)
    end
  end

  -- A tile model's icon as the player changed it, or its initials, for draw.iconOrInitials.
  local function shownTile(model)
    local art = saved.tileIcon(model.key)
    return { icon = art and art.icon or model.icon, initials = model.initials }
  end

  -- Shows the chosen bar's tiles, each on its own background or the bar's.
  local function showTiles(keys, models)
    firstRow = math.min(firstRow, math.max(0, gridRows() - TILE_ROWS))
    set(gridBarLayer, "hidden", gridRows() <= TILE_ROWS)
    gridBar.set(firstRow * STEP, gridRows() * STEP - GAP)
    skipped = firstRow * TILES_ACROSS
    count = math.min(#keys - skipped, #editorTiles)
    for i, t in ipairs(editorTiles) do
      local model = models[skipped + i]
      t.key = model and model.key
      if model == nil then
        t.group.set("hidden", true)
      else
        t.x, t.y = slotPos(i)
        t.group.place(t.x, t.y)
        hideAll({ t.edge, t.bg, t.clip }, false)
        set(t.bg, "rgb", shownBackground(model))
        draw.iconOrInitials(t.icon, t.initials, shownTile(model))
        zoomicon.place(t.icon, TILE - 2, saved.tileIcon(t.key))
        -- An ability the game no longer has stays on the bar, dim, so it can be removed.
        set(t.icon, "alpha", book.available(t.key) and 1 or GONE)
      end
    end
    plus.place(slotPos(count + 1))
    plus.set("hidden", count >= #editorTiles)
    markEdited()
  end

  -- Shows the Ammo entry's pane in place of the chosen bar's settings, building it on its first visit.
  local function showAmmo()
    if ammoPane == nil then
      ammoPane = ammopane.create(ammoLayer, width, height, {
        x = DETAIL_X,
        w = detailW,
        previewY = NAME_Y,
        previewH = PREVIEW_Y + PREVIEW_H - NAME_Y,
        tabsY = TABS_Y,
        contentY = CONTENT_Y,
      }, {
        saved = saved,
        tracker = tracker,
        view = deps.view,
        popup = popup,
        changed = changed,
      })
    end
    ammoPane.show()
    popup.redraw()
  end

  function manager.rebuild()
    if selected ~= AMMO and saved.group(selected) == nil then
      selected = "major"
    end
    showBars()
    set(detail, "hidden", selected == AMMO)
    set(ammoLayer, "hidden", selected ~= AMMO)
    if selected == AMMO then
      showAmmo()
      return
    end
    local group = saved.group(selected)
    if nameFor ~= selected then
      nameFor = selected
      draw.forget(nameField, "content")
      set(nameField, "content", group.title)
    end
    deleteButton.group.set("hidden", savedgroups.customNumber(selected) == nil)
    set(deleteButton.label, "content", confirmDelete and "Click to delete" or "Delete")
    showStyles(group)
    for _, choice in ipairs(listChoices) do
      controls.showOption(choice, choice.shared == group.shared)
    end
    local keys = saved.keys(selected, editList())
    draw.hideAll(handsParts, group.shared)
    for _, choice in ipairs(handsChoices) do
      controls.showOption(choice, choice.id == editHands)
    end
    local own = editHands ~= "any"
    set(handsNote, "content", own and (#keys == 0 and "Empty, so Any's list shows" or "Own list of " .. #keys) or "")
    clearHands.group.set("hidden", group.shared or not own or #keys == 0)
    local models = sampleTiles(keys)
    showTiles(keys, models)
    showPreview(group, models)
    for field, control in pairs(controlsBy) do
      control.show(group[field])
    end
    local columns = group.grow == "left" or group.grow == "right"
    set(perRowLabel, "content", columns and "Icons per column" or "Icons per row")
    if tab == "labels" and labelTable == nil then
      buildLabels()
    end
    for _, t in ipairs(tabButtons) do
      controls.showOption(t, t.id == tab)
      set(tabLayers[t.id], "hidden", t.id ~= tab)
    end
    if labelTable ~= nil then
      labelTable.show()
    end
    for field, control in pairs(buffControls) do
      control.show(group[field])
    end
    for _, show in ipairs(swatches) do
      show()
    end
    set(iconsLook, "hidden", group.timers.show == "bars")
    timers.show()
    popup.redraw()
    iconEditor.redraw()
  end

  -- Dragging --------------------------------------------------------------------------------------------

  -- The drop target under page position (px, py), or nil off the tile grid. Its slot counts from the first shown.
  local function targetAt(px, py)
    local gx, gy = px - DETAIL_X, py - GRID_Y
    if gx < -10 or gx > TILES_ACROSS * STEP or gy < -10 or gy > GRID_H + 10 then
      return nil
    end
    return editor.gridDropTarget({ count = count, step = STEP, size = TILE, perRow = TILES_ACROSS }, gx, gy)
  end
  local dropTarget = nil
  local feedback = dragdrop.feedback(page, TILE, GAP)

  -- Opens the icon editor on the ability with key, centred under the tiles.
  local function openIcon(key)
    manager.closePopups()
    local model = sampleTiles({ key })[1]
    iconEditor.open({
      key = key,
      name = model.name or key,
      icon = model.icon,
      size = saved.group(selected).size,
      rgb = shownBackground(model),
    })
    markEdited()
  end

  -- Opens the colour popup under tile t on its icon's background.
  local function openBackground(t)
    manager.closePopups()
    colouredKey = t.key
    popup.openBeside(math.min(width, t.x + colourpicker.W), t.y, t.y + TILE, iconBackground)
    markEdited()
  end

  editorDrag = dragdrop.create(page, TILE // 2, {
    press = function(t)
      if t.key == nil then
        return false
      end
      manager.closePopups()
      return true
    end,
    ghost = function(t)
      return shownTile(sampleTiles({ t.key })[1])
    end,
    click = function(t)
      openIcon(t.key)
    end,
    start = function(t)
      t.group.set("alpha", 0.3)
      set(t.icon, "alpha", 0.3)
    end,
    move = function(_, px, py)
      dropTarget = targetAt(px, py)
      local x, y
      if dropTarget ~= nil then
        x, y = slotPos(dropTarget.index)
      end
      feedback.show(dropTarget, x, y)
    end,
    drop = function(t)
      if dropTarget == nil then
        return
      end
      local target = { kind = dropTarget.kind, index = dropTarget.index + skipped }
      local action = editor.dropAction(saved.keys(selected, editList()), t.key, target)
      if action == nil then
        return
      end
      if action.op == "swap" then
        saved.swap(t.key, action.other, selected, editList())
      else
        saved.move(t.key, selected, editList(), action.index)
      end
      changed()
    end,
    finish = function(t)
      t.group.set("alpha", 1)
      set(t.icon, "alpha", (t.key == nil or book.available(t.key)) and 1 or GONE)
      dropTarget = nil
      feedback.hide()
    end,
  })
  for _, t in ipairs(editorTiles) do
    editorDrag.attach(t)
  end
  -- The tile under the mouse, for the game's right click menu, which gets Change icon, Background colour and Remove
  -- with its name, kept by key as the client builds the menu every frame.
  local tileHover = deps.tooltip.hover(editorTiles, function() end)
  local removeLabels = {}
  local function removeKey(key)
    saved.remove(selected, editList(), key)
    manager.closePopups()
    changed()
  end
  local function switchEssence(key)
    saved.setFromEssence(key, not saved.fromEssence(key))
    changed()
  end
  listBar.grip(page, LIST_W - scrollbar.WIDTH, LIST_Y)
  gridBar.grip(abilitiesTab, DETAIL_X + TILES_ACROSS * STEP, GRID_Y)

  -- Picker ----------------------------------------------------------------------------------------------

  local function holds(name, key)
    return util.indexOf(saved.keys(name, savedgroups.listId(editStyle, editHands)), key) ~= nil
  end

  -- Puts row's ability on the chosen bar or takes it off. Returns why not when the game has no room for its icon.
  local function choose(row, add)
    if not add then
      saved.remove(selected, editList(), row.key)
    else
      if not deps.room(1) then
        return "The game has no room for more icons"
      end
      -- The name and icon are kept for when the game's books cannot be read. Ammo in use has no book.
      if row.struct ~= nil and saved.known()[row.key] == nil and presets.INFO[row.key] == nil then
        saved.learn(row.key, row.name, row.sprite)
        tracker.seed({ [row.key] = { name = row.name, icon = row.sprite, forms = row.forms } })
      end
      saved.add(selected, editList(), row.key)
    end
    changed()
  end

  -- Cooldowns read by struct name, false for none.
  local lengths = {}

  picker = aurasearch.create(page, FIND.x, FIND.y, width - 2 * FIND.x, height - 2 * FIND.y, {
    describe = deps.describe,
    choose = choose,
    words = { pick = "Add", picked = "Added", none = "No ability matches" },
    sources = abilitybook.SOURCES,
    where = function(row)
      local titles = {}
      for _, name in ipairs(saved.groupNames()) do
        if holds(name, row.key) then
          titles[#titles + 1] = saved.group(name).title
        end
      end
      return listed(titles)
    end,
    length = function(row)
      if row.struct == nil then
        return nil
      end
      if lengths[row.struct] == nil then
        lengths[row.struct] = deps.cooldown(row.struct) or false
      end
      return lengths[row.struct] and string.format("%gs", lengths[row.struct])
    end,
  })

  -- Opens the picker on the style being edited, or on every ability for a bar that shows with every style.
  function manager.openPicker()
    manager.closePopups()
    book.retry()
    local group = saved.group(selected)
    picker.open({
      title = "Add to " .. group.title,
      empty = "Find an ability",
      kind = "ability",
      rows = book.rows(),
      source = not group.shared and showrules.STYLE_LABELS[editStyle] or nil,
      tracked = function(row)
        return holds(selected, row.key)
      end,
      count = function(added, all)
        return added .. " of " .. all .. " in " .. saved.group(selected).title
      end,
    })
  end

  iconEditor = iconeditor.create(page, DETAIL_X + (detailW - iconeditor.W) // 2, GRID_Y + GRID_H + 8, {
    art = tileIcon,
    set = function(key, field, value)
      saved.setTileIcon(key, field, value)
      changed()
    end,
    reset = function(key)
      saved.resetTileIcon(key)
      changed()
    end,
    find = function(query)
      return deps.findIcons(query), deps.readingItems()
    end,
    reading = deps.readingItems,
    closed = markEdited,
  })

  function manager.closePopups()
    picker.close()
    popup.close()
    iconEditor.close()
  end

  function manager.open()
    editStyle = tracker.style() or editStyle
    manager.rebuild()
  end

  function manager.close()
    editorDrag.cancel()
    listBar.cancel()
    listGrips.cancel()
    gridBar.cancel()
    manager.closePopups()
    confirmDelete = false
  end

  -- Adds the right click menu's Change icon, Background colour and Remove entries over the hovered tile to e through
  -- add(e, text, action, arg), unless over none or during a drag.
  function manager.menuEntries(e, add)
    local t = tileHover.index and editorTiles[tileHover.index]
    if t == nil or t.key == nil or editorDrag.dragging() then
      return
    end
    local entry = removeLabels[t.key]
    if entry == nil then
      entry = "Remove " .. (sampleTiles({ t.key })[1].name or t.key)
      removeLabels[t.key] = entry
    end
    add(e, "Change icon", openIcon, t.key)
    add(e, "Background colour", openBackground, t)
    add(e, entry, removeKey, t.key)
    if t.key:sub(1, 7) == "WEAPON_" then
      local use = saved.fromEssence(t.key) and "Use from equipped weapon" or "Use from Essence of Finality"
      add(e, use, switchEssence, t.key)
    end
  end

  function manager.popupOpen()
    return picker.isOpen() or popup.isOpen() or iconEditor.isOpen()
  end

  function manager.follow()
    editorDrag.follow()
    listBar.follow()
    listGrips.follow()
    gridBar.follow()
    picker.follow()
    popup.follow()
    iconEditor.follow()
  end

  function manager.destroy()
    listBar.destroy()
    gridBar.destroy()
    picker.destroy()
    popup.destroy()
    iconEditor.destroy()
  end

  manager.closePopups()
  return manager
end

return cooldownpage
