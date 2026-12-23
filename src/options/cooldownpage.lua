-- The options window's Cooldown manager page: the list of cooldown bars, and the chosen bar's name, a preview, and
-- tabs for its abilities, how it looks, its labels and when it shows. The lists scroll over a fixed set of parts, so
-- any number of bars and abilities costs the page the same. The list ends with Ammo, whose settings
-- src/options/ammopane draws.
local abilitiestab = require("src/options/abilitiestab")
local ammo = require("src/track/ammo")
local ammopane = require("src/options/ammopane")
local colourpicker = require("src/options/colourpicker")
local controls = require("src/ui/controls")
local cooldownpreview = require("src/options/cooldownpreview")
local cooldowns = require("src/track/cooldowns")
local cooldowntabs = require("src/options/cooldowntabs")
local draw = require("src/ui/draw")
local listdrag = require("src/ui/listdrag")
local savedgroups = require("src/settings/savedgroups")
local showrules = require("src/track/showrules")
local sidelist = require("src/ui/sidelist")
local tabs = require("src/ui/tabs")
local util = require("src/lib/util")

local cooldownpage = {}

local set = draw.set
local text = draw.windowText
local button = controls.button
local FONTS = draw.FONTS
local COLOURS = draw.WINDOW

-- The list of bars down the left.
local LIST_W = 150
local LIST_Y = 8
local LIST_ROWS = 11
-- The list's last entry, which is no bar.
local AMMO = "ammo"
-- The chosen bar's pane: a name row, the preview, then the tabs over their settings.
local DETAIL_X = LIST_W + 14
local NAME_Y = 10
local NAME_W = 210
local BUTTON_H = 28
local STYLE_W = 170
local PREVIEW_Y = 48
local PREVIEW_H = 62
local TABS_Y = PREVIEW_Y + PREVIEW_H + 8
local TAB_W = 116
local TAB_GAP = 6
local CONTENT_Y = TABS_Y + BUTTON_H + 10
local ROW_H = 38
local TABS = {
  { id = "abilities", label = "Abilities" },
  { id = "look", label = "Look" },
  { id = "labels", label = "Labels" },
  { id = "show", label = "When to show" },
}

