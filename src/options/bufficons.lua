-- The Buffs page's groups of icons, wrapping in their sorted order. Dragging an icon swaps it with the one it lands
-- on or inserts it between two, in its group or another, clicking one chooses it for the panel, and hovering shows
-- its name. An icon is tagged with the weapons it shows with. A group that is a HUD aura row sets its Icon size over
-- its icons, and ends them with a "+" that opens the search.
local bufftabs = require("src/options/bufftabs")
local controls = require("src/ui/controls")
local dragdrop = require("src/ui/dragdrop")
local draw = require("src/ui/draw")
local editor = require("src/lib/editor")
local savedappearance = require("src/settings/savedappearance")
local showrules = require("src/track/showrules")
local tileicon = require("src/settings/tileicon")
local tilelook = require("src/options/tilelook")

local bufficons = {}

local set = draw.set
local COLOURS = draw.WINDOW
local FONTS = draw.FONTS
local SIZE = 30
local GAP = 3
local STEP = SIZE + GAP
-- Icons a tab can show, and how many of its groups, from the first, can be HUD rows.
local TILES = 120
local SIZED = 2
local MARGIN = 24
local HEADER = 20
local PAD = 6
-- The gap between two groups.
local GROUP_GAP = 12
-- Untracked and hidden icons draw dim inside a dashed box.
local DIM = 0.38
-- An Icon size line's height, and its stepper's height and place from the group's left.
local SIZES_H = 36
local STEPPER_H = 28
local STEPPER_X = 76
-- The side of a Keep up mark, a tag's height and the width of a character in it.
local MARK = 11
local TAG_H = 11
local TAG_CHAR_W = 6
local LETTERS = { necromancy = "N", magic = "MG", ranged = "R", melee = "ML" }
local HANDS_TAGS = { two = "2H", dual = "DW" }

-- The tag of an icon that shows with rule: its styles' letters, or else its hands, or nil for any weapon.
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

-- Shows letters on a white mark on tile t, name "tag" at its bottom left or "keep" at its top right, or hides it when
-- nil. Built when a tile first shows one.
local function showMark(content, t, name, letters)
  local m = t[name]
  if m == nil and letters == nil then
    return
  end
  if m == nil then
    m = { bg = draw.rect(content, COLOURS.ring, 0, 0, MARK, MARK) }
    m.label = draw.windowText(content, FONTS.small, ui.AlignMode.CENTRE, 0, 0, MARK, MARK)
    set(m.label, "rgb", COLOURS.accentText)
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

local function newTile(content, scroll)
  local t = {
    edge = draw.hitArea(draw.rect(content, COLOURS.border, 0, 0, SIZE, SIZE)),
    background = draw.rect(content, tileicon.BACKGROUND, 0, 0, SIZE - 2, SIZE - 2),
    icon = draw.new(ui.Sprite, content),
    size = SIZE,
  }
  t.icon:SetSize(SIZE - 2, SIZE - 2)
  scroll.wheel(t.edge)
  return t
end

-- The Icon size line of slot's group, w wide, on a layer of its own. Returns { place(x, y), show() }: show hides it
-- for a group that is no HUD row.
local function sizeLine(tab, slot, w)
  local scroll = tab.scroll
  local layer = draw.new(ui.Layer, scroll.content)
  layer:SetSize(w, SIZES_H)
  set(draw.windowText(layer, FONTS.body, ui.AlignMode.TOPLEFT, 0, 0, 80, SIZES_H), "content", "Icon size")
  local limits = savedappearance.AURA_ICON
  local top = (SIZES_H - STEPPER_H) // 2
  local icon = controls.stepper(layer, STEPPER_X, top, limits.min, limits.max, 1, function(value)
    local row = slot.def.row
    if value == tab.iconSize(row) then
      return
    end
    if tab.saved.buffGroup(row) ~= nil then
      tab.saved.setBuffGroupSize(row, value)
    else
      tab.saved.setAppearance(row .. "Icon", value)
    end
    tab.changed()
  end)
  for _, c in ipairs({ icon.field, icon.buttons[1], icon.buttons[2] }) do
    scroll.wheel(c)
  end
  local field = { y = 0, h = icon.fieldH, clip = icon.clip }
  scroll.edge(field)
  return {
    place = function(x, y)
      draw.pos(layer, x, y)
      field.y = y + icon.fieldY
    end,
    show = function()
      local sized = slot.def ~= nil and slot.def.row ~= nil
      set(layer, "hidden", not sized)
      if sized then
        icon.show(tab.iconSize(slot.def.row))
      end
    end,
  }
