-- The options window's Buffs page: a list down the left of buffs on you, debuffs on you, debuffs you inflict, a
-- line, then each custom buff group, made with New buff bar, each entry with a tick box that turns it on or off and a
-- count under its name. Right of the list, the chosen entry's tab scrolls by pixels, moved by the wheel and a
-- scrollbar. A custom group's tab starts with its name and Delete. Then come wrapping groups of icons in their sorted
-- order. Dragging an icon swaps it with the icon it lands on or inserts it between two, within its group or into
-- another, as the cooldown editor does. Clicking one shows it in the panel on the right, which sets its group, Keep up
-- for upkeep buffs and the weapons it shows with. An icon is tagged with the styles it shows with, and hovering shows
-- its name. A group that is a HUD aura row sets its Icon size between its heading and its icons, and ends its icons
-- with a + tile that opens a src/aurasearch popup over every effect of the tab's kind the game defines, which puts
-- what is picked in that group. A custom group's tab has no panel, and its + adds buffs and debuffs of every kind to it
-- or takes them out.
-- Under the icons and the panel, Display sets whether the tab's chosen HUD aura row shows as icons or src/timerbars
-- bars, with the tab's icon style beside it, and Labels sets the row's labels. Display and Labels each hide once
-- scrolled wholly out of view, a number field reaching past the view's edge shows no text, the name field and each
-- dropdown show only while wholly in view, and an icon takes a press only while wholly in view. Every other click
-- that reports where it landed counts only where it shows; tick boxes and the steppers' buttons report nothing.
local auralists = require("src/auralists")
local aurasearch = require("src/aurasearch")
local colourpicker = require("src/colourpicker")
local dragdrop = require("src/dragdrop")
local controls = require("src/controls")
local draw = require("src/draw")
local editor = require("src/editor")
local labels = require("src/labels")
local labeltable = require("src/labeltable")
local modules = require("src/modules")
local presets = require("src/presets")
local ruleform = require("src/ruleform")
local scrollbar = require("src/scrollbar")
local search = require("src/search")
local savedappearance = require("src/savedappearance")
local savedauras = require("src/savedauras")
local showrules = require("src/showrules")
local style = require("src/style")
local timerform = require("src/timerform")
local timerbars = require("src/timerbars")
local listdrag = require("src/listdrag")
local tileicon = require("src/tileicon")
local util = require("src/util")

local buffspage = {}

local set = draw.set
local rect = draw.rect
local text = draw.windowText
local hitArea = draw.hitArea
local FONTS = draw.FONTS
local COLOURS = draw.WINDOW
local SIZE = 30
local GAP = 3
local STEP = SIZE + GAP
-- Icons a tab can show, and the side of a Keep up mark.
local TILES = 120
local MARK = 11
-- Untracked and hidden icons draw dim inside a dashed box.
local DIM = 0.38
local MARGIN = 24
-- The list down the left: its width, where it starts, each entry's height and tick box, and the gap each side of the
-- line between the rows and the buff groups.
local LIST_W = 170
local LIST_Y = 8
local LIST_ROW = 44
local LIST_CHECK = 20
local LINE_GAP = 6
local TAB_H = 28
-- Where the groups start, under a custom group's name row when it has one, and where the panel starts.
local GROUPS_Y = 14
local PANEL_Y = 8
-- The room the scrollbar takes right of the tab, the gap Display and Labels leave before it, the gap above each and
-- the space under the last.
local BAR_SPACE = scrollbar.WIDTH + 8
local SECTION_PAD = 12
local SECTION_GAP = 18
local END_SPACE = 24
local HEADER = 20
local PAD = 6
-- The panel on the right that edits the icon chosen: its width, its padding, its height while it shows its hint, and
-- the characters of an icon's description it has room for.
local PANEL_W = 268
local PANEL_PAD = 14
local PANEL_ICON = 44
local HINT_H = 88
local HINT = "Click an icon to choose its row and the weapons it shows with."
local CUSTOM_HINT = "Click an icon to set its bar colour."
local INFO_CHARS = 100
local HANDS_TAGS = { two = "2H", dual = "DW" }
-- The bar colours an icon's panel offers: Default, the row's, then each named colour.
local BAR_CHOICES = { { id = "row", label = "Default" }, table.unpack(style.COLOURS) }
local LETTERS = { necromancy = "N", magic = "MG", ranged = "R", melee = "ML" }
-- A tag's height and the width of a character in it.
local TAG_H = 11
local TAG_CHAR_W = 6
local SEARCH_Y = 84
local SEARCH_H = 440
-- A sized group's Icon size line: its height, and the stepper's x from the group's left.
local SIZES_H = 36
local OPTION_H = 28
local ICON_X = 76
-- Display's picker of aura rows: where it starts right of its heading and each button's width; its settings rows'
-- height and the gap between their columns.
local PICK_X = 90
local ROW_PICK_W = 140
local DISPLAY_ROW_H = 38
local COLUMN_GAP = 14
-- A tab's icon style: an appearance field and its choices, each with the value it saves.
local AURA_ICONS =
  { { id = "plain", label = "Plain", value = false }, { id = "bars", label = "With bars", value = true } }
local AURA_ICONS_STYLE = { label = "Buff icons", field = "auraBars", choices = AURA_ICONS, iconsOnly = true }
local DEBUFF_EDGES = {}
for i, choice in ipairs(style.DEBUFF_EDGES) do
  DEBUFF_EDGES[i] = { id = choice.id, label = choice.label, value = choice.id }
end
local DEBUFF_EDGE_STYLE = { label = "Debuff border", field = "debuffEdge", choices = DEBUFF_EDGES }

-- Each list entry's tab, by the src/modules module its tick box turns on or off. Each group lists the sprites
-- groups(...) files under kind and value: a buff row, or a debuff kind's
-- tracked or untracked list. row names the HUD aura row a group shows, whose sizes it sets and whose + adds to it.
-- A tab's search lists catalog rows of its kind. Its Display sets the icon style iconStyle names, and its Display and
-- Labels set one of its labelRows at a time, each an aura row with its name in edit mode. Only the first tab lists
-- more than one, which Display's buttons pick between.
local TABS = {
  {
    id = "buffs",
    label = "Buffs on you",
    module = "buffRows",
    find = { kind = "buff", empty = "Find a buff or boss" },
    iconStyle = AURA_ICONS_STYLE,
    labelRows = { { row = "combatBuffs", label = "Combat buffs" }, { row = "upkeepBuffs", label = "Upkeep buffs" } },
    groups = {
      {
        label = "Combat buffs",
        note = "Above the cooldowns row",
        kind = "buff",
        value = "combat",
        row = "combatBuffs",
      },
      {
        label = "Upkeep buffs",
        note = "Below the player frame. K marks Keep up",
        kind = "buff",
        value = "upkeep",
        row = "upkeepBuffs",
      },
      { label = "Hidden", note = "Never shown", kind = "buff", value = "hidden", dim = true },
    },
  },
  {
    id = "player",
    label = "Debuffs on you",
    module = "playerDebuffs",
    find = { kind = "debuff", empty = "Find a debuff or boss" },
    iconStyle = DEBUFF_EDGE_STYLE,
    labelRows = { { row = "playerDebuffs", label = "Player debuffs" } },
    groups = {
      {
        label = "Tracked",
        note = "Shown above the player frame",
        kind = "player",
        value = true,
        row = "playerDebuffs",
      },
      { label = "Not tracked", note = "Seen but not shown", kind = "player", value = false, dim = true },
    },
  },
  {
    id = "target",
    label = "You inflict",
    module = "targetDebuffs",
    find = { kind = "target", empty = "Find a debuff or ability" },
    iconStyle = DEBUFF_EDGE_STYLE,
    labelRows = { { row = "targetDebuffs", label = "Target debuffs" } },
    groups = {
      {
        label = "Tracked",
        note = "Shown above the target frame",
        kind = "target",
        value = true,
        row = "targetDebuffs",
      },
      { label = "Not tracked", note = "Seen but not shown", kind = "target", value = false, dim = true },
    },
  },
}
local MAX_GROUPS = 3
local SIZED = 2
-- The rename field and Delete button on a custom group's first row.
local NAME_W = 200
local DELETE_W = 110
local GROUP_NOTE = "Placed in edit mode"
-- The line under an ability's row in a custom group's search, and each kind of debuff there with the words before its
-- line.
local ABILITY = "Its buff, whatever icon it shows"
local DEBUFFS = {
  { kind = "player", find = "debuff", tag = "Debuff on you" },
  { kind = "target", find = "target", tag = "Debuff you inflict" },
}