-- The list of bars and the New bar button under it. bar is the page's chosen bar, and pick(name) chooses another.
-- Returns the src/ui/sidelist, whose show places the button too.
local function barList(page, height, bar, pick, add)
  local saved, state = bar.saved, bar.state
  draw.rect(page, COLOURS.line, LIST_W, 0, 1, height)
  local list = sidelist.create(page, LIST_Y, LIST_W, LIST_ROWS, state, {
    names = function()
      local names = saved.groupNames()
      names[#names + 1] = AMMO
      return names
    end,
    -- Ammo, after the bars, has no grip.
    movable = function()
      return #saved.groupNames()
    end,
    title = function(name)
      return saved.group(name).title
    end,
    move = function(name, to)
      if saved.moveGroup(name, to) then
        bar.changed()
      end
    end,
    pick = pick,
    fill = function(entry, name, scrolls)
      local group = saved.group(name)
      if group == nil then
        entry.show("Ammo", ammopane.note(saved.ammo()), name == state.bar)
        set(entry.count, "content", "")
      else
        local note = showrules.summary(group.rule) or (group.shared and "" or "Per style")
        entry.show(group.title, note, name == state.bar)
        set(entry.count, "content", tostring(#saved.keys(name, state.style)))
      end
      draw.pos(entry.count, LIST_W - (scrolls and 60 or 50), entry.group.y)
    end,
    redraw = bar.redraw,
  })
  -- Each entry ends in how many abilities its bar has.
  for _, entry in ipairs(list.entries) do
    draw.size(entry.note, LIST_W - 28 - listdrag.TEXT_X, 14)
    local count = text(page, FONTS.small, ui.AlignMode.BOTTOMRIGHT, 0, 0, 40, sidelist.ROW_H)
    entry.count = entry.group.add(count, LIST_W - 60, 0)
    entry.labels[3] = entry.count
  end
  local newBar = button(page, "New bar", 12, 0, LIST_W - 24, 30, "dark", add)
  local show = list.show
  function list.show()
    newBar.group.place(12, show() + 10)
  end
  return list
end

-- The bar chosen on the page with deps and state, for the parts of the page: deps with the bar's record, its list of
-- abilities edited and their tiles, and what a part runs after a change. manager is the page, whose open and
-- closePopups that calls.
local function chosenBar(deps, state, manager)
  local saved, tracker = deps.saved, deps.tracker
  local bar = setmetatable({ state = state }, { __index = deps })
  function bar.group()
    return saved.group(state.bar)
  end
  function bar.listId()
    return savedgroups.listId(state.style, state.hands)
  end
  function bar.keys()
    return saved.keys(state.bar, bar.listId())
  end
  -- Whether the list edited is for any hands, as a shared bar's is.
  function bar.anyHands()
    return state.hands == "any" or bar.group().shared
  end
  -- The hands whose ability an icon that shows either shows here: those of the list edited, or with any hands those
  -- whose settings the Abilities tab shows.
  function bar.hands()
    return bar.anyHands() and state.wield or state.hands
  end
  function bar.shown(key)
    return cooldowns.forHands(key, bar.hands())
  end
  bar.missing = deps.unlocks.missing
  local function models(keys)
    return tracker.tiles(keys, {}, nil, nil, { [ammo.KEY] = ammo.tile(ammo.sample(state.style)) })
  end
  -- The tile models of the abilities keys show with no action bar slots, the Ammo in use tile showing a sample for the
  -- style.
  function bar.tiles(keys)
    local shown = {}
    for i, key in ipairs(keys) do
      shown[i] = bar.shown(key)
    end
    return models(shown)
  end
  function bar.name(key)
    return key == ammo.KEY and ammo.NAME or models({ key })[1].name
  end
  -- What a tile of model draws, for draw.iconOrInitials, with the background and border behind it, and the ability's
  -- src/settings/tileicon record or nil.
  function bar.picture(model)
    local art, colours, shape = saved.tileIcon(model.key), saved.tileColours(), saved.appearance().hudBorder
    return {
      icon = art and art.icon or model.icon,
      initials = model.initials,
      background = art and art.background or savedgroups.tile(bar.group(), colours, "background", shape),
      border = art and art.border or savedgroups.tile(bar.group(), colours, "border", shape),
    },
      art
  end
  -- The icon whose settings show, the one last picked or else the first: its place on the bar, and its key, nil on an
  -- empty bar.
  function bar.chosenAt()
    return util.indexOf(bar.keys(), state.icon) or 1
  end
  function bar.chosen()
    return bar.keys()[bar.chosenAt()]
  end
  -- The keys of the icons the preview shows, and which of them is the one chosen: as the HUD, it leaves out what the
  -- player has not unlocked, but for the icon chosen.
  function bar.previewed()
    local keys, at, chosen = {}, 1, bar.chosenAt()
    for i, key in ipairs(bar.keys()) do
      if i == chosen or bar.missing(bar.shown(key)) == nil then
        keys[#keys + 1] = key
        at = i == chosen and #keys or at
      end
    end
    return keys, at
  end
  function bar.choose(key)
    bar.closePopups()
    state.icon, state.sampled = key, nil
    bar.redraw()
  end
  function bar.redraw()
    manager.open()
  end
  function bar.changed()
    manager.open()
    deps.refresh()
  end
  function bar.closePopups()
    manager.closePopups()
  end
  return bar
end

-- A src/options/pageset page. It starts on the wielded style. state keeps the bar and tab chosen, the style and hands
-- whose list of a per-style bar it edits, "any" for the style's own, how far its lists are scrolled, and the icon whose
-- settings show, with the hands for one that shows either of two abilities and the label the preview samples on it.
function cooldownpage.create(page, width, height, deps, state)
  local saved = deps.saved
  local tracker = deps.tracker
  local manager = {}
  local detailW = width - DETAIL_X - 14
  state.bar = state.bar or "major"
  state.style = state.style or tracker.style() or "magic"
  state.hands, state.wield = state.hands or "any", state.wield or "two"
  state.firstRow = state.firstRow or 0
  state.ammo = state.ammo or {}

  local bar = chosenBar(deps, state, manager)

  local notice
  local function say(line)
    set(notice, "content", line or "")
  end

  local function select(name)
    state.bar, state.firstRow = name, 0
    say(nil)
    manager.closePopups()
  end

  local list
  -- Shows a bar just added, at the end of the list.
  local function chooseNew(name)
    select(name)
    list.last()
    bar.changed()
  end
  list = barList(page, height, bar, function(name)
    select(name)
    manager.open()
  end, function()
    chooseNew(saved.addGroup())
  end)

  -- The chosen bar's settings, hidden while the Ammo entry is chosen, and the Ammo entry's pane, built on its first
  -- visit, both under the popups built after them.
  local detail = draw.new(ui.Layer, page)
  draw.size(detail, width, height)
  local ammoLayer = draw.new(ui.Layer, page)
  draw.size(ammoLayer, width, height)
  local ammoPane = nil
  bar.popup = colourpicker.create(page, width, height, saved, bar.redraw)

  local nameField = controls.inputField(detail, DETAIL_X, NAME_Y, NAME_W, BUTTON_H, 20)
  -- The bar whose title the field shows; a change arriving after another bar was chosen is ignored.
  local nameFor = nil
  controls.onEdit(nameField, function(_, _, contents)
    if nameFor == state.bar and saved.setGroup(nameFor, "title", contents or "") then
      bar.changed()
    end
  end)
  button(detail, "Duplicate", DETAIL_X + NAME_W + 10, NAME_Y, 96, BUTTON_H, "dark", function()
    if not deps.room(#bar.keys()) then
      say("The game has no room for more icons")
      return
    end
    chooseNew(saved.duplicateGroup(state.bar))
  end)
  local deleteX = DETAIL_X + NAME_W + 116
  local deleteButton = controls.askButton(
    detail,
    "Delete",
    "Click to delete",
    deleteX,
    NAME_Y,
    110,
    BUTTON_H,
    function()
      local name = state.bar
      select("major")
      saved.deleteGroup(name)
      bar.changed()
    end
  )

  local showPreview = cooldownpreview.create(detail, DETAIL_X, PREVIEW_Y, detailW, PREVIEW_H, deps)

  local noticeX = DETAIL_X + #TABS * (TAB_W + TAB_GAP)
  local noticeW = DETAIL_X + detailW - noticeX
  notice = text(detail, FONTS.body, ui.AlignMode.BOTTOMRIGHT, noticeX, TABS_Y, noticeW, BUTTON_H)
  set(notice, "rgb", COLOURS.accent)

  local box = { x = DETAIL_X, y = CONTENT_Y, w = detailW, rowH = ROW_H }
  -- The Abilities tab, once it is built.
  local abilities = nil
  local function onAbilities(name, ...)
    if abilities ~= nil then
      return abilities[name](...)
    end
  end
  local builds = {
    abilities = function(layer)
      abilities = abilitiestab.create(layer, page, width, height, box, bar)
      return abilities.show
    end,
  }
  for id, build in pairs({ look = cooldowntabs.look, labels = cooldowntabs.labels, show = cooldowntabs.rules }) do
    builds[id] = function(layer)
      return build(layer, box, bar)
    end
  end
  local showTab = tabs.create(
    detail,
    { x = DETAIL_X, y = TABS_Y, w = TAB_W },
    width,
    height,
    TABS,
    state,
    builds,
    function()
      manager.closePopups()
      manager.open()
    end
  )

  -- The style whose list a bar with one for each shows here, over the tabs its list opens on.
  local styleX = DETAIL_X + detailW - STYLE_W
  local styleList = controls.dropdown(detail, styleX, NAME_Y, STYLE_W, BUTTON_H, function(id)
    state.style, state.firstRow = id, 0
    manager.closePopups()
    manager.open()
  end)
  -- What it was last drawn for.
  local stylesFor = {}
  local function showStyles(group)
    set(styleList.list, "hidden", group.shared)
    local wielded = tracker.style()
    if stylesFor.wielded == wielded and stylesFor.edited == state.style then
      return
    end
    stylesFor.wielded, stylesFor.edited = wielded, state.style
    local entries = {}
    for i, name in ipairs(showrules.STYLES) do
      entries[i] = { id = name, name = showrules.STYLE_LABELS[name] .. (name == wielded and ", wielded" or "") }
    end
    styleList.show(entries, state.style)
  end

  local function showAmmo()
    if ammoPane == nil then
      ammoPane = ammopane.create(ammoLayer, width, height, {
        x = DETAIL_X,
        w = detailW,
        previewY = NAME_Y,
        previewH = PREVIEW_Y + PREVIEW_H - NAME_Y,
        tabsY = TABS_Y,
        contentY = CONTENT_Y,
      }, bar, state.ammo)
    end
    ammoPane.show()
  end

  local function showBar()
    local group = bar.group()
    if nameFor ~= state.bar then
      nameFor = state.bar
      draw.forget(nameField, "content")
      set(nameField, "content", group.title)
    end
    deleteButton.group.set("hidden", savedgroups.customNumber(state.bar) == nil)
    showStyles(group)
    local keys, chosenAt = bar.previewed()
    showPreview(group, bar.tiles(keys), state.style, chosenAt, state.sampled)
    showTab()
  end

  -- The deps.unlocks.version drawn, and whether the player has changed combat style since.
  local unlocksDrawn, restyled = nil, false

  function manager.open()
    unlocksDrawn, restyled = deps.unlocks.version(), false
    if state.bar ~= AMMO and bar.group() == nil then
      state.bar = "major"
    end
    list.show()
    set(detail, "hidden", state.bar == AMMO)
    set(ammoLayer, "hidden", state.bar ~= AMMO)
    if state.bar == AMMO then
      showAmmo()
    else
      showBar()
    end
    bar.popup.redraw()
  end

  function manager.restyle()
    restyled = true
  end

  -- Draws the page again once the combat style or what the player has unlocked has changed, and an open search with the
  -- unlocks. A redraw puts a dragged icon or bar back in its place, so one waits for the drop.
  function manager.tick()
    local unlocked = unlocksDrawn ~= deps.unlocks.version()
    if not (unlocked or restyled) or list.dragging() or onAbilities("dragging") then
      return
    end
    manager.open()
    if unlocked then
      onAbilities("refill")
    end
  end

  function manager.closePopups()
    bar.popup.close()
    controls.forgetAsk()
    onAbilities("closePopups")
  end

  function manager.close()
    onAbilities("cancel")
    list.cancel()
    manager.closePopups()
  end

  function manager.menuEntries(e, add)
    onAbilities("menuEntries", e, add)
  end

  function manager.popupOpen()
    return bar.popup.isOpen() or onAbilities("popupOpen") == true
  end

  function manager.follow()
    list.follow()
    bar.popup.follow()
    onAbilities("follow")
  end

  function manager.destroy()
    list.destroy()
    bar.popup.destroy()
    onAbilities("destroy")
  end

  list.grip()
  return manager
end

return cooldownpage
