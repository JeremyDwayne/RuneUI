-- Edit mode's stack bars panel: whether the group has one place or one for each combat style, tabs for the styles,
-- and the chosen style's bars, dragged by six dots into another order and ticked in or out of the group.
local bardefs = require("src/settings/bardefs")
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local listdrag = require("src/ui/listdrag")
local rowlist = require("src/ui/rowlist")
local showrules = require("src/track/showrules")
local style = require("src/settings/style")
local util = require("src/lib/util")

local stackpanel = {}

local set = draw.set
local rect = draw.rect
local text = draw.text
local FONTS = draw.FONTS
local COLOURS = draw.COLOURS

local WIDTH = 264
local PAD = 8
local PLACES_Y, PLACES_H = 30, 24
local TABS_Y, TABS_H = 60, 22
local LIST_Y = 88
local ROW_H = 26
local CHIP = 12
local NOTE_W = 80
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

-- A row of choices h high at y on layer, each { id, label, w }, the chosen one in teal with dark text. onPick(id)
-- runs on a click. Returns show(id).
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
      draw.tick(part.tick, COLOURS.accentText)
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

-- The panel on root, hidden until open. deps: { saved = src/settings/settings, style() = the
-- combat style in hand or nil, away(name) = whether a bar's weapon or ammo is not in use, changed() redrawing and
-- placing the HUD }. Returns { layer, w, h, open, close, isOpen, style, show, follow, cancel, destroy }, a
-- src/editmode/popups popup: style is the one whose bars the HUD shows, that in hand until a tab is picked, and nil
-- while closed; show redraws the panel from settings; follow runs every frame to move a held row, and cancel ends one,
-- returning whether it did.
function stackpanel.create(root, deps)
  local saved = deps.saved
  local layer = draw.new(ui.Layer, root)
  set(layer, "hidden", true)
  local edge = rect(layer, COLOURS.border, 0, 0, WIDTH, 0)
  local bg = draw.hitArea(rect(layer, COLOURS.panel, 1, 1, WIDTH - 2, 0))
  set(text(layer, FONTS.body, ui.AlignMode.TOPLEFT, PAD, 4, WIDTH - 2 * PAD, 22), "content", "Stack bars")
  local shown, picked = false, nil
  local panel = { layer = layer, w = WIDTH, h = 0 }

  function panel.style()
    return shown and (picked or deps.style() or TABS[1].id) or nil
  end

  -- The bars that show with style: on, ticked for it, and once their weapon has been worn.
  local function listed(combat)
    local out = {}
    for _, name in ipairs(saved.stackOrder()) do
      local bar, def = saved.resourceBars()[name], bardefs.BY_NAME[name]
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

  local function build(row, w, i)
    local x, checkX = listdrag.TEXT_X, w - PAD - controls.CHECK
    rect(row.layer, i % 2 == 0 and COLOURS.popup or COLOURS.panel, 0, 0, w, ROW_H)
    rect(row.layer, COLOURS.border, x, 7, CHIP, CHIP)
    row.chip = rect(row.layer, COLOURS.panel, x + 1, 8, CHIP - 2, CHIP - 2)
    row.title = text(row.layer, FONTS.small, ui.AlignMode.TOPLEFT, x + 20, 0, w - x - 20, ROW_H)
    row.note = text(row.layer, FONTS.small, ui.AlignMode.BOTTOMRIGHT, checkX - 8 - NOTE_W, 0, NOTE_W, ROW_H)
    set(row.note, "rgb", COLOURS.dimText)
    row.check = controls.check(row.layer, checkX, (ROW_H - controls.CHECK) // 2, function(ticked)
      saved.setStackAlone(row.item, not ticked)
      deps.changed()
    end)
  end

  local function fill(row, name)
    local def, alone = bardefs.BY_NAME[name], saved.stackAlone(name)
    local tint = style.STYLE_COLOURS[panel.style()] or def.rgb
    set(row.chip, "rgb", style.colourRgb(saved.resourceBars()[name].colour, def.rgb, tint))
    set(row.title, "content", def.label)
    local away = def.keep ~= nil and deps.away(name)
    set(row.note, "content", alone and "on its own" or away and (def.ammo and "not in use" or "not worn") or "")
    row.check.show(not alone)
  end

  -- Every bar in the order given, but for those in names, which take each other's places to be in the order of that.
  local function sorted(order, names)
    local out, n = {}, 0
    for i, name in ipairs(order) do
      local has = util.indexOf(names, name) ~= nil
      n = has and n + 1 or n
      out[i] = has and names[n] or name
    end
    return out
  end

  -- The order before the drag under way, which the HUD shows changed until the drop saves it.
  local before = nil
  local box = { x = 1, y = LIST_Y, w = WIDTH - 2, rows = #bardefs.STACKS }
  local list = rowlist.create(layer, box, ROW_H, false, build, fill, {
    palette = { accent = COLOURS.accent, mutedText = COLOURS.text },
    over = function(names)
      before = before or saved.stackOrder()
      saved.setStackOrder(sorted(before, names), true)
      deps.changed()
    end,
    move = function()
      saved.setStackOrder(saved.stackOrder())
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

  local hint = text(layer, FONTS.small, ui.AlignMode.TOPLEFT, PAD, 0, WIDTH - 2 * PAD, 16)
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
    if not shown then
      return
    end
    local names = listed(panel.style())
    showPlaces(saved.stacksPerStyle())
    showTabs(panel.style())
    list.show(names)
    local bottom = LIST_Y + #names * ROW_H + 4
    set(
      hint,
      "content",
      #names > 0 and "Drag to reorder. Untick to move a bar alone." or "No bar here until you wear its weapon."
    )
    draw.pos(hint, PAD, bottom)
    bottom = bottom + 20
    allBack.group.set("hidden", not anyAlone())
    if anyAlone() then
      allBack.group.place(PAD, bottom)
      bottom = bottom + BUTTON_H + PAD
    end
    panel.h = bottom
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
    list.cancel()
    local previewed = picked ~= nil
    shown, picked = false, nil
    set(layer, "hidden", true)
    if previewed then
      deps.changed()
    end
  end

  panel.follow, panel.cancel = list.follow, list.cancel

  function panel.destroy()
    list.destroy()
    layer:Destroy()
  end

  return panel
end

return stackpanel
