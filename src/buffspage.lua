-- The options window's Buffs page: a list down the left of buffs on you, debuffs on you, debuffs you inflict, a
-- line, then each custom buff group, made with New buff bar, each entry with a tick box that turns it on or off and a
-- count under its name. The chosen entry shows an Icons and a Look tab, and a custom group's its name and Delete. Look
-- holds, for each of the tab's HUD aura rows, whether it shows as icons or src/timerbars bars, with the tab's icon
-- style beside it, and the row's labels, built on its first visit. Each Icons tab holds wrapping groups of icons in
-- their sorted order. Dragging an icon swaps it with the icon it lands on or inserts it between two, within its group
-- or into another, as the cooldown editor does. Clicking one shows it in the panel on the right, which sets its group,
-- Keep up for upkeep buffs and the weapons it shows with. An icon is tagged with the styles it shows with, and hovering
-- shows its name. A group that is a HUD aura row sets its Icon size between its heading and its icons, and ends its
-- icons with a + tile that opens a src/aurasearch popup over every effect of the tab's kind the game defines, which
-- puts what is picked in that group. A custom group's tab has no panel, and its + adds buffs to it or takes them out.
local auralists = require("src/auralists")
local aurasearch = require("src/aurasearch")
local colourpicker = require("src/colourpicker")
local dragdrop = require("src/dragdrop")
local controls = require("src/controls")
local draw = require("src/draw")
local editor = require("src/editor")
local labeltable = require("src/labeltable")
local modules = require("src/modules")
local presets = require("src/presets")
local ruleform = require("src/ruleform")
local search = require("src/search")
local savedappearance = require("src/savedappearance")
local savedauras = require("src/savedauras")
local showrules = require("src/showrules")
local style = require("src/style")
local timerform = require("src/timerform")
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
local TAB_Y = 14
local TAB_H = 28
local HEADER = 20
local PAD = 6
-- The panel on the right that edits the icon chosen: its width, its padding and the characters of an icon's
-- description it has room for.
local PANEL_W = 268
local PANEL_PAD = 14
local PANEL_ICON = 44
local INFO_CHARS = 100
local HANDS_TAGS = { two = "2H", dual = "DW" }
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
-- The Look tab's picker of aura rows: each button's width; its settings rows' height and the gap between their
-- columns; and the gap above its Labels heading.
local ROW_PICK_W = 140
local LOOK_ROW_H = 38
local COLUMN_GAP = 14
local LABELS_GAP = 14
local SUB_TABS = { { id = "icons", label = "Icons" }, { id = "look", label = "Look" } }
local SUB_TAB_W = 90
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
-- A tab's search lists catalog rows of its kind. Its Look tab sets the icon style iconStyle names and the labels of
-- its labelRows, each an aura row with its name in edit mode.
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
-- The rename field and Delete button on a custom group's sub-tab row.
local NAME_W = 200
local DELETE_W = 110
local GROUP_NOTE = "Placed in edit mode"
-- The line under an ability's row in a custom group's search.
local ABILITY = "Its buff, whatever icon it shows"

