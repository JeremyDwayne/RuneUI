-- The options window's Cooldown manager page: the list of cooldown bars, and the chosen bar's name, a preview, its
-- abilities with a "+" that opens the ability picker, how it looks and when it shows. Both lists scroll over a fixed
-- set of parts, so any number of bars and abilities costs the page the same.
local abilitybook = require("src/abilitybook")
local aurasearch = require("src/aurasearch")
local controls = require("src/controls")
local dragdrop = require("src/dragdrop")
local draw = require("src/draw")
local editor = require("src/editor")
local presets = require("src/presets")
local ruleform = require("src/ruleform")
local savedgroups = require("src/savedgroups")
local scrollbar = require("src/scrollbar")
local showrules = require("src/showrules")
local style = require("src/style")
local util = require("src/util")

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
-- The chosen bar's pane: a name row, the preview, its abilities in TILE_ROWS rows of TILES_ACROSS, then the settings
-- in two columns.
local DETAIL_X = LIST_W + 14
local NAME_Y = 10
local NAME_W = 210
local BUTTON_H = 28
local STYLE_W = 170
local PREVIEW_Y = 48
local PREVIEW_H = 62
local PREVIEW_FILL = 0x3c4a40
local GAP = 3
local TILE = 36
local STEP = TILE + GAP
local GRID_Y = PREVIEW_Y + PREVIEW_H + 8
local TILE_ROWS = 2
local TILES_ACROSS = 12
local GRID_H = TILE_ROWS * STEP - GAP
local LIST_CHOICE_W = 104
local HEAD_Y = GRID_Y + GRID_H + 6
local HEAD_H = 24
local ROWS_Y = HEAD_Y + HEAD_H
local ROW_H = 38
local COLUMN_GAP = 14
-- The search popup's place on the page.
local FIND = { x = 14, y = 12 }
-- The preview's cooling tiles, every third from the first, by the seconds each has left, and its keybinds.
local SAMPLE_SECONDS = { 24, 8, 71 }
local SAMPLE_KEYS = { "Q", "W", "E", "R", "T", "F5", "F6" }
-- The opacity of an ability the game no longer has.
local GONE = 0.3
-- The longest list of bars an ability's row names before it counts them.
local WHERE_CHARS = 24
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
-- tracker, book = src/abilitybook, view = src/view, tooltip, toScreen(x, y) giving a page
-- position's place on the screen, describe(struct) and cooldown(struct) reading an
-- ability's description and its cooldown in seconds, room(tiles) saying whether the game has room for that many more
-- tiles, refresh() redrawing the HUD }. Returns { open, rebuild, close, closePopups, popupOpen, follow, destroy }: open
-- shows the page on the wielded style; rebuild redraws it from settings; close ends a drag and closes its popups, as
-- when the window closes; popupOpen says whether the picker or the tile menu is open; follow runs every frame to
-- move a drag; destroy frees what the scrollbars hold outside the page.
function cooldownpage.create(page, width, height, deps)
  local saved = deps.saved
  local tracker = deps.tracker
  local book = deps.book
  local manager = {}
  local detailW = width - DETAIL_X - 14
  local detailRight = DETAIL_X + detailW
  local picker, editorDrag

  local function changed()
    manager.rebuild()
    deps.refresh()
  end

  -- The style whose lists the page edits, the bar chosen, and whether its Delete button has been clicked once.
  local editStyle = "magic"
  local selected = "major"
  local confirmDelete = false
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

  -- Bars ------------------------------------------------------------------------------------------------

  rect(page, COLOURS.line, LIST_W, 0, 1, height)
  local listRows = {}
  local listBar
  local function scrollBars(to)
    firstBar = listBar.set(to // LIST_ROW * LIST_ROW, #saved.groupNames() * LIST_ROW) // LIST_ROW
    manager.rebuild()
  end
  for i = 1, LIST_ROWS do
    local y = LIST_Y + (i - 1) * LIST_ROW
    local r = {
      hit = hitArea(rect(page, COLOURS.panel, 0, y, LIST_W, LIST_ROW)),
      title = text(page, FONTS.body, ui.AlignMode.TOPLEFT, 12, y + 5, LIST_W - 52, 20),
      note = text(page, FONTS.small, ui.AlignMode.TOPLEFT, 12, y + 24, LIST_W - 40, 14),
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
  -- A scrollbar h tall at x, y in a layer of its own, hidden while there is nothing to scroll.
  local function addScrollbar(x, y, h, onScroll)
    local layer = draw.new(ui.Layer, page)
    draw.pos(layer, x, y)
    draw.size(layer, scrollbar.WIDTH, h)
    return scrollbar.create(layer, 0, 0, h, onScroll), layer
  end
  local listBarLayer, gridBarLayer
  listBar, listBarLayer = addScrollbar(LIST_W - scrollbar.WIDTH, LIST_Y, LIST_ROWS * LIST_ROW, scrollBars)
  for _, r in ipairs(listRows) do
    listBar.wheel(r.hit)
  end

  -- Shows a bar just added, at the end of the list.
  local function chooseNew(name)
    select(name)
    firstBar = math.max(0, #saved.groupNames() - LIST_ROWS)
    changed()
  end
  local newBar = button(page, "New bar", 12, 0, LIST_W - 24, 30, "dark", function()
    chooseNew(saved.addGroup())
  end)

  -- Name row --------------------------------------------------------------------------------------------

  local nameField = controls.inputField(page, DETAIL_X, NAME_Y, NAME_W, BUTTON_H, 20)
  -- The bar whose title the field shows; a change arriving after another bar was chosen is ignored.
  local nameFor = nil
  controls.onEdit(nameField, function(_, _, contents)
    if nameFor == selected and saved.setGroup(nameFor, "title", contents or "") then
      changed()
    end
  end)
  button(page, "Duplicate", DETAIL_X + NAME_W + 10, NAME_Y, 96, BUTTON_H, "dark", function()
    if not deps.room(#saved.keys(selected, editStyle)) then
      say("The game has no room for more icons")
      return
    end
    chooseNew(saved.duplicateGroup(selected))
  end)
  local deleteButton
  deleteButton = button(page, "Delete", DETAIL_X + NAME_W + 116, NAME_Y, 110, BUTTON_H, "dark", function()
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

  rect(page, COLOURS.line, DETAIL_X, PREVIEW_Y, detailW, PREVIEW_H)
  local stage = draw.new(ui.Layer, page)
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
  local preview = deps.view.cooldownGroup(stage, stageTooltip)

  local function showPreview(group, models)
    local count = math.min(#models, (detailW - 20) // (group.size + group.gap))
    local tiles = {}
    for i = 1, count do
      local cooling = i % 3 == 1 and SAMPLE_SECONDS[i // 3 % #SAMPLE_SECONDS + 1] or nil
      tiles[i] = {
        key = models[i].key,
        name = models[i].name,
        initials = models[i].initials,
        icon = models[i].icon,
        keybind = SAMPLE_KEYS[(i - 1) % #SAMPLE_KEYS + 1],
        ready = cooling == nil,
        remaining = cooling,
      }
    end
    local shown = savedgroups.bar(group)
    shown.perRow, shown.grow, shown.readyFlash = math.max(1, count), "down", false
    preview.setLook(style.look(saved.appearance(), editStyle))
    preview.configure(shown)
    preview.update(tiles)
    local b = preview.bounds
    draw.pos(preview.layer, (detailW - 2 - b.w) // 2 - b.x, (PREVIEW_H - 2 - b.h) // 2 - b.y)
  end

  -- Abilities -------------------------------------------------------------------------------------------

  -- Page position of the ith tile shown.
  local function slotPos(i)
    return DETAIL_X + (i - 1) % TILES_ACROSS * STEP, GRID_Y + (i - 1) // TILES_ACROSS * STEP
  end

  -- The area the tiles scroll over, which takes the wheel between them.
  local gridBack = hitArea(rect(page, COLOURS.panel, DETAIL_X, GRID_Y, TILES_ACROSS * STEP, GRID_H))
  local gridBar
  local function gridRows()
    return #saved.keys(selected, editStyle) // TILES_ACROSS + 1
  end
  local function scrollGrid(to)
    local max = math.max(0, gridRows() - TILE_ROWS)
    firstRow = clamp(to > firstRow * STEP and math.ceil(to / STEP) or to // STEP, 0, max) // 1
    manager.rebuild()
  end
  gridBar, gridBarLayer = addScrollbar(DETAIL_X + TILES_ACROSS * STEP, GRID_Y, GRID_H, scrollGrid)
  gridBar.wheel(gridBack)

  -- An editor tile as a draw.group. Its edge is the hit area, which src/dragdrop drags.
  local function tile()
    local group = draw.group()
    local t = {
      group = group,
      size = TILE,
      edge = group.add(hitArea(rect(page, COLOURS.border, 0, 0, TILE, TILE)), 0, 0),
      bg = group.add(rect(page, COLOURS.editorTile, 0, 0, TILE - 2, TILE - 2), 1, 1),
      icon = group.add(draw.new(ui.Sprite, page), 1, 1),
      initials = group.add(text(page, FONTS.small, ui.AlignMode.TOPLEFT, 0, 0, TILE - 6, 12), 4, TILE - 15),
    }
    draw.size(t.icon, TILE - 2, TILE - 2)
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
  local plusEdge = plus.add(hitArea(rect(page, COLOURS.bronze, 0, 0, TILE, TILE)), 0, 0)
  plus.add(rect(page, COLOURS.sidebar, 0, 0, TILE - 2, TILE - 2), 1, 1)
  local glyph = plus.add(text(page, FONTS.seconds, ui.AlignMode.CENTRE, 0, 0, TILE, TILE), 0, 0)
  set(glyph, "content", "+")
  set(glyph, "rgb", COLOURS.accent)
  on(plusEdge, "ONCLICK", function()
    manager.openPicker()
  end)

  -- Whether the bar holds a list for each style or one for all of them.
  local listChoices = {}
  for i, choice in ipairs({ { false, "Per style" }, { true, "Every style" } }) do
    local x = detailRight - (3 - i) * LIST_CHOICE_W + 4
    listChoices[i] = controls.option(page, choice[2], x, GRID_Y, LIST_CHOICE_W - 4, BUTTON_H, function()
      setting("shared")(choice[1])
    end)
    listChoices[i].shared = choice[1]
  end

  -- Settings --------------------------------------------------------------------------------------------

  local columnW = (detailW - COLUMN_GAP) // 2
  local rightX = DETAIL_X + columnW + COLUMN_GAP
  for x, title in pairs({ [DETAIL_X] = "Look", [rightX] = "When to show" }) do
    set(text(page, FONTS.body, ui.AlignMode.TOPLEFT, x, HEAD_Y, 120, HEAD_H), "content", title)
  end
  notice = text(page, FONTS.body, ui.AlignMode.BOTTOMRIGHT, DETAIL_X + 60, HEAD_Y, columnW - 60, HEAD_H)
  set(notice, "rgb", COLOURS.accent)

  local function rowY(i)
    return ROWS_Y + (i - 1) * ROW_H
  end
  local function leftRow(i, label)
    return ruleform.row(page, i, DETAIL_X, rowY(i), columnW, ROW_H, label)
  end
  local function leftStepper(i, field, low, high, step)
    local x = DETAIL_X + columnW - 14 - controls.STEPPER_W
    return controls.stepper(page, x, rowY(i) + (ROW_H - 28) // 2, low, high, step, setting(field))
  end
  local controlsBy = {}
  leftRow(1, "Icon size")
  controlsBy.size = leftStepper(1, "size", savedgroups.SIZE_MIN, savedgroups.SIZE_MAX, 1)
  local perRowLabel = leftRow(2, "Icons per row")
  controlsBy.perRow = leftStepper(2, "perRow", 1, savedgroups.PER_ROW_MAX, 1)
  leftRow(3, "Spacing")
  controlsBy.gap = leftStepper(3, "gap", 0, savedgroups.GAP_MAX, 1)
  leftRow(4, "Grow")
  leftRow(5, "Keybinds")
  controlsBy.keybinds = ruleform.check(page, DETAIL_X, rowY(5), columnW, ROW_H, setting("keybinds"))
  leftRow(6, "Seconds left")
  controlsBy.seconds = ruleform.check(page, DETAIL_X, rowY(6), columnW, ROW_H, setting("seconds"))
  leftRow(7, "Cooling opacity %")
  controlsBy.cooling = leftStepper(7, "cooling", 0, 100, 2)
  controlsBy.grow = ruleform.dropdown(page, DETAIL_X, rowY(4), columnW, ROW_H, GROWS, setting("grow"))

  -- The rows under the rule's, built before it so its dropdowns open over them.
  local function rightY(i)
    return rowY(ruleform.ROWS + i)
  end
  for i, label in ipairs({ "Show abilities", "Border when ready", "Flash when ready" }) do
    ruleform.row(page, ruleform.ROWS + i, rightX, rightY(i), columnW, ROW_H, label)
  end
  controlsBy.readyBorder = ruleform.check(page, rightX, rightY(2), columnW, ROW_H, setting("readyBorder"))
  controlsBy.readyFlash = ruleform.check(page, rightX, rightY(3), columnW, ROW_H, setting("readyFlash"))
  controlsBy.abilities =
    ruleform.dropdown(page, rightX, rightY(1), columnW, ROW_H, savedgroups.ABILITIES, setting("abilities"))
  controlsBy.rule = ruleform.create(page, rightX, ROWS_Y, columnW, ROW_H, "Show bar", showrules.SHOWS, setting("rule"))

  -- The style whose list a bar with one for each shows here.
  local styleList = controls.dropdown(page, detailRight - STYLE_W, NAME_Y, STYLE_W, BUTTON_H, function(id)
    editStyle = id
    firstRow = 0
    manager.closePopups()
    manager.rebuild()
  end)

  -- Redraw ----------------------------------------------------------------------------------------------

  local function showBars()
    local names = saved.groupNames()
    firstBar = math.min(firstBar, math.max(0, #names - LIST_ROWS))
    set(listBarLayer, "hidden", #names <= LIST_ROWS)
    listBar.set(firstBar * LIST_ROW, #names * LIST_ROW)
    for i, r in ipairs(listRows) do
      local name = names[firstBar + i]
      r.name = name
      hideAll({ r.hit, r.title, r.note, r.count }, name == nil)
      if name ~= nil then
        local group = saved.group(name)
        local chosen = name == selected
        set(r.hit, "rgb", chosen and COLOURS.accent or COLOURS.panel)
        set(r.title, "content", group.title)
        set(r.note, "content", showrules.summary(group.rule) or (group.shared and "" or "Per style"))
        set(r.count, "content", tostring(#saved.keys(name, editStyle)))
        draw.pos(r.count, LIST_W - (#names > LIST_ROWS and 60 or 50), r.hit.y)
        for _, label in ipairs({ r.title, r.note, r.count }) do
          set(label, "rgb", chosen and COLOURS.accentText or COLOURS.text)
          set(label, "isShadowed", not chosen)
        end
      end
    end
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
        hideAll({ t.edge, t.bg }, false)
        draw.iconOrInitials(t.icon, t.initials, model)
        -- An ability the game no longer has stays on the bar, dim, so it can be removed.
        set(t.icon, "alpha", book.available(t.key) and 1 or GONE)
      end
    end
    plus.place(slotPos(count + 1))
    plus.set("hidden", count >= #editorTiles)
  end

  function manager.rebuild()
    if saved.group(selected) == nil then
      selected = "major"
    end
    local group = saved.group(selected)
    showBars()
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
    local keys = saved.keys(selected, editStyle)
    local models = tracker.tiles(keys, {})
    showTiles(keys, models)
    showPreview(group, models)
    for field, control in pairs(controlsBy) do
      control.show(group[field])
    end
    local columns = group.grow == "left" or group.grow == "right"
    set(perRowLabel, "content", columns and "Icons per column" or "Icons per row")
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

  -- Tile menu: one Remove row under the clicked tile.
  local menu = draw.new(ui.Layer, page)
  draw.size(menu, 140, 30)
  hitArea(rect(menu, COLOURS.border, 0, 0, 140, 30))
  local menuKey = nil
  button(menu, "Remove", 1, 1, 138, 28, "dark", function()
    if menuKey ~= nil then
      saved.remove(selected, editStyle, menuKey)
      manager.closePopups()
      changed()
    end
  end)

  editorDrag = dragdrop.create(page, TILE // 2, {
    press = function(t)
      if t.key == nil then
        return false
      end
      manager.closePopups()
      return true
    end,
    ghost = function(t)
      return tracker.tiles({ t.key }, {})[1]
    end,
    start = function(t)
      t.group.set("alpha", 0.3)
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
      local action = editor.dropAction(saved.keys(selected, editStyle), t.key, target)
      if action == nil then
        return
      end
      if action.op == "swap" then
        saved.swap(t.key, action.other, selected, editStyle)
      else
        saved.move(t.key, selected, editStyle, action.index)
      end
      changed()
    end,
    click = function(t)
      menuKey = t.key
      draw.pos(menu, t.group.x, t.group.y + TILE + 4)
      set(menu, "hidden", false)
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
  listBar.grip(page, LIST_W - scrollbar.WIDTH, LIST_Y)
  gridBar.grip(page, DETAIL_X + TILES_ACROSS * STEP, GRID_Y)

  -- Picker ----------------------------------------------------------------------------------------------

  local function holds(name, key)
    return util.indexOf(saved.keys(name, editStyle), key) ~= nil
  end

  -- Puts row's ability on the chosen bar or takes it off. Returns why not when the game has no room for its icon.
  local function choose(row, add)
    if not add then
      saved.remove(selected, editStyle, row.key)
    else
      if not deps.room(1) then
        return "The game has no room for more icons"
      end
      -- The name and icon are kept for when the game's books cannot be read.
      if saved.known()[row.key] == nil and presets.INFO[row.key] == nil then
        saved.learn(row.key, row.name, row.sprite)
        tracker.seed({ [row.key] = { name = row.name, icon = row.sprite, forms = row.forms } })
      end
      saved.add(selected, editStyle, row.key)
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

  function manager.closePopups()
    set(menu, "hidden", true)
    menuKey = nil
    picker.close()
  end

  function manager.open()
    editStyle = tracker.style() or editStyle
    manager.rebuild()
  end

  function manager.close()
    editorDrag.cancel()
    listBar.cancel()
    gridBar.cancel()
    manager.closePopups()
    confirmDelete = false
  end

  function manager.popupOpen()
    return picker.isOpen() or menuKey ~= nil
  end

  function manager.follow()
    editorDrag.follow()
    listBar.follow()
    gridBar.follow()
    picker.follow()
  end

  function manager.destroy()
    listBar.destroy()
    gridBar.destroy()
    picker.destroy()
  end

  manager.closePopups()
  return manager
end

return cooldownpage
