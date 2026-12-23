-- The options window's Buffs page: a list down the left of buffs on you, debuffs on you, debuffs you inflict, a line,
-- then each custom buff group, each with a tick box that turns it on or off. Right of it the chosen entry's tab
-- scrolls: a custom group's name and Delete, the src/options/bufficons groups of icons beside the
-- src/options/buffpanel that edits one, then src/options/buffsections.
local alerts = require("src/settings/alerts")
local auralists = require("src/track/auralists")
local buffpanel = require("src/options/buffpanel")
local buffscroll = require("src/options/buffscroll")
local buffsearch = require("src/options/buffsearch")
local buffsections = require("src/options/buffsections")
local bufficons = require("src/options/bufficons")
local bufftabs = require("src/options/bufftabs")
local colourpicker = require("src/options/colourpicker")
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local labels = require("src/settings/labels")
local modules = require("src/data/modules")
local savedauras = require("src/settings/savedauras")
local sidelist = require("src/ui/sidelist")
local style = require("src/settings/style")
local timerbars = require("src/settings/timerbars")
local util = require("src/lib/util")

local buffspage = {}

local MARGIN = 24
-- The list down the left: its width, where it starts, and the gap each side of the line between the tabs and the
-- groups.
local LIST_W = 170
local LIST_Y = 8
local LINE_GAP = 6
local TITLE_CHARS = 16
local BUTTON_H = 28
-- A custom group's name field and Delete button, or the check that hides the game's own bar, at the top of a tab, and
-- how much of the line that check and its name take. The icons start under them.
local NAME_Y = 14
local NAME_W = 200
local DELETE_W = 110
local CHECK = 20
local HIDE_W = 260
-- The gap Display and Labels leave before the scrollbar.
local SECTION_PAD = 12
local SEARCH_Y = 84
local SEARCH_H = 440
-- An icon's bar colours: Default, its row's, then each named colour.
local BAR_CHOICES = { { id = "row", label = "Default" }, table.unpack(style.COLOURS) }

-- n with word, made plural unless n is 1.
local function counted(n, word)
  return n .. " " .. word .. (n == 1 and "" or "s")
end