-- page: the options window's page layer, width by height. deps: { saved = src/settings, info(sprite) naming
-- an icon as src/icons does, ability(key) giving an ability's { name, icon }, either nil when unknown, wielded()
-- giving the combat style worn or nil, tooltip = view.tooltip, toScreen(x, y) turning page into screen coordinates,
-- refresh() redrawing the HUD, catalog = src/catalog rows, describe(struct) reading a struct's description }.
-- Returns { redraw, follow, close, popupOpen, destroy }: redraw draws the page from settings; follow runs each frame to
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
  -- The width left of the panel.
  local bodyW = width - PANEL_W
  local cols = (bodyW - 2 * MARGIN - 2 * PAD + GAP) // STEP
  local tab = "buffs"
  -- The TABS entry of tab, from the last redraw.
  local tabDef = nil
  local redraw, drag, finder, openSearch, showPanel, buildLook, withAbilities
  -- The Icons or Look tab shown under each tab, and the Look tab once built: { layer, show }.
  local sub = "icons"
  local lookTab = nil
  -- The groups the Icons tab shows, from the last redraw, nil on the Look tab.
  local shownGroups = nil
  -- The icon the panel edits, on the current tab, or nil.
  local chosen = nil

  local function changed()
    redraw()
    deps.refresh()
  end

  -- List ------------------------------------------------------------------------------------------------

  local function showTab(id)
    finder.close()
    chosen = nil
    tab = id
    redraw()
  end
  -- An entry of the list at y: a hit area that shows its tab, its name, its count and a tick box calling onTick.
  local function listEntry(y, onTick)
    local r = {
      hit = hitArea(rect(window, COLOURS.panel, 0, y, LIST_W, LIST_ROW)),
      title = text(window, FONTS.body, ui.AlignMode.TOPLEFT, 12, y + 5, LIST_W - 52, 20),
      count = text(window, FONTS.small, ui.AlignMode.TOPLEFT, 12, y + 24, LIST_W - 52, 14),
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
  -- Each custom group's entry, in the order made, hidden while it has no group, and its tab's TABS entry, reused.
  local groupEntries = {}
  for i = 1, savedauras.GROUP_MAX do
    local r
    r = listEntry(lineY + 2 + LINE_GAP + (i - 1) * LIST_ROW, function(ticked)
      saved.setBuffGroupOn(r.id, ticked)
      changed()
    end)
    r.def = {
      custom = true,
      find = { kind = "buff", empty = "Find a buff or boss" },
      labelRows = { { label = "" } },
      groups = { { note = GROUP_NOTE, kind = "custom" } },
    }
    groupEntries[i] = r
  end
  local newGroup = controls.button(window, "New buff bar", 12, 0, LIST_W - 24, TAB_H, "dark", function()
    local name = saved.addBuffGroup()
    if name ~= nil then
      sub = "icons"
      showTab(name)
      deps.refresh()
    end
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
    for i, r in ipairs(groupEntries) do
      local group = saved.buffGroup(names[i])
      r.id = names[i]
      draw.hideAll({ r.hit, r.title, r.count, r.check.check }, group == nil)
      if group ~= nil then
        local def = r.def
        def.id, def.label = group.name, group.title
        def.labelRows[1].row, def.labelRows[1].label = group.name, group.title
        local slot = def.groups[1]
        slot.label, slot.value, slot.row = group.title, group.name, group.name
        set(r.title, "content", util.cut(group.title, 16))
        showEntry(r, counted(#group.sprites, "buff"), group.on)
      end
    end
    local full = #names >= savedauras.GROUP_MAX
    newGroup.group.set("hidden", full)
    if not full then
      newGroup.group.place(12, lineY + 2 + LINE_GAP + #names * LIST_ROW + 10)
    end
  end

  -- Tabs ------------------------------------------------------------------------------------------------

  local subY = TAB_Y
  local subParts = {}
  local subGroup = controls.optionGroup(page)
  for i, def in ipairs(SUB_TABS) do
    local x = MARGIN + (i - 1) * (SUB_TAB_W + 6)
    subParts[def.id] = controls.option(page, def.label, x, subY, SUB_TAB_W, TAB_H, function()
      finder.close()
      chosen = nil
      sub = def.id
      redraw()
    end, subGroup)
  end

  local top = subY + TAB_H + 12

  -- A custom group's name and Delete, which asks for a second click.
  local renameX = MARGIN + #SUB_TABS * (SUB_TAB_W + 6) + 14
  local nameField = controls.inputField(page, renameX, subY, NAME_W, TAB_H, 20)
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
  deleteButton = controls.button(page, "Delete", renameX + NAME_W + 10, subY, DELETE_W, TAB_H, "dark", function()
    if not confirmDelete then
      confirmDelete = true
      set(deleteButton.label, "content", "Click to delete")
      return
    end
    saved.deleteBuffGroup(tab)
    showTab("buffs")
    deps.refresh()
  end)

  -- Sizes ----------------------------------------------------------------------------------------------

  -- The icon size of the HUD row a group def shows, from the appearance or a custom group's own.
  local function iconSize(def)
    local group = saved.buffGroup(def.row)
    return group and group.size or saved.appearance()[def.row .. "Icon"]
  end

  -- A sized group's Icon size line on its own layer, saving the icon size of slot.def.row. Returns { layer, show() }.
  local function sizeLine(slot)
    local layer = draw.new(ui.Layer, page)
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
    return {
      layer = layer,
      show = function()
        icon.show(iconSize(slot.def))
      end,
    }
  end

  -- The sprite and the name of an icon a group lists: an ability key's ability's, or the sprite's own.
  local function entryIcon(entry)
    if type(entry) == "string" then
      return deps.ability(entry).icon
    end
    return entry
  end
  local function entryName(entry)
    if type(entry) == "string" then
      return deps.ability(entry).name
    end
    return deps.info(entry).name
  end

  -- Groups ----------------------------------------------------------------------------------------------

  -- Each group's heading, box and, for the first SIZED, which are the only HUD rows a tab lists, its Icon size line.
  local slots = {}
  for i = 1, MAX_GROUPS do
    local slot = {
      label = text(page, FONTS.body, ui.AlignMode.TOPLEFT, MARGIN, 0, 200, 18),
      note = text(page, FONTS.small, ui.AlignMode.TOPLEFT, MARGIN + 140, 0, bodyW - 2 * MARGIN - 140, 18),
      box = rect(page, COLOURS.row, MARGIN, 0, bodyW - 2 * MARGIN, 0),
    }
    set(slot.note, "rgb", COLOURS.mutedText)
    slot.sizes = i <= SIZED and sizeLine(slot) or nil
    slots[i] = slot
  end
  -- The dashed box round each icon of a dim group, on one canvas over the boxes, as a tab lists one at most.
  local dashes = draw.new(ui.Canvas, page)
  dashes:SetSize(width, height)
  dashes:SetPos(0, 0)
  local dashKey = nil

  -- Each slot's + tile after its icons, which opens the search for its group. Built before the search, which draws
  -- over it.
  for _, slot in ipairs(slots) do
    slot.plus = draw.group()
    local edge = slot.plus.add(hitArea(rect(page, COLOURS.bronze, 0, 0, SIZE, SIZE)), 0, 0)
    slot.plus.add(rect(page, COLOURS.sidebar, 0, 0, SIZE - 2, SIZE - 2), 1, 1)
    local glyph = slot.plus.add(text(page, FONTS.seconds, ui.AlignMode.CENTRE, 0, 0, SIZE, SIZE), 0, 0)
    set(glyph, "content", "+")
    set(glyph, "rgb", COLOURS.accent)
    draw.on(edge, "ONCLICK", function()
      openSearch(slot.def)
    end)
  end

  local tiles = {}
  for i = 1, TILES do
    local t = {
      edge = hitArea(rect(page, COLOURS.border, 0, 0, SIZE, SIZE)),
      icon = draw.new(ui.Sprite, page),
      size = SIZE,
    }
    t.icon:SetSize(SIZE - 2, SIZE - 2)
    tiles[i] = t
  end

  -- Shows content on a white mark on tile t, name "tag" at its bottom left or "keep" at its top right, or hides it
  -- when nil. Built when a tile first shows one.
  local function showMark(t, name, content)
    local m = t[name]
    if m == nil then
      if content == nil then
        return
      end
      m = { bg = rect(page, COLOURS.highlight, 0, 0, MARK, MARK) }
      m.label = text(page, FONTS.small, ui.AlignMode.CENTRE, 0, 0, MARK, MARK)
      set(m.label, "rgb", COLOURS.darkText)
      set(m.label, "isShadowed", false)
      t[name] = m
    end
    draw.hideAll({ m.bg, m.label }, content == nil)
    if content ~= nil then
      local w = name == "keep" and MARK or math.min(SIZE, #content * TAG_CHAR_W + 5)
      local x, y = t.x, t.y + SIZE - TAG_H
      if name == "keep" then
        x, y = t.x + SIZE - MARK, t.y
      end
      for _, part in pairs(m) do
        draw.pos(part, x, y)
        draw.size(part, w, TAG_H)
      end
      set(m.label, "content", content)
    end
  end

  -- The outline round the chosen icon.
  local ring = draw.outline(page, COLOURS.ring, 2)
  draw.hideAll(ring, true)

  local feedback = dragdrop.feedback(page, SIZE, GAP)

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
    for _, r in ipairs(groupEntries) do
      tabDef = r.id == tab and r.def or tabDef
    end
    local custom = tabDef.custom == true
    set(nameField, "hidden", not custom)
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
    for id, part in pairs(subParts) do
      controls.showOption(part, id == sub)
    end
    shownGroups = sub == "icons" and tabDef.groups or nil
    if sub == "look" and lookTab == nil then
      buildLook()
    end
    if lookTab ~= nil then
      set(lookTab.layer, "hidden", sub ~= "look")
      lookTab.show()
    end
    local keepUp = saved.keepUp()
    local y = top
    local used = 0
    local ringAt = nil
    local dim = false
    for i, slot in ipairs(slots) do
      local def = shownGroups and shownGroups[i]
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
          draw.pos(t.icon, t.x + 1, t.y + 1)
          local icon = entryIcon(sprite)
          set(t.edge, "hidden", false)
          set(t.icon, "hidden", icon == nil)
          if icon ~= nil then
            draw.icon(t.icon, icon)
          end
          set(t.icon, "alpha", def.dim and DIM or 1)
          showMark(t, "keep", def.value == "upkeep" and keepUp[tostring(sprite)] and "K" or nil)
          showMark(t, "tag", tagOf(saved.auraRule(kindOf(def), sprite)))
          if sprite == chosen then
            ringAt = t
          end
        end
        -- A dim group draws a dashed box around each icon, redrawn only when its icons moved.
        local key = boxY .. ":" .. shown
        if def.dim and dashKey ~= key then
          dashKey = key
          dashes:Clear()
          for k = 1, shown do
            local x = MARGIN + PAD + ((k - 1) % cols) * STEP
            local ty = boxY + PAD + ((k - 1) // cols) * STEP
            draw.dashedBoxAt(dashes, x - 1, ty - 1, SIZE + 2, SIZE + 2, 1, draw.opaque(COLOURS.dimText))
          end
        end
        dim = dim or def.dim == true
        if addable then
          slot.plus.place(MARGIN + PAD + #list % cols * STEP, boxY + PAD + #list // cols * STEP)
        end
        y = slot.bottom + 12
      end
    end
    set(dashes, "hidden", not dim)
    for i = used + 1, TILES do
      tiles[i].sprite, tiles[i].def = nil, nil
      draw.hideAll({ tiles[i].edge, tiles[i].icon }, true)
      showMark(tiles[i], "keep", nil)
      showMark(tiles[i], "tag", nil)
    end
    draw.hideAll(ring, ringAt == nil)
    if ringAt ~= nil then
      draw.placeOutline(ring, ringAt.x, ringAt.y, SIZE, SIZE)
    end
    showPanel(ringAt)
  end

  -- Panel -----------------------------------------------------------------------------------------------

  local panel = draw.new(ui.Layer, page)
  -- The panel starts under the tabs, which run the page's whole width.
  local panelY = subY - 6
  draw.pos(panel, bodyW, panelY)
  draw.size(panel, PANEL_W, height - panelY)
  hitArea(rect(panel, COLOURS.row, 0, 0, PANEL_W, height - panelY))
  rect(panel, COLOURS.line, 0, 0, 1, height - panelY)
  local innerW = PANEL_W - 2 * PANEL_PAD
  local hint = text(panel, FONTS.body, ui.AlignMode.TOPLEFT, PANEL_PAD, 14, innerW, 60)
  set(hint, "content", "Click an icon to choose its row and the weapons it shows with.")
  -- Everything the panel shows for an icon.
  local form = draw.new(ui.Layer, panel)
  draw.size(form, PANEL_W, height)
  rect(form, COLOURS.border, PANEL_PAD, 12, PANEL_ICON, PANEL_ICON)
  local formIcon = draw.new(ui.Sprite, form)
  draw.pos(formIcon, PANEL_PAD + 1, 13)
  draw.size(formIcon, PANEL_ICON - 2, PANEL_ICON - 2)
  local nameX = PANEL_PAD + PANEL_ICON + 12
  local formName = text(form, FONTS.body, ui.AlignMode.TOPLEFT, nameX, 12, PANEL_W - nameX - 8, PANEL_ICON)
  set(formName, "rgb", COLOURS.accent)
  local formInfo = text(form, FONTS.small, ui.AlignMode.TOPLEFT, PANEL_PAD, 64, innerW, 42)
  set(formInfo, "rgb", COLOURS.mutedText)
  local function heading(y, content)
    set(text(form, FONTS.body, ui.AlignMode.TOPLEFT, PANEL_PAD, y, innerW, 22), "content", content)
  end

  -- The tile of the icon shown and its src/showrules rule.
  local shownTile, shownRule = nil, nil
  local function saveRule(rule)
    saved.setAuraRule(kindOf(shownTile.def), shownTile.sprite, rule)
    changed()
  end

  -- One button for each group of a tab, in a layer for each way the tabs name theirs.
  local ROW_Y = 136
  heading(ROW_Y - 26, "Row")
  local rowChoices = {}
  for id, labels in pairs({ buff = { "Combat", "Upkeep", "Hidden" }, debuff = { "Tracked", "Not tracked" } }) do
    local layer = draw.new(ui.Layer, form)
    draw.pos(layer, 0, ROW_Y - 4)
    draw.size(layer, PANEL_W, OPTION_H + 8)
    local options = {}
    local x = PANEL_PAD
    for i, label in ipairs(labels) do
      local w = #label * 8 + 18
      options[i] = controls.option(layer, label, x, 4, w, OPTION_H, function()
        local slot = slots[i]
        if slot.def ~= shownTile.def then
          place(shownTile, slot, { kind = "insert", index = #slot.list + 1 })
        end
      end)
      x = x + w + 4
    end
    rowChoices[id] = { layer = layer, options = options }
  end
  local KEEP_Y = ROW_Y + OPTION_H + 10
  local keepCheck = controls.check(form, PANEL_PAD, KEEP_Y, 20, function(ticked)
    saved.setKeepUp(shownTile.sprite, ticked)
    changed()
  end)
  local keepLabel = text(form, FONTS.body, ui.AlignMode.TOPLEFT, PANEL_PAD + 30, KEEP_Y - 1, innerW - 30, 22)
  set(keepLabel, "content", "Keep a tile while missing")

  local STYLES_Y = KEEP_Y + 60
  heading(STYLES_Y - 26, "Show while wielding")
  local anyStyle = controls.option(form, "Any weapon", PANEL_PAD, STYLES_Y, 114, OPTION_H, function()
    saveRule(showrules.with(shownRule, "styles", nil))
  end)
  -- Starts on the style worn, since ticking every style is the same as any weapon.
  local onlyThese = controls.option(form, "Only these", PANEL_PAD + 118, STYLES_Y, 114, OPTION_H, function()
    if shownRule.styles == nil then
      saveRule(showrules.with(shownRule, "styles", { [deps.wielded() or showrules.STYLES[1]] = true }))
    end
  end)
  local styleChecks = {}
  for i, name in ipairs(showrules.STYLES) do
    local y = STYLES_Y + OPTION_H + 10 + (i - 1) * 30
    styleChecks[name] = controls.check(form, PANEL_PAD, y, 20, function(ticked)
      saveRule(showrules.withStyle(shownRule, name, ticked))
    end)
    local label = text(form, FONTS.body, ui.AlignMode.TOPLEFT, PANEL_PAD + 30, y - 1, innerW - 30, 22)
    set(label, "content", showrules.STYLE_LABELS[name])
  end

  local HANDS_Y = STYLES_Y + OPTION_H + 10 + #showrules.STYLES * 30 + 32
  heading(HANDS_Y - 26, "Hands")
  local handsChoices = {}
  local handsX = PANEL_PAD
  for i, choice in ipairs(showrules.HANDS) do
    local w = #choice.label * 8 + 16
    handsChoices[i] = controls.option(form, choice.label, handsX, HANDS_Y, w, OPTION_H, function()
      saveRule(showrules.with(shownRule, "hands", choice.id))
    end)
    handsX = handsX + w + 4
  end

  -- Shows t's icon in the panel, or the hint when nil.
  function showPanel(t)
    set(panel, "hidden", shownGroups == nil or tabDef.custom == true)
    set(form, "hidden", t == nil)
    set(hint, "hidden", t ~= nil)
    if t == nil then
      return
    end
    shownTile = t
    shownRule = saved.auraRule(kindOf(t.def), t.sprite)
    local info = deps.info(t.sprite)
    draw.icon(formIcon, t.sprite)
    set(formName, "content", info.name or "Unknown effect")
    set(formInfo, "content", info.info and util.cut(util.firstLine(info.info), INFO_CHARS) or "")
    local kind = t.def.kind == "buff" and "buff" or "debuff"
    for id, choices in pairs(rowChoices) do
      set(choices.layer, "hidden", id ~= kind)
      for i, option in ipairs(choices.options) do
        controls.showOption(option, id == kind and slots[i].def == t.def)
      end
    end
    local upkeep = t.def.value == "upkeep"
    draw.hideAll({ keepCheck.check, keepLabel }, not upkeep)
    keepCheck.show(saved.keepUp()[tostring(t.sprite)] == true)
    controls.showOption(anyStyle, shownRule.styles == nil)
    controls.showOption(onlyThese, shownRule.styles ~= nil)
    for name, check in pairs(styleChecks) do
      check.show(showrules.hasStyle(shownRule, name))
    end
    for i, choice in ipairs(showrules.HANDS) do
      controls.showOption(handsChoices[i], choice.id == shownRule.hands)
    end
  end

  -- Drag ------------------------------------------------------------------------------------------------

  -- The group slot under page position (px, py) with the src/editor drop target there, its index counted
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
  drag = dragdrop.create(page, SIZE // 2, {
    -- A press while the search is open only closes it, as a click anywhere outside a popup does.
    press = function(t)
      if finder.isOpen() then
        finder.close()
        return false
      end
      if t.sprite == nil then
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

  -- Whether the current tab shows sprite: a buff in combat or upkeep, a tracked debuff, or in a custom group a buff or
  -- ability key it holds.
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

  -- Tracks a search row into the group the search adds to, or untracks it: hidden for a buff, and out of a custom
  -- group, which holds an ability's row by its key.
  local function choose(row, track)
    if adding.kind == "custom" then
      saved.setInBuffGroup(adding.value, row.key or row.sprite, track)
      deps.refresh()
      redraw()
      return
    end
    if adding.kind == "buff" then
      saved.setAuraCategory(row.sprite, track and adding.value or "hidden")
    else
      saved.setTracked(tab, row.sprite, track)
    end
    changed()
  end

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
      if type(entry) == "string" and util.indexOf(keys, entry) == nil then
        keys[#keys + 1] = entry
      end
    end
    local out, byIcon = {}, {}
    for _, key in ipairs(keys) do
      local icon, name = entryIcon(key), entryName(key)
      if icon ~= nil and name ~= nil then
        byIcon[icon] = true
        out[#out + 1] =
          { key = key, sprite = icon, name = name, source = "Abilities", kind = "buff", subtitle = ABILITY }
      end
    end
    for _, row in ipairs(rows) do
      if not byIcon[row.sprite] then
        out[#out + 1] = row
      end
    end
    return out
  end

  -- Opens the search over the current tab's kind, adding to the group def.
  function openSearch(def)
    adding = def
    local seen = {}
    for key in pairs(tabDef.find.kind == "buff" and saved.auras() or saved.tracked(tab)) do
      seen[#seen + 1] = tonumber(key)
    end
    table.sort(seen)
    local rows = search.withSeen(deps.catalog, tabDef.find.kind, seen, function(sprite)
      local info = deps.info(sprite)
      return info.name, info.info
    end)
    if def.kind == "custom" then
      rows = withAbilities(rows, saved.buffGroup(def.value).sprites)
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

  -- Look ------------------------------------------------------------------------------------------------

  local labelsPopup = colourpicker.create(page, {
    w = width,
    h = height,
    closed = function()
      redraw()
    end,
  })
  -- The aura row whose labels the Look tab shows, one of the current tab's labelRows.
  local labelsRow = nil

  -- Builds the Look tab, whose parts each tab shows its own of: a button for each of its aura rows, the chosen row's
  -- Show as and bar settings beside the tab's icon style, the row's label table under a Labels heading and a button
  -- that puts its labels back to their defaults.
  function buildLook()
    local layer = draw.new(ui.Layer, page)
    layer:SetSize(width, height)
    local pickY = top
    local formY = pickY + TAB_H + 10
    local columnW = (width - 2 * MARGIN - COLUMN_GAP) // 2
    local rightX = MARGIN + columnW + COLUMN_GAP
    local headingY = formY + 5 * LOOK_ROW_H + LABELS_GAP
    local labelsHeading = text(layer, FONTS.body, ui.AlignMode.TOPLEFT, MARGIN, headingY, 200, 22)
    set(labelsHeading, "content", "Labels")
    set(labelsHeading, "rgb", COLOURS.accent)
    -- Each tab's row buttons on a layer of its own, by tab id.
    local picks = {}
    for _, def in ipairs(TABS) do
      local row = draw.new(ui.Layer, layer)
      row:SetSize(width, height)
      local group = controls.optionGroup(row)
      local options = {}
      for i, labelRow in ipairs(def.labelRows) do
        local x = MARGIN + (i - 1) * (ROW_PICK_W + 6)
        options[i] = controls.option(row, labelRow.label, x, pickY, ROW_PICK_W, TAB_H, function()
          labelsPopup.close()
          labelsRow = labelRow.row
          redraw()
        end, group)
        options[i].row = labelRow.row
      end
      picks[def.id] = { layer = row, options = options }
    end
    local tableY = headingY + 26
    local rows = savedappearance.LABEL_GROUPS
    -- Every row has a Time and a Stacks label, so one table serves them all, reading the chosen row's, or a custom
    -- group's own.
    local function own(labelID)
      return labelsRow .. labelID
    end
    local function customGroup()
      return saved.buffGroup(labelsRow)
    end
    local tableRows = { { id = "Time", label = "Time left" }, { id = "Stacks", label = "Stacks" } }
    local labelTable = labeltable.create(layer, MARGIN, tableY, width - 2 * MARGIN, tableRows, {
      popup = labelsPopup,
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
        local role = labelID == "Time" and style.AURA_TEXT[labelsRow] or "small"
        return style.ROLES[role] + saved.appearance().textStep
      end,
      hudRgb = function()
        return style.find(style.TEXT_COLOURS, saved.appearance().textColour).rgb
      end,
      recent = saved.recentColours,
      addRecent = saved.addRecentColour,
    })
    controls.button(layer, "Reset labels", MARGIN, tableY + labelTable.h + 12, 130, TAB_H, "dark", function()
      labelsPopup.close()
      if customGroup() then
        saved.resetBuffGroupLabels(labelsRow)
      else
        saved.resetElementLabels(rows[labelsRow])
      end
      changed()
    end)
    local timers = timerform.create(layer, MARGIN, rightX, formY, columnW, LOOK_ROW_H, labelsPopup, {
      kind = "aura",
      value = function()
        return saved.auraTimers(labelsRow)
      end,
      set = function(field, value, preview)
        if saved.setAuraTimer(labelsRow, field, value, preview) then
          changed()
        end
      end,
      recent = saved.recentColours,
      addRecent = saved.addRecentColour,
    })
    -- Each icon style's row on a layer of its own, by field, beside Show as. Built last, so its list opens over the
    -- rows under it.
    local styleRows = {}
    for _, iconStyle in ipairs({ AURA_ICONS_STYLE, DEBUFF_EDGE_STYLE }) do
      local row = draw.new(ui.Layer, layer)
      row:SetSize(width, height)
      ruleform.row(row, 1, rightX, formY, columnW, LOOK_ROW_H, iconStyle.label)
      local dropdown = ruleform.dropdown(row, rightX, formY, columnW, LOOK_ROW_H, iconStyle.choices, function(id)
        local value = style.find(iconStyle.choices, id).value
        if value ~= saved.appearance()[iconStyle.field] then
          saved.setAppearance(iconStyle.field, value)
          changed()
        end
      end)
      styleRows[iconStyle.field] = { layer = row, dropdown = dropdown, style = iconStyle }
    end
    lookTab = {
      layer = layer,
      show = function()
        local listed = false
        for _, labelRow in ipairs(tabDef.labelRows) do
          listed = listed or labelRow.row == labelsRow
        end
        if not listed then
          labelsRow = tabDef.labelRows[1].row
        end
        local appearance = saved.appearance()
        local asBars = saved.auraTimers(labelsRow).show == "bars"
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
        for id, pick in pairs(picks) do
          set(pick.layer, "hidden", id ~= tab)
          for _, option in ipairs(pick.options) do
            controls.showOption(option, option.row == labelsRow)
          end
        end
        labelTable.show()
        labelsPopup.redraw()
      end,
    }
  end

  -- Tooltip ---------------------------------------------------------------------------------------------

  deps.tooltip.hover(tiles, function(i)
    local t = tiles[i]
    if t.sprite == nil or drag.dragging() then
      deps.tooltip.hide()
      return
    end
    local x, y = toScreen(t.x, t.y)
    deps.tooltip.show({
      title = entryName(t.sprite) or "Unknown",
      info = tabDef.custom and "Drag to sort it" or "Drag to sort or move it, or click for options",
    }, x, y, SIZE)
  end)

  return {
    redraw = redraw,
    follow = function()
      drag.follow()
      finder.follow()
      labelsPopup.follow()
    end,
    close = function()
      drag.cancel()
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
    end,
  }
end

return buffspage