-- page: the options window's page layer, width by height. deps: { saved = src/settings, info(sprite) naming
-- an icon as src/icons does, ability(key) giving an ability's { name, icon }, either nil when unknown, wielded()
-- giving the combat style worn or nil, tooltip = view.tooltip, toScreen(x, y) turning page into screen coordinates,
-- refresh() redrawing the HUD, catalog = src/catalog rows, items() giving src/itemindex rows for the buff search,
-- optional, describe(struct) reading a struct's description, room(n) saying whether the HUD has room for n more
-- icons }. Returns { redraw, menuEntries, follow, close, popupOpen,
-- destroy }: redraw draws the page from settings; follow runs each frame to
-- move a drag or a press on the colour popup; close ends a drag and closes the search and the colour popup; popupOpen
-- says whether either is open; destroy frees what their scrollbars and the popup built outside the page.
function buffspage.create(window, windowWidth, height, deps)
  local saved = deps.saved
  -- Everything but the list draws on page, the part of the window right of it.
  local page = draw.new(ui.Layer, window)
  draw.pos(page, LIST_W + 1, 0)
  local width = windowWidth - LIST_W - 1
  draw.size(page, width, height)
  local function toScreen(x, y)
    return deps.toScreen(LIST_W + 1 + x, y)
  end
  -- The width the tab takes left of its scrollbar, and left of the panel.
  local contentW = width - BAR_SPACE
  local bodyW = contentW - PANEL_W
  local cols = (bodyW - 2 * MARGIN - 2 * PAD + GAP) // STEP
  local tab = "buffs"
  -- The TABS entry of tab, from the last redraw.
  local tabDef = nil
  local redraw, drag, finder, openSearch, showPanel, showDisplay, withAbilities, labelsPopup
  -- The icon the panel edits, on the current tab, or nil.
  local chosen = nil
  -- How far the tab is scrolled.
  local scroll = 0

  local function changed()
    redraw()
    deps.refresh()
  end

  -- The colour popup's setting for the bar colour of the buff spriteOf() gives: its own, or the row's.
  local function barColourSetting(spriteOf)
    local function save(value, preview)
      local rgb = type(value) == "number" and value or nil
      if type(value) == "string" and value ~= "row" then
        rgb = style.find(style.COLOURS, value).rgb
      end
      local sprite = spriteOf()
      if sprite ~= nil and saved.setAuraColour(sprite, rgb, preview) then
        changed()
      end
    end
    return {
      choices = BAR_CHOICES,
      value = function()
        local sprite = spriteOf()
        return sprite and saved.auraColour(sprite) or "row"
      end,
      rgbOf = function(value)
        local choice = type(value) == "string" and style.find(style.COLOURS, value)
        return type(value) == "number" and value or choice and choice.rgb or timerbars.DEFAULT_RGB.aura
      end,
      preview = function(value)
        save(value, true)
      end,
      commit = function(value)
        if type(value) == "number" then
          saved.addRecentColour(value)
        end
        save(value)
      end,
      recent = saved.recentColours,
    }
  end

  -- List ------------------------------------------------------------------------------------------------

  local function showTab(id)
    finder.close()
    labelsPopup.close()
    chosen = nil
    tab = id
    scroll = 0
    redraw()
  end
  -- An entry of the list at y: a hit area that shows its tab, its name and count from textX, and a tick box calling
  -- onTick.
  local function listEntry(y, onTick, textX)
    textX = textX or 12
    local r = {
      y = y,
      hit = hitArea(rect(window, COLOURS.panel, 0, y, LIST_W, LIST_ROW)),
      title = text(window, FONTS.body, ui.AlignMode.TOPLEFT, textX, y + 5, LIST_W - 40 - textX, 20),
      count = text(window, FONTS.small, ui.AlignMode.TOPLEFT, textX, y + 24, LIST_W - 40 - textX, 14),
    }
    r.check = controls.check(window, LIST_W - 12 - LIST_CHECK, y + (LIST_ROW - LIST_CHECK) // 2, LIST_CHECK, onTick)
    draw.on(r.hit, "ONCLICK", function()
      if r.id ~= nil then
        showTab(r.id)
      end
    end)
    return r
  end
  local rowEntries = {}
  for i, def in ipairs(TABS) do
    rowEntries[i] = listEntry(LIST_Y + (i - 1) * LIST_ROW, function(ticked)
      modules.set(saved, def.module, ticked)
      changed()
    end)
    rowEntries[i].id = def.id
    set(rowEntries[i].title, "content", def.label)
  end
  -- The list's edge and the line under the rows, on one canvas.
  local lineY = LIST_Y + #TABS * LIST_ROW + LINE_GAP
  local edges = draw.new(ui.Canvas, window)
  draw.pos(edges, 0, 0)
  draw.size(edges, LIST_W + 1, height)
  edges:AddRectangle(LIST_W, 0, 1, height, draw.opaque(COLOURS.line))
  edges:AddRectangle(0, lineY, LIST_W, 2, draw.opaque(COLOURS.line))
  -- An entry for each custom group that fits between the line and New buff bar, showing the groups from firstGroup in
  -- the order made, hidden past the last. A scrollbar beside them scrolls the rest into view.
  local groupsY = lineY + 2 + LINE_GAP
  local GROUP_ROWS = math.max(1, (height - groupsY - TAB_H - 20) // LIST_ROW)
  local firstGroup = 0
  local groupEntries = {}
  -- Each custom group's tab as a TABS entry, by group name, made on first use and kept, scrolled into view or not.
  local groupDefs = {}
  local function groupDef(group)
    local def = groupDefs[group.name]
    if def == nil then
      def = {
        custom = true,
        find = { empty = "Find a buff, debuff or boss" },
        labelRows = { { label = "" } },
        groups = { { note = GROUP_NOTE, kind = "custom" } },
      }
      groupDefs[group.name] = def
    end
    def.id, def.label = group.name, group.title
    def.labelRows[1].row, def.labelRows[1].label = group.name, group.title
    local slot = def.groups[1]
    slot.label, slot.value, slot.row = group.title, group.name, group.name
    return def
  end
  for i = 1, GROUP_ROWS do
    local r
    r = listEntry(groupsY + (i - 1) * LIST_ROW, function(ticked)
      saved.setBuffGroupOn(r.id, ticked)
      changed()
    end, listdrag.TEXT_X)
    groupEntries[i] = r
  end
  local groupBarLayer = draw.new(ui.Layer, window)
  draw.pos(groupBarLayer, LIST_W - scrollbar.WIDTH, groupsY)
  draw.size(groupBarLayer, scrollbar.WIDTH, GROUP_ROWS * LIST_ROW)
  local groupBar
  groupBar = scrollbar.create(groupBarLayer, 0, 0, GROUP_ROWS * LIST_ROW, function(to)
    firstGroup = groupBar.set(scrollbar.snap(to, firstGroup * LIST_ROW, LIST_ROW), #saved.buffGroupNames() * LIST_ROW)
      // LIST_ROW
    redraw()
  end)
  for _, r in ipairs(groupEntries) do
    groupBar.wheel(r.hit)
  end
  -- A grip on each entry drags its group to another place in the list.
  local groupGrips = listdrag.create(window, 0, groupsY, LIST_W, LIST_ROW, GROUP_ROWS, {
    count = function()
      return #saved.buffGroupNames()
    end,
    first = function()
      return firstGroup
    end,
    title = function(index)
      local group = saved.buffGroup(saved.buffGroupNames()[index])
      return group and group.title or ""
    end,
    dim = function(row, dimmed)
      for _, part in ipairs({ groupEntries[row].title, groupEntries[row].count }) do
        set(part, "alpha", dimmed and 0.4 or 1)
      end
    end,
    move = function(from, to)
      if saved.moveBuffGroup(saved.buffGroupNames()[from], to) then
        changed()
      end
    end,
  })
  for _, grip in ipairs(groupGrips.grips) do
    groupBar.wheel(grip)
  end
  local newGroup = controls.button(window, "New buff bar", 12, 0, LIST_W - 24, TAB_H, "dark", function()
    local name = saved.addBuffGroup()
    firstGroup = math.max(0, #saved.buffGroupNames() - GROUP_ROWS)
    showTab(name)
    deps.refresh()
  end)

  -- Shows entry r chosen or not, with count under its name and its tick box ticked while on.
  local function showEntry(r, count, on)
    local picked = r.id == tab
    set(r.hit, "rgb", picked and COLOURS.accent or COLOURS.panel)
    set(r.count, "content", on and count or "Off")
    r.check.show(on)
    for _, label in ipairs({ r.title, r.count }) do
      set(label, "rgb", picked and COLOURS.accentText or COLOURS.text)
      set(label, "isShadowed", not picked)
    end
  end

  -- n with word, made plural unless n is 1.
  local function counted(n, word)
    return n .. " " .. word .. (n == 1 and "" or "s")
  end

  -- Draws the list from groups, src/auralists' groups, each entry counting what its page lists: the buffs in its
  -- rows, every debuff tracked or not, or a custom group's buffs; and gives each custom group's tab its group.
  local function showList(groups)
    local counts = {
      buffs = counted(#groups.combat + #groups.upkeep, "buff"),
      player = counted(#groups.player.tracked + #groups.player.untracked, "debuff"),
      target = counted(#groups.target.tracked + #groups.target.untracked, "debuff"),
    }
    for i, def in ipairs(TABS) do
      showEntry(rowEntries[i], counts[def.id], modules.BY_ID[def.module].get(saved) == true)
    end
    local names = saved.buffGroupNames()
    local scrolls = #names > GROUP_ROWS
    firstGroup = math.min(firstGroup, math.max(0, #names - GROUP_ROWS))
    set(groupBarLayer, "hidden", not scrolls)
    groupBar.set(firstGroup * LIST_ROW, #names * LIST_ROW)
    for i, r in ipairs(groupEntries) do
      local name = names[firstGroup + i]
      local group = saved.buffGroup(name)
      r.id = name
      draw.hideAll({ r.hit, r.title, r.count, r.check.check }, group == nil)
      if group ~= nil then
        set(r.title, "content", util.cut(group.title, 16))
        showEntry(r, counted(#group.sprites, "buff"), group.on)
        -- Clear of the scrollbar while it shows.
        draw.size(r.hit, LIST_W - (scrolls and scrollbar.WIDTH or 0), LIST_ROW)
        local checkX = LIST_W - 12 - LIST_CHECK - (scrolls and scrollbar.WIDTH or 0)
        draw.pos(r.check.check, checkX, r.y + (LIST_ROW - LIST_CHECK) // 2)
      end
    end
    groupGrips.show()
    newGroup.group.place(12, groupsY + math.min(#names, GROUP_ROWS) * LIST_ROW + 10)
  end

  -- Scrolling -------------------------------------------------------------------------------------------

  local viewport = draw.new(ui.Layer, page)
  draw.size(viewport, width, height)
  local viewportBg = hitArea(rect(viewport, COLOURS.panel, 0, 0, width, height))
  -- Everything right of the list but the scrollbar, moved up by the scroll.
  local content = draw.new(ui.Layer, viewport)
  local contentH = 0
  -- The parts under the icons in page order, each { layer, y, h }, which relayout places and which hide once scrolled
  -- wholly out of view; and the parts that show only while wholly in view, each { y, h, fit(inside), section }, y on
  -- section's layer, or on the content without one.
  local sections = {}
  local edged = {}
  local bar

  -- Whether content y shows in the view.
  local function inView(y)
    return y >= scroll and y < scroll + height
  end

  -- Scrolls to y, kept in range, unless an icon is being dragged. A scroll that moves hides the tooltip and closes the
  -- colour popup.
  local function scrollTo(y)
    if drag ~= nil and drag.dragging() then
      return
    end
    local to = bar.set(y, contentH)
    local moved = to ~= scroll
    scroll = to
    draw.pos(content, 0, -scroll)
    for _, s in ipairs(sections) do
      set(s.layer, "hidden", s.y + s.h <= scroll or s.y >= scroll + height)
    end
    for _, part in ipairs(edged) do
      local top = (part.section and part.section.y or 0) + part.y - scroll
      part.fit(top >= 0 and top + part.h <= height)
    end
    if moved then
      deps.tooltip.hide()
      labelsPopup.close()
    end
  end

  bar = scrollbar.create(viewport, width - scrollbar.WIDTH - 4, 0, height, scrollTo)
  local wheel = bar.wheel
  wheel(viewportBg)

  -- Puts the sections under the icons and the panel, which end at top, sizes the content and keeps the scroll in
  -- range.
  local function relayout(top)
    local y = top
    for _, s in ipairs(sections) do
      y = y + SECTION_GAP
      s.y = y
      draw.pos(s.layer, 0, y)
      draw.size(s.layer, contentW, s.h)
      y = y + s.h
    end
    contentH = y + END_SPACE
    draw.size(content, contentW, contentH)
    scrollTo(scroll)
  end

  -- A click handler that runs onClick(cx, cy) only for a click that lands in view, on a part at content y.
  local function landing(y, onClick)
    return function(cx, cy)
      if inView(y + cy) then
        onClick(cx, cy)
      end
    end
  end

  -- A custom group's name and Delete, which asks for a second click.
  local nameField = controls.inputField(content, MARGIN, GROUPS_Y, NAME_W, TAB_H, 20)
  wheel(nameField)
  edged[#edged + 1] = {
    y = GROUPS_Y,
    h = TAB_H,
    fit = function(inside)
      set(nameField, "hidden", not inside or not (tabDef ~= nil and tabDef.custom))
    end,
  }
  -- The group whose name the field shows; a change arriving after another tab was chosen is ignored.
  local nameFor = nil
  controls.onEdit(nameField, function(_, _, contents)
    if nameFor == tab and saved.renameBuffGroup(nameFor, contents or "") then
      redraw()
      deps.refresh()
    end
  end)
  local confirmDelete = false
  local deleteButton
  local deleteX = MARGIN + NAME_W + 10
  deleteButton = controls.button(
    content,
    "Delete",
    deleteX,
    GROUPS_Y,
    DELETE_W,
    TAB_H,
    "dark",
    landing(GROUPS_Y, function()
      if not confirmDelete then
        confirmDelete = true
        set(deleteButton.label, "content", "Click to delete")
        return
      end
      saved.deleteBuffGroup(tab)
      showTab("buffs")
      deps.refresh()
    end)
  )
  wheel(deleteButton.bg)

  -- Sizes ----------------------------------------------------------------------------------------------

  -- The icon size of the HUD row a group def shows, from the appearance or a custom group's own.
  local function iconSize(def)
    local group = saved.buffGroup(def.row)
    return group and group.size or saved.appearance()[def.row .. "Icon"]
  end

  -- A sized group's Icon size line on its own layer, saving the icon size of slot.def.row. Returns { layer, show(),
  -- field }: field is its number field's part, whose y redraw sets.
  local function sizeLine(slot)
    local layer = draw.new(ui.Layer, content)
    layer:SetSize(bodyW - 2 * MARGIN, SIZES_H)
    set(text(layer, FONTS.body, ui.AlignMode.TOPLEFT, 0, 0, 80, SIZES_H), "content", "Icon size")
    local limits = savedappearance.AURA_ICON
    local icon = controls.stepper(layer, ICON_X, (SIZES_H - OPTION_H) // 2, limits.min, limits.max, 1, function(value)
      local row = slot.def.row
      if value == iconSize(slot.def) then
        return
      end
      if saved.buffGroup(row) ~= nil then
        saved.setBuffGroupSize(row, value)
      else
        saved.setAppearance(row .. "Icon", value)
      end
      changed()
    end)
    for _, c in ipairs({ icon.field, icon.buttons[1], icon.buttons[2] }) do
      wheel(c)
    end
    local field = {
      y = 0,
      h = icon.fieldH,
      fieldY = icon.fieldY,
      fit = function(inside)
        icon.clip(not inside)
      end,
    }
    edged[#edged + 1] = field
    return {
      layer = layer,
      field = field,
      show = function()
        icon.show(iconSize(slot.def))
      end,
    }
  end

  -- The sprite of an icon a group lists, and its { name, info }: an ability key's ability's, or the buff's or debuff's
  -- own.
  local function entryIcon(entry)
    local _, sprite = savedauras.debuffOf(entry)
    sprite = sprite or entry
    return type(sprite) == "string" and deps.ability(sprite).icon or type(sprite) == "number" and sprite or nil
  end
  local function entryInfo(entry)
    local _, sprite = savedauras.debuffOf(entry)
    sprite = sprite or entry
    return type(sprite) == "string" and { name = deps.ability(sprite).name } or deps.info(sprite)
  end

  -- Groups ----------------------------------------------------------------------------------------------

  -- Each group's heading, box and, for the first SIZED, which are the only HUD rows a tab lists, its Icon size line.
  local slots = {}
  for i = 1, MAX_GROUPS do
    local slot = {
      label = text(content, FONTS.body, ui.AlignMode.TOPLEFT, MARGIN, 0, 200, 18),
      note = text(content, FONTS.small, ui.AlignMode.TOPLEFT, MARGIN + 140, 0, bodyW - 2 * MARGIN - 140, 18),
      box = rect(content, COLOURS.row, MARGIN, 0, bodyW - 2 * MARGIN, 0),
    }
    set(slot.note, "rgb", COLOURS.mutedText)
    slot.sizes = i <= SIZED and sizeLine(slot) or nil
    slots[i] = slot
  end
  -- The dashed box round each icon of a dim group, on one canvas over the boxes, as a tab lists one at most, sized
  -- to the groups by redraw.
  local dashes = draw.new(ui.Canvas, content)
  dashes:SetPos(0, 0)
  local dashKey = nil

  -- Each slot's + tile after its icons, which opens the search for its group. Built before the search, which draws
  -- over it.
  for _, slot in ipairs(slots) do
    slot.plus = draw.group()
    local edge = slot.plus.add(hitArea(rect(content, COLOURS.bronze, 0, 0, SIZE, SIZE)), 0, 0)
    slot.plus.add(rect(content, COLOURS.sidebar, 0, 0, SIZE - 2, SIZE - 2), 1, 1)
    local glyph = slot.plus.add(text(content, FONTS.seconds, ui.AlignMode.CENTRE, 0, 0, SIZE, SIZE), 0, 0)
    set(glyph, "content", "+")
    set(glyph, "rgb", COLOURS.accent)
    draw.on(edge, "ONCLICK", function(_, _, cy)
      if inView(slot.plusY + cy) then
        openSearch(slot.def)
      end
    end)
    wheel(edge)
  end

  local tiles = {}
  for i = 1, TILES do
    local t = {
      edge = hitArea(rect(content, COLOURS.border, 0, 0, SIZE, SIZE)),
      background = rect(content, tileicon.BACKGROUND, 0, 0, SIZE - 2, SIZE - 2),
      icon = draw.new(ui.Sprite, content),
      size = SIZE,
    }
    t.icon:SetSize(SIZE - 2, SIZE - 2)
    wheel(t.edge)
    tiles[i] = t
  end

  -- Shows letters on a white mark on tile t, name "tag" at its bottom left or "keep" at its top right, or hides it
  -- when nil. Built when a tile first shows one.
  local function showMark(t, name, letters)
    local m = t[name]
    if m == nil then
      if letters == nil then
        return
      end
      m = { bg = rect(content, COLOURS.highlight, 0, 0, MARK, MARK) }
      m.label = text(content, FONTS.small, ui.AlignMode.CENTRE, 0, 0, MARK, MARK)
      set(m.label, "rgb", COLOURS.darkText)
      set(m.label, "isShadowed", false)
      t[name] = m
    end
    draw.hideAll({ m.bg, m.label }, letters == nil)
    if letters ~= nil then
      local w = name == "keep" and MARK or math.min(SIZE, #letters * TAG_CHAR_W + 5)
      local x, y = t.x, t.y + SIZE - TAG_H
      if name == "keep" then
        x, y = t.x + SIZE - MARK, t.y
      end
      for _, part in pairs(m) do
        draw.pos(part, x, y)
        draw.size(part, w, TAG_H)
      end
      set(m.label, "content", letters)
    end
  end

  -- The outline round the chosen icon.
  local ring = draw.outline(content, COLOURS.ring, 2)
  draw.hideAll(ring, true)

  local feedback = dragdrop.feedback(content, SIZE, GAP)

  -- Each kind's full display order, from the last redraw.
  local orders = {}

  local function sprites(groups, def)
    if def.kind == "custom" then
      return saved.buffGroup(def.value).sprites
    end
    if def.kind == "buff" then
      return groups[def.value]
    end
    return def.value and groups[def.kind].tracked or groups[def.kind].untracked
  end

  -- The saved order kind of a group def: "buffs", "target" or "player".
  local function kindOf(def)
    return (def.kind == "buff" or def.kind == "custom") and "buffs" or def.kind
  end

  -- The tag of an icon that shows with rule: its styles' letters, then its hands, or nil for any weapon.
  local function tagOf(rule)
    if showrules.anyWeapon(rule) then
      return nil
    end
    local tag = ""
    for _, name in ipairs(rule.styles and showrules.STYLES or {}) do
      tag = tag .. (rule.styles[name] and LETTERS[name] or "")
    end
    if rule.styles ~= nil and tag == "" then
      return "-"
    end
    return tag ~= "" and tag or HANDS_TAGS[rule.hands]
  end

  -- Puts sprite in the group def describes.
  local function assign(def, sprite)
    if def.kind == "buff" then
      saved.setAuraCategory(sprite, def.value)
    else
      saved.setTracked(def.kind, sprite, def.value)
    end
  end

  -- Drops t's icon on target, a src/editor drop target, in slot's group: it joins that group at the target,
  -- or trades places and groups with the icon it lands on.
  local function place(t, slot, target)
    if t.def.kind == "custom" then
      local list = { table.unpack(slot.list) }
      local action = editor.dropAction(list, t.sprite, target)
      if action ~= nil and action.op == "swap" then
        local i, j = util.indexOf(list, t.sprite), util.indexOf(list, action.other)
        list[i], list[j] = action.other, t.sprite
      elseif action ~= nil then
        table.remove(list, util.indexOf(list, t.sprite))
        table.insert(list, math.min(action.index, #list + 1), t.sprite)
      end
      if action ~= nil then
        saved.setBuffGroupOrder(t.def.value, list)
        changed()
      end
      return
    end
    local kind = kindOf(t.def)
    local moved = auralists.drop(orders[kind], slot.list, t.sprite, target)
    if moved == nil then
      return
    end
    if slot.def ~= t.def then
      if moved.other ~= nil then
        assign(t.def, moved.other)
      end
      assign(slot.def, t.sprite)
    end
    saved.setOrder(kind, moved.order)
    changed()
  end

  -- Draws the page, unless an icon is being dragged, so a refresh cannot move the grab area.
  function redraw()
    if drag ~= nil and drag.dragging() then
      return
    end
    local choices = { target = saved.tracked("target"), player = saved.tracked("player") }
    local groups = auralists.groups(saved.auras(), choices, saved.orders())
    orders = groups.order
    -- A custom group deleted, or gone with the profile, leaves its tab for the first.
    if savedauras.groupNumber(tab) ~= nil and saved.buffGroup(tab) == nil then
      tab = "buffs"
    end
    showList(groups)
    tabDef = nil
    for _, def in ipairs(TABS) do
      tabDef = def.id == tab and def or tabDef
    end
    local group = saved.buffGroup(tab)
    if group ~= nil then
      tabDef = groupDef(group)
    end
    local custom = tabDef.custom == true
    deleteButton.group.set("hidden", not custom)
    if nameFor ~= tab then
      nameFor = tab
      confirmDelete = false
      if custom then
        draw.forget(nameField, "content")
        set(nameField, "content", tabDef.label)
      end
    end
    set(deleteButton.label, "content", confirmDelete and "Click to delete" or "Delete")
    local y = custom and GROUPS_Y + TAB_H + 12 or GROUPS_Y
    local used = 0
    local ringAt = nil
    local dim = false
    for i, slot in ipairs(slots) do
      local def = tabDef.groups[i]
      draw.hideAll({ slot.label, slot.note, slot.box }, def == nil)
      if slot.sizes ~= nil then
        set(slot.sizes.layer, "hidden", def == nil or def.row == nil)
      end
      slot.def = def
      local addable = def ~= nil and def.row ~= nil
      slot.plus.set("hidden", not addable)
      if def ~= nil then
        local list = sprites(groups, def)
        local spots = #list + (addable and 1 or 0)
        local lines = math.max(1, (spots + cols - 1) // cols)
        local boxY = y + HEADER
        if def.row ~= nil then
          draw.pos(slot.sizes.layer, MARGIN, boxY)
          slot.sizes.field.y = boxY + slot.sizes.field.fieldY
          slot.sizes.show()
          boxY = boxY + SIZES_H
        end
        local boxH = lines * STEP - GAP + 2 * PAD
        set(slot.label, "content", def.label)
        draw.pos(slot.label, MARGIN, y)
        set(slot.note, "content", #list .. ". " .. def.note)
        draw.pos(slot.note, MARGIN + 140, y + 2)
        draw.pos(slot.box, MARGIN, boxY)
        draw.size(slot.box, bodyW - 2 * MARGIN, boxH)
        slot.top = boxY
        slot.bottom = boxY + boxH
        slot.list = list
        slot.lines = lines
        local shown = 0
        for k, sprite in ipairs(list) do
          if used >= TILES then
            break
          end
          used = used + 1
          shown = k
          local t = tiles[used]
          t.sprite = sprite
          t.def = def
          t.x = MARGIN + PAD + ((k - 1) % cols) * STEP
          t.y = boxY + PAD + ((k - 1) // cols) * STEP
          draw.pos(t.edge, t.x, t.y)
          draw.pos(t.background, t.x + 1, t.y + 1)
          draw.pos(t.icon, t.x + 1, t.y + 1)
          local icon = entryIcon(sprite)
          set(t.edge, "hidden", false)
          set(t.background, "hidden", false)
          set(t.background, "alpha", def.dim and DIM or 1)
          set(t.icon, "hidden", icon == nil)
          if icon ~= nil then
            draw.icon(t.icon, icon)
          end
          set(t.icon, "alpha", def.dim and DIM or 1)
          showMark(t, "keep", def.value == "upkeep" and saved.keepsUp(sprite) and "K" or nil)
          showMark(t, "tag", tagOf(saved.auraRule(kindOf(def), sprite)))
          if sprite == chosen then
            ringAt = t
          end
        end
        -- A dim group draws a dashed box around each icon, redrawn only when its icons moved.
        local key = boxY .. ":" .. shown
        if def.dim and dashKey ~= key then
          dashKey = key
          draw.size(dashes, bodyW, boxY + boxH)
          dashes:Clear()
          for k = 1, shown do
            local x = MARGIN + PAD + ((k - 1) % cols) * STEP
            local ty = boxY + PAD + ((k - 1) // cols) * STEP
            draw.dashedBoxAt(dashes, x - 1, ty - 1, SIZE + 2, SIZE + 2, 1, draw.opaque(COLOURS.dimText))
          end
        end
        dim = dim or def.dim == true
        if addable then
          slot.plusY = boxY + PAD + #list // cols * STEP
          slot.plus.place(MARGIN + PAD + #list % cols * STEP, slot.plusY)
        end
        y = slot.bottom + 12
      end
    end
    set(dashes, "hidden", not dim)
    for i = used + 1, TILES do
      tiles[i].sprite, tiles[i].def = nil, nil
      draw.hideAll({ tiles[i].edge, tiles[i].background, tiles[i].icon }, true)
      showMark(tiles[i], "keep", nil)
      showMark(tiles[i], "tag", nil)
    end
    draw.hideAll(ring, ringAt == nil)
    if ringAt ~= nil then
      draw.placeOutline(ring, ringAt.x, ringAt.y, SIZE, SIZE)
    end
    showDisplay()
    relayout(showPanel(ringAt, y))
    -- The chosen icon left the tab, as from a right click on the HUD, and its colour popup goes with it.
    if chosen ~= nil and ringAt == nil then
      chosen = nil
      labelsPopup.close()
    end
  end

  -- Panel -----------------------------------------------------------------------------------------------

  -- Beside the icons, as tall as the taller of the two, which showPanel sizes it to.
  local panel = draw.new(ui.Layer, content)
  draw.pos(panel, bodyW, PANEL_Y)
  local panelBg = hitArea(rect(panel, COLOURS.row, 0, 0, PANEL_W, 0))
  wheel(panelBg)
  local panelLine = rect(panel, COLOURS.line, 0, 0, 1, 0)
  local innerW = PANEL_W - 2 * PANEL_PAD
  local hint = text(panel, FONTS.body, ui.AlignMode.TOPLEFT, PANEL_PAD, 14, innerW, 60)

  -- Everything the panel shows for an icon.
  local form = draw.new(ui.Layer, panel)
  rect(form, COLOURS.border, PANEL_PAD, 12, PANEL_ICON, PANEL_ICON)
  rect(form, tileicon.BACKGROUND, PANEL_PAD + 1, 13, PANEL_ICON - 2, PANEL_ICON - 2)
  local formIcon = draw.new(ui.Sprite, form)
  draw.pos(formIcon, PANEL_PAD + 1, 13)
  draw.size(formIcon, PANEL_ICON - 2, PANEL_ICON - 2)
  local nameX = PANEL_PAD + PANEL_ICON + 12
  local formName = text(form, FONTS.body, ui.AlignMode.TOPLEFT, nameX, 12, PANEL_W - nameX - 8, PANEL_ICON)
  set(formName, "rgb", COLOURS.accent)
  local formInfo = text(form, FONTS.small, ui.AlignMode.TOPLEFT, PANEL_PAD, 64, innerW, 42)
  set(formInfo, "rgb", COLOURS.mutedText)
  local function heading(parent, y, label)
    set(text(parent, FONTS.body, ui.AlignMode.TOPLEFT, PANEL_PAD, y, innerW, 22), "content", label)
  end
  -- The rows a buff row's or a debuff tab's icon sets: its row, Keep up, its weapons and its bar colour.
  local rules = draw.new(ui.Layer, form)

  -- The tile of the icon shown and its src/showrules rule.
  local shownTile, shownRule = nil, nil
  local function saveRule(rule)
    saved.setAuraRule(kindOf(shownTile.def), shownTile.sprite, rule)
    changed()
  end

  -- One button for each group of a tab, in a layer for each way the tabs name theirs.
  local ROW_Y = 136
  heading(rules, ROW_Y - 26, "Row")
  local rowChoices = {}
  for id, rows in pairs({ buff = { "Combat", "Upkeep", "Hidden" }, debuff = { "Tracked", "Not tracked" } }) do
    local layer = draw.new(ui.Layer, rules)
    draw.pos(layer, 0, ROW_Y - 4)
    draw.size(layer, PANEL_W, OPTION_H + 8)
    local options = {}
    local x = PANEL_PAD
    for i, label in ipairs(rows) do
      local w = #label * 8 + 18
      options[i] = controls.option(
        layer,
        label,
        x,
        4,
        w,
        OPTION_H,
        landing(PANEL_Y + ROW_Y, function()
          local slot = slots[i]
          if slot.def ~= shownTile.def then
            place(shownTile, slot, { kind = "insert", index = #slot.list + 1 })
          end
        end)
      )
      wheel(options[i].bg)
      x = x + w + 4
    end
    rowChoices[id] = { layer = layer, options = options }
  end
  local KEEP_Y = ROW_Y + OPTION_H + 10
  local keepCheck = controls.check(rules, PANEL_PAD, KEEP_Y, 20, function(ticked)
    saved.setKeepUp(shownTile.sprite, ticked)
    changed()
  end)
  wheel(keepCheck.check)
  local keepLabel = text(rules, FONTS.body, ui.AlignMode.TOPLEFT, PANEL_PAD + 30, KEEP_Y - 1, innerW - 30, 22)
  set(keepLabel, "content", "Keep a tile while missing")

  local STYLES_Y = KEEP_Y + 60
  heading(rules, STYLES_Y - 26, "Show while wielding")
  local styleLanding = PANEL_Y + STYLES_Y
  local anyStyle = controls.option(
    rules,
    "Any weapon",
    PANEL_PAD,
    STYLES_Y,
    114,
    OPTION_H,
    landing(styleLanding, function()
      saveRule(showrules.with(shownRule, "styles", nil))
    end)
  )
  -- Starts on the style worn, since ticking every style is the same as any weapon.
  local onlyThese = controls.option(
    rules,
    "Only these",
    PANEL_PAD + 118,
    STYLES_Y,
    114,
    OPTION_H,
    landing(styleLanding, function()
      if shownRule.styles == nil then
        saveRule(showrules.with(shownRule, "styles", { [deps.wielded() or showrules.STYLES[1]] = true }))
      end
    end)
  )
  wheel(anyStyle.bg)
  wheel(onlyThese.bg)
  local styleChecks = {}
  for i, name in ipairs(showrules.STYLES) do
    local y = STYLES_Y + OPTION_H + 10 + (i - 1) * 30
    styleChecks[name] = controls.check(rules, PANEL_PAD, y, 20, function(ticked)
      saveRule(showrules.withStyle(shownRule, name, ticked))
    end)
    wheel(styleChecks[name].check)
    local label = text(rules, FONTS.body, ui.AlignMode.TOPLEFT, PANEL_PAD + 30, y - 1, innerW - 30, 22)
    set(label, "content", showrules.STYLE_LABELS[name])
  end

  local HANDS_Y = STYLES_Y + OPTION_H + 10 + #showrules.STYLES * 30 + 32
  heading(rules, HANDS_Y - 26, "Hands")
  local handsChoices = {}
  local handsX = PANEL_PAD
  for i, choice in ipairs(showrules.HANDS) do
    local w = #choice.label * 8 + 16
    handsChoices[i] = controls.option(
      rules,
      choice.label,
      handsX,
      HANDS_Y,
      w,
      OPTION_H,
      landing(PANEL_Y + HANDS_Y, function()
        saveRule(showrules.with(shownRule, "hands", choice.id))
      end)
    )
    wheel(handsChoices[i].bg)
    handsX = handsX + w + 4
  end
  -- The icon's own bar colour, for a row that colours its bars per buff, through the colour popup.
  local BAR_Y = HANDS_Y + OPTION_H + 36
  heading(rules, BAR_Y - 26, "Bar colour")
  local panelPopup = {
    shows = function(setting)
      return labelsPopup.shows(setting)
    end,
    openBeside = function(right, top, bottom, setting)
      if inView(PANEL_Y + top) and inView(PANEL_Y + bottom - 1) then
        labelsPopup.openBeside(bodyW + right, PANEL_Y + top - scroll, PANEL_Y + bottom - scroll, setting)
      end
    end,
  }
  -- Under its heading at the panel's left edge, as a swatch sits at the right end of the row it is given.
  local barColour = ruleform.swatch(
    rules,
    0,
    BAR_Y,
    PANEL_PAD + ruleform.PAD + ruleform.DROPDOWN_W,
    OPTION_H + 4,
    panelPopup,
    barColourSetting(function()
      return chosen
    end)
  )
  wheel(barColour.edge)
  local FORM_H = BAR_Y + OPTION_H + 4 + PANEL_PAD
  draw.size(form, PANEL_W, FORM_H)
  draw.size(rules, PANEL_W, FORM_H)
  -- A custom group's icon sets only its bar colour, which its other rows share.
  local ownForm = draw.new(ui.Layer, form)
  draw.size(ownForm, PANEL_W, FORM_H)
  heading(ownForm, ROW_Y - 26, "Bar colour")
  local ownColour = ruleform.swatch(
    ownForm,
    0,
    ROW_Y,
    PANEL_PAD + ruleform.PAD + ruleform.DROPDOWN_W,
    OPTION_H + 4,
    panelPopup,
    barColourSetting(function()
      return chosen
    end)
  )
  wheel(ownColour.edge)
  local OWN_H = ROW_Y + OPTION_H + 4 + PANEL_PAD

  -- Shows t's icon in the panel, or the hint when nil, the panel reaching down to the icons' end at bottom, and
  -- returns where the icons and the panel end on the content. A custom group's icon, which may be an ability key,
  -- shows only its bar colour.
  function showPanel(t, bottom)
    local custom = tabDef.custom == true
    set(form, "hidden", t == nil)
    set(hint, "hidden", t ~= nil)
    set(hint, "content", custom and CUSTOM_HINT or HINT)
    local panelH = t == nil and HINT_H or custom and OWN_H or FORM_H
    local h = math.max(bottom, PANEL_Y + panelH) - PANEL_Y
    draw.size(panel, PANEL_W, h)
    draw.size(panelBg, PANEL_W, h)
    draw.size(panelLine, 1, h)
    if t == nil then
      return PANEL_Y + h
    end
    shownTile = t
    set(rules, "hidden", custom)
    set(ownForm, "hidden", not custom)
    local icon, info = entryIcon(t.sprite), entryInfo(t.sprite)
    set(formIcon, "hidden", icon == nil)
    if icon ~= nil then
      draw.icon(formIcon, icon)
    end
    set(formName, "content", info.name or "Unknown effect")
    set(formInfo, "content", info.info and util.cut(util.firstLine(info.info), INFO_CHARS) or "")
    if custom then
      ownColour.show()
      return PANEL_Y + h
    end
    shownRule = saved.auraRule(kindOf(t.def), t.sprite)
    local kind = t.def.kind == "buff" and "buff" or "debuff"
    for id, choices in pairs(rowChoices) do
      set(choices.layer, "hidden", id ~= kind)
      for i, option in ipairs(choices.options) do
        controls.showOption(option, id == kind and slots[i].def == t.def)
      end
    end
    local upkeep = t.def.value == "upkeep"
    draw.hideAll({ keepCheck.check, keepLabel }, not upkeep)
    keepCheck.show(saved.keepsUp(t.sprite))
    controls.showOption(anyStyle, shownRule.styles == nil)
    controls.showOption(onlyThese, shownRule.styles ~= nil)
    for name, check in pairs(styleChecks) do
      check.show(showrules.hasStyle(shownRule, name))
    end
    for i, choice in ipairs(showrules.HANDS) do
      controls.showOption(handsChoices[i], choice.id == shownRule.hands)
    end
    barColour.show()
    return PANEL_Y + h
  end

  -- Labels and Display -------------------------------------------------------------------------------------

  -- The aura row Display and Labels show, one of the current tab's labelRows.
  local labelsRow = nil

  -- A part of the tab under the icons and the panel, which relayout places at its height h.
  local function section()
    return { layer = draw.new(ui.Layer, content), y = 0, h = 0 }
  end

  -- The colour popup as section's parts open it: where they show on the page, and only while wholly in view.
  local function popupIn(s)
    return {
      shows = function(setting)
        return labelsPopup.shows(setting)
      end,
      openBeside = function(right, top, bottom, setting)
        if inView(s.y + top) and inView(s.y + bottom - 1) then
          local offset = s.y - scroll
          labelsPopup.openBeside(right, offset + top, offset + bottom, setting)
        end
      end,
      close = function()
        labelsPopup.close()
      end,
    }
  end

  -- Adds fields, each { y, h, clip(clipped) } with y on section's layer, to the parts that show only while wholly
  -- in view.
  local function clipFields(s, fields)
    for _, f in ipairs(fields) do
      f.section = s
      f.fit = function(inside)
        f.clip(not inside)
      end
      edged[#edged + 1] = f
    end
  end

  -- A heading reading label at y on parent.
  local function sectionHeading(parent, label, y)
    local t = text(parent, FONTS.body, ui.AlignMode.TOPLEFT, MARGIN, y, PICK_X, 22)
    set(t, "content", label)
    set(t, "rgb", COLOURS.accent)
  end

  -- Labels: the chosen row's label table under its heading and a button that puts its labels back to their defaults.
  -- Built before Display, though under it, so Display's dropdowns open over it.
  local labelsSection = section()
  local labelsLayer = labelsSection.layer
  sectionHeading(labelsLayer, "Labels", 0)
  local tableY = 26
  -- Every row has a Time and a Stacks label, so one table serves them all, reading the chosen row's, or a custom
  -- group's own.
  local function own(labelID)
    return labelsRow .. labelID
  end
  local function customGroup()
    return saved.buffGroup(labelsRow)
  end
  local tableRows = { { id = "Time", label = "Time left" }, { id = "Stacks", label = "Stacks" } }
  local sectionW = contentW - MARGIN - SECTION_PAD
  local labelTable = labeltable.create(labelsLayer, MARGIN, tableY, sectionW, tableRows, {
    popup = popupIn(labelsSection),
    value = function(labelID)
      local group = customGroup()
      return group and group.labels[labelID] or saved.appearance().labels[own(labelID)]
    end,
    set = function(labelID, field, value, preview)
      local done = customGroup() and saved.setBuffGroupLabel(labelsRow, labelID, field, value, preview)
        or saved.setElementLabel(own(labelID), field, value, preview)
      if done then
        changed()
      end
    end,
    points = function(labelID)
      local step = saved.appearance().textStep
      if labelID == "Time" then
        local group = customGroup()
        local size = group and group.size or saved.appearance()[labelsRow .. "Icon"]
        return labels.timePoints({ size = "hud" }, { step = step }, size)
      end
      return style.ROLES.small + step
    end,
    hudRgb = function()
      return style.find(style.TEXT_COLOURS, saved.appearance().textColour).rgb
    end,
    recent = saved.recentColours,
    addRecent = saved.addRecentColour,
    wheel = wheel,
    lands = function(top, h)
      return inView(labelsSection.y + top) and inView(labelsSection.y + top + h - 1)
    end,
    moved = function()
      scrollTo(scroll)
    end,
  })
  clipFields(labelsSection, labelTable.fields)
  local resetY = tableY + labelTable.h + 12
  local resetLabels = controls.button(labelsLayer, "Reset labels", MARGIN, resetY, 130, TAB_H, "dark", function(_, cy)
    if not inView(labelsSection.y + resetY + cy) then
      return
    end
    labelsPopup.close()
    if customGroup() then
      saved.resetBuffGroupLabels(labelsRow)
    else
      saved.resetElementLabels(savedappearance.LABEL_GROUPS[labelsRow])
    end
    changed()
  end)
  wheel(resetLabels.bg)
  labelsSection.h = resetY + TAB_H

  -- Display: a button for each of the first tab's rows, shown on that tab only, then the chosen row's Show as and bar
  -- settings beside the tab's icon style.
  local displaySection = section()
  local display = displaySection.layer
  sectionHeading(display, "Display", 5)
  local pickGroup = controls.optionGroup(display)
  local picks = {}
  for i, labelRow in ipairs(TABS[1].labelRows) do
    local x = MARGIN + PICK_X + (i - 1) * (ROW_PICK_W + 6)
    picks[i] = controls.option(display, labelRow.label, x, 0, ROW_PICK_W, TAB_H, function(_, cy)
      if inView(displaySection.y + cy) then
        labelsPopup.close()
        labelsRow = labelRow.row
        redraw()
      end
    end, pickGroup)
    picks[i].row = labelRow.row
    wheel(picks[i].bg)
  end
  local formY = TAB_H + 10
  local columnW = (sectionW - COLUMN_GAP) // 2
  local rightX = MARGIN + columnW + COLUMN_GAP
  local timers = timerform.create(display, MARGIN, rightX, formY, columnW, DISPLAY_ROW_H, popupIn(displaySection), {
    kind = "aura",
    value = function()
      return saved.auraTimers(labelsRow)
    end,
    set = function(field, value, preview)
      if saved.setAuraTimer(labelsRow, field, value, preview) then
        changed()
      end
    end,
    styleColour = {
      value = saved.styleColour,
      set = function(name, rgb, preview)
        if saved.setStyleColour(name, rgb, preview) then
          changed()
        end
      end,
    },
    recent = saved.recentColours,
    addRecent = saved.addRecentColour,
    wheel = wheel,
    lands = function(y)
      return inView(displaySection.y + y)
    end,
  })
  clipFields(displaySection, timers.fields)
  -- Hides a dropdown's list unless its row is wholly in view, since a click on a list cannot tell where it landed.
  local function edgeDropdown(d)
    edged[#edged + 1] = {
      section = displaySection,
      y = d.y,
      h = d.h,
      fit = function(inside)
        set(d.list, "hidden", not inside)
      end,
    }
  end
  for _, d in ipairs(timers.dropdowns) do
    edgeDropdown(d)
  end
  -- Each icon style's row on a layer of its own, by field, beside Show as. Built last, so its list opens over the
  -- rows under it.
  local styleRows = {}
  for _, iconStyle in ipairs({ AURA_ICONS_STYLE, DEBUFF_EDGE_STYLE }) do
    local row = draw.new(ui.Layer, display)
    row:SetSize(contentW, formY + DISPLAY_ROW_H)
    ruleform.row(row, 1, rightX, formY, columnW, DISPLAY_ROW_H, iconStyle.label)
    local dropdown = ruleform.dropdown(row, rightX, formY, columnW, DISPLAY_ROW_H, iconStyle.choices, function(id)
      local value = style.find(iconStyle.choices, id).value
      if value ~= saved.appearance()[iconStyle.field] then
        saved.setAppearance(iconStyle.field, value)
        changed()
      end
    end)
    edgeDropdown({ y = formY, h = DISPLAY_ROW_H, list = dropdown.list })
    styleRows[iconStyle.field] = { layer = row, dropdown = dropdown, style = iconStyle }
  end
  sections = { displaySection, labelsSection }

  -- Draws Display and Labels for the tab's chosen row, the first of its rows until one is picked, and sets Display's
  -- height, which grows by the bar settings' rows while the row shows bars.
  function showDisplay()
    local listed = false
    for _, labelRow in ipairs(tabDef.labelRows) do
      listed = listed or labelRow.row == labelsRow
    end
    if not listed then
      labelsRow = tabDef.labelRows[1].row
    end
    local appearance = saved.appearance()
    local asBars = saved.auraTimers(labelsRow).show == "bars"
    displaySection.h = formY + timers.rows() * DISPLAY_ROW_H
    for field, row in pairs(styleRows) do
      local shared = tabDef.iconStyle ~= nil and field == tabDef.iconStyle.field
      set(row.layer, "hidden", not shared or asBars and row.style.iconsOnly == true)
      for _, choice in ipairs(row.style.choices) do
        if choice.value == appearance[field] then
          row.dropdown.show(choice.id)
        end
      end
    end
    timers.show()
    local picking = tabDef == TABS[1]
    set(pickGroup.canvas, "hidden", not picking)
    for _, option in ipairs(picks) do
      draw.hideAll({ option.bg, option.label }, not picking)
      controls.showOption(option, option.row == labelsRow)
    end
    labelTable.show()
    labelsPopup.redraw()
  end

  -- Puts entry in the group def describes or takes it out: hidden for a buff, untracked for a debuff, and in or out
  -- of a custom group, which holds an ability's row by its key.
  local function track(def, entry, on)
    if def.kind == "custom" then
      saved.setInBuffGroup(def.value, entry, on)
    elseif def.kind == "buff" then
      -- Off a row a buff goes to Hidden, and off Hidden it is removed, kept off until tracked again.
      local category = def.value
      if not on then
        category = def.value ~= "hidden" and "hidden" or "removed"
      end
      saved.setAuraCategory(entry, category)
    else
      saved.setTracked(def.kind, entry, on)
    end
    changed()
  end

  -- Drag ------------------------------------------------------------------------------------------------

  -- The group slot under content position (px, py) with the src/editor drop target there, its index counted
  -- through the whole group, and the wrapped line holding it; or nil.
  local function targetAt(px, py)
    for _, slot in ipairs(slots) do
      if slot.def ~= nil and py >= slot.top - PAD and py <= slot.bottom + PAD then
        local y = py - slot.top - PAD
        local grid = { count = #slot.list, step = STEP, size = SIZE, perRow = cols }
        return slot, editor.gridDropTarget(grid, px - MARGIN - PAD, y), math.max(0, math.min(slot.lines - 1, y // STEP))
      end
    end
  end

  local dropSlot = nil
  local dropTarget = nil
  -- On the content, after everything on it, so the ghost draws over it all.
  drag = dragdrop.create(content, SIZE // 2, {
    -- A press while the search is open only closes it, as a click anywhere outside a popup does. An icon takes a
    -- press only while wholly in view.
    press = function(t)
      if finder.isOpen() then
        finder.close()
        return false
      end
      if t.sprite == nil or not inView(t.y) or not inView(t.y + SIZE - 1) then
        return false
      end
      deps.tooltip.hide()
      return true
    end,
    ghost = function(t)
      return { icon = entryIcon(t.sprite), initials = "" }
    end,
    start = function(t)
      set(t.icon, "alpha", 0.3)
    end,
    move = function(_, px, py)
      local slot, target, line = targetAt(px, py)
      dropSlot = slot
      dropTarget = target
      local x, y
      if target ~= nil then
        local column = target.index - 1 - line * cols
        x = MARGIN + PAD + column * STEP
        y = slot.top + PAD + line * STEP
      end
      feedback.show(target, x, y)
    end,
    drop = function(t)
      if dropTarget ~= nil and t.sprite ~= nil then
        place(t, dropSlot, dropTarget)
      end
    end,
    click = function(t)
      chosen = t.sprite
      redraw()
    end,
    finish = function(t)
      set(t.icon, "alpha", t.def.dim and DIM or 1)
      feedback.hide()
      dropSlot = nil
      dropTarget = nil
    end,
  })
  for _, t in ipairs(tiles) do
    drag.attach(t)
  end

  -- Search ----------------------------------------------------------------------------------------------

  -- The group def the open search adds to.
  local adding = nil

  -- Whether the current tab shows sprite: a buff in combat or upkeep, a tracked debuff, or in a custom group an entry
  -- it holds.
  local function trackedNow(sprite)
    if tabDef.custom then
      return util.indexOf(saved.buffGroup(tab).sprites, sprite) ~= nil
    end
    if tab == "buffs" then
      local category = saved.auras()[tostring(sprite)]
      return category == "combat" or category == "upkeep"
    end
    return auralists.tracked(tab, saved.tracked(tab), sprite)
  end

  -- Tracks a search row into the group the search adds to, or untracks it.
  -- A buff group builds its icons and bars on the HUD, so one more is refused once the game has no room for them.
  local function choose(row, on)
    if on and adding.kind == "custom" and deps.room ~= nil and not deps.room(1) then
      return "The game has no room for more icons"
    end
    track(adding, adding.kind == "custom" and row.key or row.sprite, on)
  end

  -- Over the page, after everything on it, and under the colour popup, which builds its parts as it opens.
  bar.grip(page, width - scrollbar.WIDTH - 4, 0)
  groupBar.grip(window, LIST_W - scrollbar.WIDTH, groupsY)
  labelsPopup = colourpicker.create(page, {
    w = width,
    h = height,
    closed = function()
      redraw()
    end,
  })

  -- Over the whole window, list included, as the popup it is.
  local findH = math.min(SEARCH_H, height - SEARCH_Y - 16)
  finder = aurasearch.create(window, MARGIN, SEARCH_Y, windowWidth - 2 * MARGIN, findH, {
    describe = deps.describe,
    choose = choose,
    words = { pick = "Track", picked = "Tracked", none = "No effect matches" },
    sources = search.GROUPS,
  })

  -- rows with a row for each damage reduction ability and each ability key in entries, a custom group's, under
  -- Abilities, in place of a catalog row with the same icon. A group holds these by key, so their buff shows whichever
  -- icon the game gives it.
  function withAbilities(rows, entries)
    local keys = { table.unpack(presets.DAMAGE_REDUCTION) }
    for _, entry in ipairs(entries) do
      local ability = type(entry) == "string" and savedauras.debuffOf(entry) == nil
      if ability and util.indexOf(keys, entry) == nil then
        keys[#keys + 1] = entry
      end
    end
    local out, byIcon = {}, {}
    for _, key in ipairs(keys) do
      local found = deps.ability(key)
      if found.icon ~= nil and found.name ~= nil then
        byIcon[found.icon] = true
        out[#out + 1] =
          { key = key, sprite = found.icon, name = found.name, source = "Abilities", kind = "buff", subtitle = ABILITY }
      end
    end
    for _, row in ipairs(rows) do
      if not byIcon[row.sprite] then
        out[#out + 1] = row
      end
    end
    return out
  end

  -- rows with each wearable item row added whose icon none of them has.
  local function withItems(rows, items)
    local listed = {}
    for _, row in ipairs(rows) do
      listed[row.sprite] = true
    end
    local out = { table.unpack(rows) }
    for _, row in ipairs(items) do
      if not listed[row.sprite] then
        out[#out + 1] = row
      end
    end
    return out
  end

  -- The catalog's rows of kind, a src/search kind, with each of choices, that kind's saved choices by icon, it lacks.
  local function rowsOf(kind, choices)
    local seen = {}
    for key in pairs(choices) do
      seen[#seen + 1] = tonumber(key)
    end
    table.sort(seen)
    local rows = search.withSeen(deps.catalog, kind, seen, function(sprite)
      local info = deps.info(sprite)
      return info.name, info.info
    end)
    local out = {}
    for _, row in ipairs(rows) do
      if row.kind == kind then
        out[#out + 1] = row
      end
    end
    return out
  end

  -- Every buff, then with entries, a custom group's, each ability and every debuff too, a debuff keyed by its entry.
  local function buffRows(entries)
    local rows = rowsOf("buff", saved.auras())
    if deps.items ~= nil then
      rows = withItems(rows, deps.items())
    end
    if entries == nil then
      return rows
    end
    rows = withAbilities(rows, entries)
    for _, debuff in ipairs(DEBUFFS) do
      for _, row in ipairs(rowsOf(debuff.find, saved.tracked(debuff.kind))) do
        local copy = { key = savedauras.debuffEntry(debuff.kind, row.sprite), tag = debuff.tag }
        for field, value in pairs(row) do
          copy[field] = value
        end
        rows[#rows + 1] = copy
      end
    end
    return rows
  end

  -- Opens the search over the current tab's kind, or over every kind for a custom group, adding to the group def.
  function openSearch(def)
    adding = def
    local rows
    if def.kind == "custom" then
      rows = buffRows(saved.buffGroup(def.value).sprites)
    elseif tabDef.find.kind == "buff" then
      rows = buffRows()
    else
      rows = rowsOf(tabDef.find.kind, saved.tracked(tab))
    end
    finder.open({
      title = def.kind ~= "player" and def.kind ~= "target" and def.label or tabDef.label,
      empty = tabDef.find.empty,
      kind = tabDef.find.kind,
      rows = rows,
      tracked = function(row)
        return trackedNow(row.key or row.sprite)
      end,
      count = function(tracked, all)
        return tracked .. " of " .. all .. " tracked"
      end,
    })
  end

  -- Tooltip ---------------------------------------------------------------------------------------------

  local iconHover = deps.tooltip.hover(tiles, function(i)
    local t = tiles[i]
    if t.sprite == nil or drag.dragging() or not inView(t.y) then
      deps.tooltip.hide()
      return
    end
    local x, y = toScreen(t.x, t.y - scroll)
    deps.tooltip.show({
      title = entryInfo(t.sprite).name or "Unknown",
      info = tabDef.custom and "Drag to sort it, click to set its bar colour, or right click to remove it"
        or "Drag to sort or move it, or click for options",
    }, x, y, SIZE)
  end)

  -- The game's right click menu over an icon gets Remove and its name, kept by name as the client builds the menu
  -- every frame, then Bar colour, which opens the colour popup beside the icon on its bar colour.
  local removeLabels = {}
  local function removeTile(t)
    if t.sprite ~= nil and t.def ~= nil then
      track(t.def, t.sprite, false)
    end
  end
  local colourSprite = nil
  local iconColour = barColourSetting(function()
    return colourSprite
  end)
  local function colourTile(t)
    if t.sprite == nil or not inView(t.y) or not inView(t.y + SIZE - 1) then
      return
    end
    colourSprite = t.sprite
    labelsPopup.openBeside(t.x + SIZE, t.y - scroll, t.y + SIZE - scroll, iconColour)
  end

  return {
    redraw = redraw,
    -- Adds the right click menu's entries over the hovered icon to e through add(e, text, action, arg): Remove, and
    -- Bar colour for a shown buff by its own icon. None over an untracked debuff or during a drag.
    menuEntries = function(e, add)
      local t = iconHover.index and tiles[iconHover.index]
      if t == nil or t.sprite == nil or t.def == nil or t.def.dim and t.def.kind ~= "buff" or drag.dragging() then
        return
      end
      local name = entryInfo(t.sprite).name or "this effect"
      local entry = removeLabels[name]
      if entry == nil then
        entry = "Remove " .. name
        removeLabels[name] = entry
      end
      add(e, entry, removeTile, t)
      if not t.def.dim then
        add(e, "Bar colour", colourTile, t)
      end
    end,
    follow = function()
      drag.follow()
      finder.follow()
      labelsPopup.follow()
      bar.follow()
      groupBar.follow()
      groupGrips.follow()
    end,
    close = function()
      drag.cancel()
      bar.cancel()
      groupBar.cancel()
      groupGrips.cancel()
      finder.close()
      labelsPopup.close()
      deps.tooltip.hide()
    end,
    popupOpen = function()
      return finder.isOpen() or labelsPopup.isOpen()
    end,
    destroy = function()
      finder.destroy()
      labelsPopup.destroy()
      bar.destroy()
      groupBar.destroy()
    end,
  }
end

return buffspage