end

-- The parts of one group, w wide: its heading, note and box, and while its def, the group of the tab it shows or nil,
-- is a HUD row, its "+" and, when sized, its Icon size line. Its list, top, bottom and lines are set as it is placed.
local function newSlot(tab, w, sized)
  local content = tab.scroll.content
  local slot = {
    label = draw.windowText(content, FONTS.body, ui.AlignMode.TOPLEFT, MARGIN, 0, 200, 18),
    note = draw.windowText(content, FONTS.small, ui.AlignMode.TOPLEFT, MARGIN + 140, 0, w - 140, 18),
    box = draw.rect(content, COLOURS.row, MARGIN, 0, w, 0),
    plus = draw.group(),
  }
  set(slot.note, "rgb", COLOURS.mutedText)
  slot.sizes = sized and sizeLine(tab, slot, w) or nil
  local edge = slot.plus.add(draw.hitArea(draw.rect(content, COLOURS.bronze, 0, 0, SIZE, SIZE)), 0, 0)
  slot.plus.add(draw.rect(content, COLOURS.sidebar, 0, 0, SIZE - 2, SIZE - 2), 1, 1)
  local glyph = slot.plus.add(draw.windowText(content, FONTS.seconds, ui.AlignMode.CENTRE, 0, 0, SIZE, SIZE), 0, 0)
  set(glyph, "content", "+")
  set(glyph, "rgb", COLOURS.accent)
  draw.on(edge, "ONCLICK", function(_, _, cy)
    if tab.scroll.inView(slot.plus.y + cy) then
      tab.search.open(slot.def)
    end
  end)
  tab.scroll.wheel(edge)
  return slot
end

