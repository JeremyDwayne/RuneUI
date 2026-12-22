-- Edit mode's stack bars panel: whether the group has one place or one for each combat style, tabs for the styles, and
-- the chosen style's bars, dragged by six dots into another order and ticked in or out of the group.
local bardefs = require("src/bardefs")
local controls = require("src/controls")
local draw = require("src/draw")
local listdrag = require("src/listdrag")
local showrules = require("src/showrules")
local style = require("src/style")
local util = require("src/util")

local stackpanel = {}

local set = draw.set
local rect = draw.rect
local text = draw.text
local FONTS = draw.FONTS
local COLOURS = draw.COLOURS

stackpanel.WIDTH = 264
local WIDTH = stackpanel.WIDTH
local PAD = 8
local PLACES_Y, PLACES_H = 30, 24
local TABS_Y, TABS_H = 60, 22
local LIST_Y = 88
local ROW_H = 26
local CHIP = 12
local TICK = 20
local BUTTON_H = 28
-- A choice at least this wide shows a tick beside its label while it is chosen.
local TICK_W = 100
local PLACES = { { id = false, label = "One place", w = 124 }, { id = true, label = "Per style", w = 124 } }
local TABS = {
  { id = "necromancy", w = 80 },
  { id = "magic", w = 50 },
  { id = "ranged", w = 60 },
  { id = "melee", w = 58 },
}
for _, tab in ipairs(TABS) do
  tab.label = showrules.STYLE_LABELS[tab.id]
end