-- The list, height tall on window, for tab, the page's tab shown. pick(id) shows another. Returns the src/ui/sidelist
-- of custom groups, whose show(lists) draws the tabs too, each counting what src/track/auralists' lists hold for it.
local function buffList(window, height, tab, pick)
  local saved, state = tab.saved, tab.state
  local function show(entry, title, count, on, picked)
    entry.show(title, on and count or "Off", picked)
    entry.tick.show(on)
  end

  local entries = {}
  for i, def in ipairs(bufftabs.TABS) do
    entries[i] = sidelist.entry(window, LIST_W, 12, sidelist.END_W, function()
      pick(def.id)
    end, function(ticked)
      modules.set(saved, def.module, ticked)
      tab.changed()
    end)
    entries[i].group.place(0, LIST_Y + (i - 1) * sidelist.ROW_H)
  end
  -- The list's edge and the line under the tabs, on one canvas.
  local lineY = LIST_Y + #bufftabs.TABS * sidelist.ROW_H + LINE_GAP
  local edges = draw.new(ui.Canvas, window)
  draw.pos(edges, 0, 0)
  draw.size(edges, LIST_W + 1, height)
  edges:AddRectangle(LIST_W, 0, 1, height, draw.opaque(draw.WINDOW.line))
  edges:AddRectangle(0, lineY, LIST_W, 2, draw.opaque(draw.WINDOW.line))

  -- As many groups as fit between the line and New buff bar.
  local groupsY = lineY + 2 + LINE_GAP
  local rows = math.max(1, (height - groupsY - BUTTON_H - 20) // sidelist.ROW_H)
  local list = sidelist.create(window, groupsY, LIST_W, rows, state, {
    names = function()
      return saved.buffGroupNames()
    end,
    movable = function()
      return #saved.buffGroupNames()
    end,
    title = function(name)
      return saved.buffGroup(name).title
    end,
    move = function(name, to)
      if saved.moveBuffGroup(name, to) then
        tab.changed()
      end
    end,
    pick = pick,
    tick = function(name, ticked)
      saved.setBuffGroupOn(name, ticked)
      tab.changed()
    end,
    fill = function(entry, name)
      local group = saved.buffGroup(name)
      local title = util.cut(group.title, TITLE_CHARS)
      show(entry, title, counted(#group.sprites, "buff"), group.on, name == state.tab)
    end,
    redraw = tab.redraw,
  })
  local newGroup = controls.button(window, "New buff bar", 12, 0, LIST_W - 24, BUTTON_H, "dark", function()
    local name = saved.addBuffGroup()
    list.last()
    pick(name)
    tab.refresh()
  end)

  local showGroups = list.show
  function list.show(lists)
    local counts = {
      buffs = counted(#lists.combat + #lists.upkeep, "buff"),
      player = counted(#lists.player.tracked + #lists.player.untracked, "debuff"),
      target = counted(#lists.target.tracked + #lists.target.untracked, "debuff"),
    }
    for i, def in ipairs(bufftabs.TABS) do
      local on = modules.BY_ID[def.module].get(saved) == true
      show(entries[i], def.label, counts[def.id], on, def.id == state.tab)
    end
    newGroup.group.place(12, showGroups() + 10)
  end
  return list
end

-- A custom group's name and Delete at the top of its tab. deleted() runs once it is gone. Returns their redraw.
local function nameRow(tab, deleted)
  local saved, scroll, content = tab.saved, tab.scroll, tab.scroll.content
  local field = controls.inputField(content, MARGIN, NAME_Y, NAME_W, BUTTON_H, 20)
  scroll.wheel(field)
  scroll.edge({
    y = NAME_Y,
    h = BUTTON_H,
    clip = function(clipped)
      draw.set(field, "hidden", clipped or not tab.def.custom)
    end,
  })
  -- The group whose name the field shows; a change arriving after another tab was chosen is ignored.
  local nameFor = nil
  controls.onEdit(field, function(_, _, contents)
    if nameFor == tab.def.id and saved.renameBuffGroup(nameFor, contents or "") then
      tab.changed()
    end
  end)
  local x = MARGIN + NAME_W + 10
  local delete = controls.askButton(content, "Delete", "Click to delete", x, NAME_Y, DELETE_W, BUTTON_H, function()
    saved.deleteBuffGroup(tab.def.id)
    deleted()
  end, function(cy)
    return scroll.inView(NAME_Y + cy)
  end)
  scroll.wheel(delete.bg)

  return function()
    delete.group.set("hidden", not tab.def.custom)
    if nameFor ~= tab.def.id then
      nameFor = tab.def.id
      if tab.def.custom then
        draw.set(field, "content", tab.def.label)
      end
    end
  end
end

-- The check at the top of a tab whose rows stand in for one of the game's own bars, which keeps that bar hidden while
-- they show. Returns its redraw, which returns how far down the icons start.
local function hideRow(tab)
  local saved, content = tab.saved, tab.scroll.content
  local hide = controls.check(content, MARGIN, NAME_Y, CHECK, function(ticked)
    saved.setAppearance(tab.def.hides.field, ticked)
    tab.changed()
  end)
  tab.scroll.wheel(hide.check)
  local nameX = MARGIN + CHECK + 10
  local name = draw.windowText(content, draw.FONTS.body, ui.AlignMode.TOPLEFT, nameX, NAME_Y, HIDE_W, 22)
  return function()
    local hides = tab.def.hides
    draw.hideAll({ hide.check, name }, hides == nil)
    if hides ~= nil then
      hide.show(saved.appearance()[hides.field])
      draw.set(name, "content", hides.label)
    end
    return (hides ~= nil or tab.def.custom) and NAME_Y + BUTTON_H + 12 or NAME_Y
  end
end

-- A src/options/pageset page. state keeps the tab chosen, how far it and the list are scrolled, icon, the entry the
-- panel edits or nil, row, the aura row Display and Labels show, and alone, whether Labels shows the chosen icon's.
function buffspage.create(window, windowWidth, height, deps, state)
  local saved = deps.saved
  state.tab, state.scroll = state.tab or "buffs", state.scroll or 0

  -- The tab shown, for the parts of the page: deps, its src/options/bufftabs def, what a part runs after a change,
  -- and the parts others use, scroll, popup, the colour popup, icons and search.
  local tab = setmetatable({ state = state, def = bufftabs.TABS[1] }, { __index = deps })
  function tab.toScreen(x, y)
    return deps.toScreen(LIST_W + 1 + x, y)
  end
  -- An entry's icon or nil, and its { name, info }: an ability key's ability's, or the buff's or debuff's own.
  function tab.icon(entry)
    local _, sprite = savedauras.kindOf(entry)
    return type(sprite) == "string" and deps.ability(sprite).icon or type(sprite) == "number" and sprite or nil
  end
  function tab.info(entry)
    local _, sprite = savedauras.kindOf(entry)
    return type(sprite) == "string" and { name = deps.ability(sprite).name } or deps.auraInfo(sprite)
  end
  -- The icon size of an aura row, from the appearance or a custom group's own.
  function tab.iconSize(row)
    local group = saved.buffGroup(row)
    return group and group.size or saved.appearance()[row .. "Icon"]
  end
  -- The colour popup's setting for the bar colour of the entry entryOf() gives: its own, or the row's.
  function tab.barColourOf(entryOf)
    return {
      choices = BAR_CHOICES,
      get = function()
        local entry = entryOf()
        return entry and saved.auraColour(entry) or "row"
      end,
      rgbOf = function(value)
        local choice = type(value) == "string" and style.find(style.COLOURS, value)
        return type(value) == "number" and value or choice and choice.rgb or timerbars.DEFAULT_RGB.aura
      end,
      set = function(value, unsaved)
        local rgb = type(value) == "number" and value or nil
        if type(value) == "string" and value ~= "row" then
          rgb = style.find(style.COLOURS, value).rgb
        end
        local entry = entryOf()
        if entry ~= nil and saved.setAuraColour(entry, rgb, unsaved) then
          tab.changed()
        end
      end,
    }
  end

  -- The background or border, by field, that entry's icon shows in the group def of a tab with none of its own, and
  -- the one it shows.
  function tab.rowLook(entry, def, field)
    return saved.rowTile(def.row, field, (bufftabs.kindOf(def, entry)))
  end
  -- The src/settings/alerts border or flash, by field, that the row of def gives entry, a buff kept up by its Upkeep
  -- row or by Keep a tile while missing.
  function tab.rowAlert(entry, def, field)
    local kept = def.value == "upkeep" or def.kind == "custom" and saved.keepsUp(entry)
    local shared = alerts.shared(saved.appearance())
    return alerts.of(field, kept, nil, saved.auraTimers(def.row), shared) or alerts.OFF[field]
  end
  function tab.look(entry, def, field)
    local art = saved.auraIcon(entry)
    return art and art[field] or tab.rowLook(entry, def, field)
  end

  -- The aura row whose labels the icon of t, a src/options/bufficons tile, follows: its own, or its tab's first for one
  -- in a group that is no row.
  function tab.rowOf(t)
    return t.def.row or tab.def.labelRows[1].id
  end
  -- The src/settings/labels setting of a row's label id, a src/settings/tileicon AURA_LABELS one, and of the icon of t:
  -- its own, or its row's.
  function tab.rowLabel(row, id)
    local group = saved.buffGroup(row)
    return group and group.labels[id] or saved.appearance().labels[row .. id]
  end
  function tab.label(t, id)
    local art = saved.auraIcon(t.sprite)
    return art and art.labels and art.labels[id] or tab.rowLabel(tab.rowOf(t), id)
  end
  -- Gives the icon of t settings of its own for label id, those it shows by with field set to value. Ones only shown
  -- that match its row's, as when a drag is cancelled, are the row's. Returns whether that changed them.
  function tab.setLabel(t, id, field, value, unsaved)
    local setting = labels.with(tab.label(t, id), field, value)
    if unsaved and labels.same(setting, tab.rowLabel(tab.rowOf(t), id)) then
      setting = nil
    end
    return saved.setAuraIconLabel(t.sprite, id, setting, unsaved)
  end

  local list, showName, showHide, showPanel, showSections
  -- Draws the page, unless an icon is being dragged, so a refresh cannot move the grab area.
  function tab.redraw()
    if tab.icons.dragging() then
      return
    end
    -- A custom group deleted, or gone with the profile, leaves its tab for the first.
    local group = saved.buffGroup(state.tab)
    if savedauras.groupNumber(state.tab) ~= nil and group == nil then
      state.tab = "buffs"
    end
    tab.def = group ~= nil and bufftabs.custom(group) or style.find(bufftabs.TABS, state.tab)
    local choices = { target = saved.tracked("target"), player = saved.tracked("player") }
    local lists = auralists.groups(saved.auras(), choices, saved.orders())
    list.show(lists)
    showName()
    local chosen, bottom = tab.icons.show(lists, showHide())
    showSections(chosen)
    tab.popup.redraw()
    tab.scroll.layout(showPanel(chosen, bottom))
    -- The chosen icon left the tab, as from a right click on the HUD, and its colour popup goes with it.
    if state.icon ~= nil and chosen == nil then
      state.icon = nil
      tab.popup.close()
    end
  end
  function tab.changed()
    tab.redraw()
    deps.refresh()
  end

  local function showTab(id)
    tab.search.close()
    tab.popup.close()
    controls.forgetAsk()
    state.tab, state.scroll, state.icon = id, 0, nil
    tab.redraw()
  end

  -- Everything but the list draws on page, the part of the window right of it.
  local page = draw.new(ui.Layer, window)
  local width = windowWidth - LIST_W - 1
  draw.pos(page, LIST_W + 1, 0)
  draw.size(page, width, height)
  list = buffList(window, height, tab, showTab)
  tab.scroll = buffscroll.create(page, width, height, tab)
  tab.popup = colourpicker.create(page, width, height, saved, tab.redraw)
  local contentW = width - buffscroll.BAR_SPACE
  showHide = hideRow(tab)
  showName = nameRow(tab, function()
    showTab("buffs")
    deps.refresh()
  end)
  showSections = buffsections.create(tab, MARGIN, contentW - MARGIN - SECTION_PAD)
  showPanel = buffpanel.create(tab, contentW - buffpanel.W)
  -- After the rest of the content, so an icon dragged draws over it.
  tab.icons = bufficons.create(tab, contentW - buffpanel.W)
  list.grip()
  -- Over the whole window, list included, as the popup it is.
  local searchH = math.min(SEARCH_H, height - SEARCH_Y - 16)
  tab.search = buffsearch.create(window, MARGIN, SEARCH_Y, windowWidth - 2 * MARGIN, searchH, tab)

  return {
    open = tab.redraw,
    tick = tab.redraw,
    menuEntries = tab.icons.menuEntries,
    follow = function()
      tab.icons.follow()
      tab.search.follow()
      tab.popup.follow()
      tab.scroll.follow()
      list.follow()
    end,
    closePopups = function()
      tab.icons.cancel()
      tab.scroll.cancel()
      list.cancel()
      tab.search.close()
      tab.popup.close()
      deps.tooltip.hide()
    end,
    popupOpen = function()
      return tab.search.isOpen() or tab.popup.isOpen()
    end,
    destroy = function()
      tab.search.destroy()
      tab.popup.destroy()
      tab.scroll.destroy()
      list.destroy()
    end,
  }
end

return buffspage