-- The icons on the content of tab.scroll, w wide, tab being src/options/buffspage's tab shown. Returns the functions
-- below, with dragging, follow and cancel of the drag.
function bufficons.create(tab, w)
  local saved, scroll, state = tab.saved, tab.scroll, tab.state
  local content = scroll.content
  local boxW = w - 2 * MARGIN
  local cols = (boxW - 2 * PAD + GAP) // STEP
  -- Each kind's full display order, from the last show.
  local orders = {}

  local slots = {}
  for i = 1, bufftabs.MAX_GROUPS do
    slots[i] = newSlot(tab, boxW, i <= SIZED)
  end
  -- The dashed box round each icon of a dim group, on one canvas over the boxes, as a tab lists one at most.
  local dashes = draw.new(ui.Canvas, content)
  dashes:SetPos(0, 0)
  local dashKey = nil
  local tiles = {}
  for i = 1, TILES do
    tiles[i] = newTile(content, scroll)
  end
  -- The outline round the chosen icon.
  local ring = draw.outline(content, COLOURS.ring, 2)
  draw.hideAll(ring, true)
  local feedback = dragdrop.feedback(content, SIZE, GAP)

  -- The position of the kth icon of slot.
  local function spot(slot, k)
    return MARGIN + PAD + (k - 1) % cols * STEP, slot.top + PAD + (k - 1) // cols * STEP
  end

  -- Shows slot's def, holding slot.list, with its heading at y.
  local function placeSlot(slot, y)
    local def = slot.def
    set(slot.label, "content", def.label)
    draw.pos(slot.label, MARGIN, y)
    set(slot.note, "content", #slot.list .. ". " .. def.note)
    draw.pos(slot.note, MARGIN + 140, y + 2)
    slot.top = y + HEADER
    local spots = #slot.list
    if def.row ~= nil then
      slot.sizes.place(MARGIN, slot.top)
      slot.top = slot.top + SIZES_H
      spots = spots + 1
    end
    slot.lines = math.max(1, (spots + cols - 1) // cols)
    local boxH = slot.lines * STEP - GAP + 2 * PAD
    slot.bottom = slot.top + boxH
    draw.pos(slot.box, MARGIN, slot.top)
    draw.size(slot.box, boxW, boxH)
    if def.row ~= nil then
      slot.plus.place(spot(slot, #slot.list + 1))
    end
  end

  local function showTile(t, def, entry, x, y)
    t.sprite, t.def, t.x, t.y = entry, def, x, y
    draw.pos(t.edge, x, y)
    draw.pos(t.background, x + 1, y + 1)
    draw.pos(t.icon, x + 1, y + 1)
    local icon = tab.icon(entry)
    set(t.edge, "hidden", false)
    set(t.background, "hidden", false)
    set(t.background, "alpha", def.dim and DIM or 1)
    set(t.background, "rgb", tab.look(entry, def.row, "background"))
    set(t.edge, "rgb", tilelook.edge(tab.look(entry, def.row, "border")))
    set(t.icon, "hidden", icon == nil)
    if icon ~= nil then
      draw.icon(t.icon, icon)
    end
    set(t.icon, "alpha", def.dim and DIM or 1)
    local keeps = (def.value == "upkeep" or def.kind == "custom") and saved.keepsUp(entry)
    showMark(content, t, "keep", keeps and "K" or nil)
    showMark(content, t, "tag", tagOf(saved.auraRule(bufftabs.kindOf(def, entry))))
  end

  -- Draws the dashed boxes round the first shown icons of slot, unless they are where they were.
  local function showDashes(slot, shown)
    local key = slot.top .. ":" .. shown
    if dashKey == key then
      return
    end
    dashKey = key
    draw.size(dashes, w, slot.bottom)
    dashes:Clear()
    for k = 1, shown do
      local x, y = spot(slot, k)
      draw.dashedBoxAt(dashes, x - 1, y - 1, SIZE + 2, SIZE + 2, 1, draw.opaque(COLOURS.mutedText))
    end
  end

  local icons = {}

  -- Shows the groups of tab.def from y, their entries out of lists, src/track/auralists' groups. Returns the chosen
  -- icon's tile or nil, and where the next group would start.
  function icons.show(lists, y)
    orders = lists.order
    local used, chosen, dim = 0, nil, false
    for i, slot in ipairs(slots) do
      local def = tab.def.groups[i]
      slot.def = def
      draw.hideAll({ slot.label, slot.note, slot.box }, def == nil)
      if slot.sizes ~= nil then
        slot.sizes.show()
      end
      slot.plus.set("hidden", def == nil or def.row == nil)
      if def ~= nil then
        slot.list = bufftabs.entries(saved, def, lists)
        placeSlot(slot, y)
        local shown = math.min(#slot.list, TILES - used)
        for k = 1, shown do
          local t = tiles[used + k]
          showTile(t, def, slot.list[k], spot(slot, k))
          chosen = t.sprite == state.icon and t or chosen
        end
        used = used + shown
        if def.dim then
          dim = true
          showDashes(slot, shown)
        end
        y = slot.bottom + GROUP_GAP
      end
    end
    set(dashes, "hidden", not dim)
    for i = used + 1, TILES do
      local t = tiles[i]
      t.sprite, t.def = nil, nil
      draw.hideAll({ t.edge, t.background, t.icon }, true)
      showMark(content, t, "keep", nil)
      showMark(content, t, "tag", nil)
    end
    draw.hideAll(ring, chosen == nil)
    if chosen ~= nil then
      draw.placeOutline(ring, chosen.x, chosen.y, SIZE, SIZE)
    end
    return chosen, y
  end

  local function drop(t, slot, target)
    if bufftabs.move(saved, orders, t.sprite, t.def, slot.def, slot.list, target) then
      tab.changed()
    end
  end

  -- Moves tile t's icon to the end of the tab's ith group.
  function icons.append(t, i)
    drop(t, slots[i], { kind = "insert", index = #slots[i].list + 1 })
  end

  -- The slot under content position px, py with the src/lib/editor drop target there, its index counted through the
  -- whole group, and the wrapped line holding it; or nil.
  local function targetAt(px, py)
    for _, slot in ipairs(slots) do
      if slot.def ~= nil and py >= slot.top - PAD and py <= slot.bottom + PAD then
        local y = py - slot.top - PAD
        local grid = { count = #slot.list, step = STEP, size = SIZE, perRow = cols }
        return slot, editor.gridDropTarget(grid, px - MARGIN - PAD, y), math.floor(clamp(y // STEP, 0, slot.lines - 1))
      end
    end
  end

  -- Whether tile t shows an icon wholly in view, which is when it takes a press.
  local function pressable(t)
    return t.sprite ~= nil and scroll.holds(t.y, SIZE)
  end

  local dropSlot, dropTarget = nil, nil
  -- On the content, after everything on it, so the ghost draws over it all.
  local drag = dragdrop.create(content, SIZE // 2, {
    -- A press while the search is open only closes it, as a click anywhere outside a popup does.
    press = function(t)
      if tab.search.isOpen() then
        tab.search.close()
        return false
      end
      if not pressable(t) then
        return false
      end
      tab.tooltip.hide()
      return true
    end,
    ghost = function(t)
      return { icon = tab.icon(t.sprite), initials = "" }
    end,
    start = function(t)
      set(t.icon, "alpha", 0.3)
    end,
    move = function(_, px, py)
      local slot, target, line = targetAt(px, py)
      dropSlot, dropTarget = slot, target
      local x, y
      if target ~= nil then
        x = MARGIN + PAD + (target.index - 1 - line * cols) * STEP
        y = slot.top + PAD + line * STEP
      end
      feedback.show(target, x, y)
    end,
    drop = function(t)
      if dropTarget ~= nil and t.sprite ~= nil then
        drop(t, dropSlot, dropTarget)
      end
    end,
    click = function(t)
      state.icon = t.sprite
      tab.redraw()
    end,
    finish = function(t)
      set(t.icon, "alpha", t.def.dim and DIM or 1)
      feedback.hide()
      dropSlot, dropTarget = nil, nil
    end,
  })
  for _, t in ipairs(tiles) do
    drag.attach(t)
  end
  icons.dragging, icons.follow, icons.cancel = drag.dragging, drag.follow, drag.cancel

  local hover = tab.tooltip.hover(tiles, function(i)
    local t = tiles[i]
    if t.sprite == nil or drag.dragging() or not scroll.inView(t.y) then
      tab.tooltip.hide()
      return
    end
    local x, y = tab.toScreen(t.x, t.y - state.scroll)
    tab.tooltip.show({
      title = tab.info(t.sprite).name or "Unknown",
      info = tab.def.custom and "Drag to sort it, click for options, or right click to remove it"
        or "Drag to sort or move it, or click for options",
    }, x, y, SIZE)
  end)

  local function remove(t)
    if t.sprite ~= nil and t.def ~= nil then
      bufftabs.track(saved, t.def, t.sprite, false)
      tab.changed()
    end
  end
  local coloured = nil
  local barColour = tab.barColourOf(function()
    return coloured
  end)
  local function openColour(t)
    if pressable(t) then
      coloured = t.sprite
      local y = t.y - state.scroll
      tab.popup.openBeside(t.x + SIZE, y, y + SIZE, barColour)
    end
  end

  -- Each name's Remove entry, as the client builds the menu every frame.
  local removeLabels = {}

  -- Adds Remove, and Bar colour for a shown icon, over the icon under the mouse to e through add(e, text, action,
  -- arg). None over an untracked debuff or during a drag.
  function icons.menuEntries(e, add)
    local t = hover.index and tiles[hover.index]
    if t == nil or t.sprite == nil or t.def == nil or t.def.dim and t.def.kind ~= "buff" or drag.dragging() then
      return
    end
    local name = tab.info(t.sprite).name or "this effect"
    removeLabels[name] = removeLabels[name] or "Remove " .. name
    add(e, removeLabels[name], remove, t)
    if not t.def.dim then
      add(e, "Bar colour", openColour, t)
    end
  end

  return icons
end

return bufficons