-- A row of choices h high at y on layer, each { id, label, w }, the chosen one in teal with dark text. onPick(id) runs
-- on a click. Returns show(id).
local function choices(layer, y, h, entries, onPick)
  local parts = {}
  local x = PAD
  for i, entry in ipairs(entries) do
    local part = { id = entry.id }
    local hit = draw.hitArea(rect(layer, COLOURS.spotEdge, x, y, entry.w, h))
    part.face = rect(layer, COLOURS.button, x + 1, y + 1, entry.w - 2, h - 2)
    part.label = text(layer, FONTS.small, ui.AlignMode.CENTRE, x, y, entry.w, h)
    set(part.label, "content", entry.label)
    if entry.w >= TICK_W then
      part.tick = draw.new(ui.Canvas, layer)
      draw.pos(part.tick, x + 10, y + h // 2 - 5)
      draw.size(part.tick, 12, 10)
      pcall(part.tick.AddLine, part.tick, 1, 5, 4, 8, 2, draw.opaque(COLOURS.accentText))
      pcall(part.tick.AddLine, part.tick, 4, 8, 10, 1, 2, draw.opaque(COLOURS.accentText))
    end
    draw.on(hit, "ONCLICK", function()
      onPick(entry.id)
    end)
    parts[i] = part
    x = x + entry.w
  end
  return function(id)
    for _, part in ipairs(parts) do
      local chosen = part.id == id
      set(part.face, "rgb", chosen and COLOURS.accent or COLOURS.button)
      set(part.label, "rgb", chosen and COLOURS.accentText or COLOURS.text)
      set(part.label, "isShadowed", not chosen)
      if part.tick ~= nil then
        set(part.tick, "hidden", not chosen)
      end
    end
  end
end

-- The panel at x, y from root's top middle, hidden until open. deps: { saved = src/settings, style() = the combat style
-- in hand or nil, away(name) = whether a bar's weapon or ammo is not in use, changed() redrawing and placing the HUD }.
-- Returns { open, close, isOpen, style, show, follow, cancel, destroy }: style is the one whose bars the HUD shows,
-- that in hand until a tab is picked, and nil while closed; show redraws the panel from settings; follow runs every
-- frame to move a held row, and cancel ends one, returning whether it did.
function stackpanel.create(root, x, y, deps)
  local saved = deps.saved
  local layer = draw.new(ui.Layer, root)
  draw.place(layer, x, y, 0.5, 0)
  set(layer, "hidden", true)
  local edge = rect(layer, COLOURS.border, 0, 0, WIDTH, 0)
  local bg = draw.hitArea(rect(layer, COLOURS.panel, 1, 1, WIDTH - 2, 0))
  set(text(layer, FONTS.body, ui.AlignMode.TOPLEFT, 10, 4, WIDTH - 20, 22), "content", "Stack bars")
  local shown, picked = false, nil
  -- The names listed, top to bottom.
  local names = {}
  local panel = {}

  function panel.style()
    return shown and (picked or deps.style() or TABS[1].id) or nil
  end

  -- The bars that show with style: on, ticked for it, and once their weapon has been worn.
  local function listed(combat)
    local out = {}
    for _, name in ipairs(saved.stackOrder()) do
      local bar, def = saved.bars()[name], bardefs.BY_NAME[name]
      if bar.on and showrules.hasStyle(bar.rule, combat) and (not def.untilWorn or saved.seenBars()[name]) then
        out[#out + 1] = name
      end
    end
    return out
  end

  local showPlaces = choices(layer, PLACES_Y, PLACES_H, PLACES, function(perStyle)
    if perStyle ~= saved.stacksPerStyle() then
      saved.setStacksPerStyle(perStyle)
      deps.changed()
    end
  end)
  local showTabs = choices(layer, TABS_Y, TABS_H, TABS, function(combat)
    picked = combat
    deps.changed()
  end)

  -- Rows ------------------------------------------------------------------------------------------------

  local rows = {}
  for i = 1, #bardefs.STACKS do
    local top = LIST_Y + (i - 1) * ROW_H
    local r = { bg = rect(layer, i % 2 == 0 and COLOURS.popup or COLOURS.panel, 1, top, WIDTH - 2, ROW_H) }
    r.chipEdge = rect(layer, COLOURS.border, listdrag.TEXT_X, top + 7, CHIP, CHIP)
    r.chip = rect(layer, COLOURS.panel, listdrag.TEXT_X + 1, top + 8, CHIP - 2, CHIP - 2)
    r.title = text(layer, FONTS.small, ui.AlignMode.TOPLEFT, listdrag.TEXT_X + 20, top + 6, WIDTH - 60, ROW_H - 6)
    r.note = text(layer, FONTS.small, ui.AlignMode.BOTTOMRIGHT, WIDTH - 120, top, 120 - PAD - TICK - 8, ROW_H - 6)
    set(r.note, "rgb", COLOURS.dimText)
    r.check = controls.check(layer, WIDTH - PAD - TICK, top + 3, TICK, function(ticked)
      saved.setStackAlone(names[i], not ticked)
      deps.changed()
    end)
    rows[i] = r
  end

  -- The order of every bar with the one listed at from moved to to, both list indexes.
  local function moved(order, from, to)
    local out = { table.unpack(order) }
    local name, beside = names[from], names[to]
    if from ~= to then
      table.remove(out, util.indexOf(out, name))
      table.insert(out, util.indexOf(out, beside) + (to > from and 1 or 0), name)
    end
    return out
  end

  -- The order before the drag under way, which the HUD shows changed until the drop saves it.
  local before = nil
  local drag = listdrag.create(layer, 1, LIST_Y, WIDTH - 2, ROW_H, #bardefs.STACKS, {
    palette = { accent = COLOURS.accent, border = COLOURS.border, mutedText = COLOURS.text },
    count = function()
      return #names
    end,
    first = function()
      return 0
    end,
    title = function(index)
      return bardefs.BY_NAME[names[index]].label
    end,
    dim = function(row, dimmed)
      set(rows[row].title, "alpha", dimmed and 0.4 or 1)
    end,
    over = function(from, to)
      before = before or saved.stackOrder()
      saved.setStackOrder(moved(before, from, to), true)
      deps.changed()
    end,
    move = function(from, to)
      saved.setStackOrder(moved(before or saved.stackOrder(), from, to))
      before = nil
    end,
    finish = function()
      if before ~= nil then
        saved.setStackOrder(before, true)
        before = nil
      end
      deps.changed()
    end,
  })

  local hint = text(layer, FONTS.small, ui.AlignMode.TOPLEFT, 10, 0, WIDTH - 20, 16)
  set(hint, "rgb", COLOURS.dimText)
  local allBack = controls.button(layer, "Put all back", PAD, 0, WIDTH - 2 * PAD, BUTTON_H, "plain", function()
    saved.regroupStacks()
    deps.changed()
  end)

  -- Whether a bar of any style is out of the group.
  local function anyAlone()
    return #saved.groupedStacks() < #saved.stackOrder()
  end

  function panel.show()
    -- The rows keep their bars while one is dragged, as the order changes under them.
    if not shown or before ~= nil then
      return
    end
    names = listed(panel.style())
    showPlaces(saved.stacksPerStyle())
    showTabs(panel.style())
    for i, r in ipairs(rows) do
      local name = names[i]
      draw.hideAll({ r.bg, r.chipEdge, r.chip, r.title, r.note, r.check.check }, name == nil)
      if name ~= nil then
        local def, alone = bardefs.BY_NAME[name], saved.stackAlone(name)
        local tint = style.STYLE_COLOURS[panel.style()] or def.rgb
        set(r.chip, "rgb", style.colourRgb(saved.bars()[name].colour, def.rgb, tint))
        set(r.title, "content", def.label)
        local away = def.keep ~= nil and deps.away(name)
        set(r.note, "content", alone and "on its own" or away and (def.ammo and "not in use" or "not worn") or "")
        r.check.show(not alone)
      end
    end
    drag.show()
    local bottom = LIST_Y + #names * ROW_H + 4
    set(
      hint,
      "content",
      #names > 0 and "Drag to reorder. Untick to move a bar alone." or "No bar here until you wear its weapon."
    )
    draw.pos(hint, 10, bottom)
    bottom = bottom + 20
    allBack.group.set("hidden", not anyAlone())
    if anyAlone() then
      allBack.group.place(PAD, bottom)
      bottom = bottom + BUTTON_H + PAD
    end
    draw.size(layer, WIDTH, bottom)
    draw.size(edge, WIDTH, bottom)
    draw.size(bg, WIDTH - 2, bottom - 2)
  end

  function panel.isOpen()
    return shown
  end

  function panel.open()
    if shown then
      return
    end
    shown, picked = true, nil
    set(layer, "hidden", false)
    panel.show()
  end

  function panel.close()
    if not shown then
      return
    end
    drag.cancel()
    local previewed = picked ~= nil
    shown, picked = false, nil
    set(layer, "hidden", true)
    if previewed then
      deps.changed()
    end
  end

  panel.follow = drag.follow

  function panel.cancel()
    local held = drag.dragging()
    drag.cancel()
    return held
  end

  function panel.destroy()
    layer:Destroy()
  end

  return panel
end

return stackpanel
