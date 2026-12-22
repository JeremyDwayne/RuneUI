-- The group sidebar: the game's group window buttons as a two wide column, a HUD element that sits on the
-- screen's left edge until edit mode moves it. It draws a panel and a tile over each button, and src/groupwindow
-- moves the game's own buttons under the tiles. Every part but the tab keeps a plain component's defaults, so a
-- click lands on the game's button. The tab on its right edge folds it to Leave Group alone and back. A clear
-- cover over the game's buttons says when the cursor is on them, which is when src/groupwindow needs them to take
-- clicks.
local sidebar = {}

local controls = require("src/controls")
local draw = require("src/draw")
local hudparts = require("src/hudparts")

local set = draw.set
local pos = draw.pos
local size = draw.size
local rect = draw.rect
local FONTS = draw.FONTS
local COLOURS = draw.COLOURS

-- The column's edge padding, an icon button's size and the gap between tiles.
local PAD = 6
local SLOT = 24
local GAP = 4
local INNER = 2 * SLOT + GAP
local COLUMN_W = INNER + 2 * PAD
local FOLDED_W = SLOT + 2 * PAD
local LABEL_H = 16
local TEXT_H = 22
-- The bar shown with no column, its height, and the tab that folds and unfolds.
local BAR_W = 8
local BAR_H = 88
local TAB_W = 16
local TAB_H = 36
-- The tab's arrow in columns, each two pixels taller than the last from its point.
local ARROW = 5
local NO_TILES = {}

-- Puts c at x, y sized w by h.
local function fit(c, x, y, w, h)
  pos(c, x, y)
  size(c, w, h)
end

-- Lays src/adapter's groupButtons out as a column whose corner is at left, top on the screen, or, folded, only
-- Leave Group in a column one tile wide. Returns { x, y, w, h, tiles, bands }: tiles holds each button's { x, y,
-- w, h, sprite, text, plain, static, leave }: the labels first, then each strip's buttons in the order the strips
-- come, icons two to a row above that strip's text buttons. bands holds a { strip, x, y, w, h } per
-- click-stopping strip, around its buttons and never over another strip's.
function sidebar.column(buttons, left, top, folded)
  if folded then
    local kept = {}
    for _, b in ipairs(buttons) do
      if b.leave then
        kept[#kept + 1] = b
      end
    end
    buttons = kept
  end
  local width = folded and FOLDED_W or COLUMN_W
  local tiles, bands = {}, {}
  local y = top + PAD
  for _, b in ipairs(buttons) do
    if b.plain then
      tiles[#tiles + 1] = { x = left + PAD, y = y, w = INNER, h = LABEL_H, text = b.text, plain = true }
      y = y + LABEL_H + GAP
    end
  end
  -- Each strip's buttons, by the strip or false for none, and the strips in the order they first come.
  local groups, order = {}, {}
  for _, b in ipairs(buttons) do
    if not b.plain then
      local key = b.strip or false
      if groups[key] == nil then
        groups[key] = {}
        order[#order + 1] = key
      end
      table.insert(groups[key], b)
    end
  end
  for _, key in ipairs(order) do
    local bandTop, side = y, 0
    for _, b in ipairs(groups[key]) do
      if b.text == nil then
        local x = left + PAD + side * (SLOT + GAP)
        tiles[#tiles + 1] = { x = x, y = y, w = SLOT, h = SLOT, sprite = b.sprite, static = b.static, leave = b.leave }
        -- A folded column is one tile wide, so every icon starts a row.
        side = folded and 0 or 1 - side
        if side == 0 then
          y = y + SLOT + GAP
        end
      end
    end
    if side == 1 then
      y = y + SLOT + GAP
    end
    for _, b in ipairs(groups[key]) do
      if b.text ~= nil then
        tiles[#tiles + 1] = { x = left + PAD, y = y, w = INNER, h = TEXT_H, text = b.text, static = b.static }
        y = y + TEXT_H + GAP
      end
    end
    if key then
      bands[#bands + 1] = { strip = key, x = left, y = bandTop, w = width, h = y - bandTop }
    end
  end
  return { x = left, y = top, w = width, h = y + PAD - top, tiles = tiles, bands = bands }
end

-- What the party frames do with the game's group window, from state: { on, collapsed, map, frame, open, members,
-- canDraw }, with on and collapsed the sidebar setting, map whether the world map is open, frame src/adapter's
-- groupFrame, open whether the window is open, members how many it lists and canDraw the sidebar's. Returns
-- { held, sidebar, tiles, cells }:
-- - held is whether src/groupwindow holds the window, only ever while it has its frame alone, with the sidebar
--   folded or not, as the folded sidebar keeps Leave Group.
-- - sidebar is "full" for the buttons, "status" for the group size and Ready text while the window shares its
--   frame, or nil for none.
-- - tiles is which of a held, open window's buttons the sidebar has tiles over: "all" unfolded, "leave" for
--   Leave Group alone folded, or nil for none, as while folded with no one in the group to leave.
-- - cells is whether member cells cover the window's rows.
function sidebar.mode(state)
  if not state.on or state.map then
    return { held = false, cells = false }
  end
  if state.frame == "alone" then
    local held = state.canDraw
    local tiles = nil
    if held and state.open then
      tiles = not state.collapsed and "all" or state.members > 0 and "leave" or nil
    end
    return { held = held, sidebar = state.open and "full" or nil, tiles = tiles, cells = state.open and not held }
  end
  return { held = false, sidebar = state.frame == "shared" and state.open and "status" or nil, cells = state.open }
end

-- The group size and Ready text of src/adapter's groupButtons as plain labels, for the sidebar while the
-- window shares its frame and the game's buttons cannot sit under its tiles.
function sidebar.status(buttons)
  local labels = {}
  for _, b in ipairs(buttons) do
    if b.text ~= nil then
      labels[#labels + 1] = { text = b.text, plain = true }
    end
  end
  return labels
end

-- root is the plugin layer that draws over game windows. deps: { saved = src/settings, blocked = function
-- saying whether the options window or edit mode is open, changed = function redrawing after the tab }.
-- Returns a src/view element, { layer, bounds, inUse, hovered, setLook, update(shown, buttons), canDraw(),
-- destroy() }. hovered is whether the cursor is on the game's buttons, and changed runs as it changes.
-- The layer holds nothing but its panel, so it stays for src/view and edit mode to place. update runs each
-- server tick with whether the group window stands open behind the HUD and src/adapter's groupButtons, nil
-- while folded. It builds the panel once shown with the sidebar on, never while blocked so it cannot stack over
-- the options window, and destroys it once not. It returns the column it drew at its layer's place on the
-- screen, for src/groupwindow to put the game's buttons under, or nil while it drew none, and whether its bounds
-- changed. A tick where nothing changed writes nothing.
function sidebar.create(root, deps)
  local saved = deps.saved
  local layer = draw.new(ui.Layer, root)
  size(layer, COLUMN_W + TAB_W, BAR_H)
  local bounds = { x = 0, y = 0, w = COLUMN_W + TAB_W, h = BAR_H }
  local s = { layer = layer, bounds = bounds, inUse = saved.sidebar().on, hovered = false }
  -- The built panel's parts, nil while there is none.
  local p = nil

  local function hover(on)
    if s.hovered ~= on then
      s.hovered = on
      deps.changed()
    end
  end

  local function build()
    local panel = draw.new(ui.Layer, layer)
    local parts = { layer = panel, tiles = {} }
    -- The cover sits beside the panel, so it stays over the tiles the panel builds later.
    parts.cover = rect(layer, COLOURS.panel, 0, 0, 0, 0)
    set(parts.cover, "alpha", 0)
    draw.on(parts.cover, "ONMOUSEOVER", function()
      hover(true)
    end)
    draw.on(parts.cover, "ONMOUSELEAVE", function()
      hover(false)
    end)
    parts.face = rect(panel, COLOURS.panel, 0, 0, 0, 0)
    parts.tab = controls.button(panel, "", 0, 0, TAB_W, TAB_H, "plain", function()
      saved.setSidebar("collapsed", not saved.sidebar().collapsed)
      deps.changed()
    end)
    parts.arrow = parts.tab.group.add(draw.new(ui.Canvas, panel), 0, 0)
    size(parts.arrow, TAB_W, TAB_H)
    return parts
  end

  -- Draws the tab's arrow, pointing left to fold the column and right to unfold it. A label cannot, as one
  -- reading "<" draws nothing.
  local function pointArrow(folded)
    if p.arrowFolded == folded then
      return
    end
    p.arrowFolded = folded
    p.arrow:Clear()
    local rgba = draw.opaque(COLOURS.text)
    for i = 0, ARROW - 1 do
      local x = folded and (TAB_W + ARROW) // 2 - 1 - i or (TAB_W - ARROW) // 2 + i
      p.arrow:AddRectangle(x, TAB_H // 2 - i, 1, 2 * i + 1, rgba)
    end
  end

  -- Tile i, built the first time the game shows that many buttons: a flat face, with an icon or a label added
  -- when the tile first needs one.
  local function tile(i)
    local t = p.tiles[i]
    if t == nil then
      t = { face = rect(p.layer, COLOURS.button, 0, 0, 0, 0) }
      p.tiles[i] = t
    end
    return t
  end

  -- Draws model, a column tile, on t. left and top are the layer's place on the screen.
  local function showTile(t, model, left, top)
    local x, y = model.x - left, model.y - top
    local inset = model.plain and 0 or 2
    set(t.face, "hidden", model.plain == true)
    fit(t.face, x, y, model.w, model.h)
    local sprite = model.text == nil and model.sprite or nil
    if sprite ~= nil and t.icon == nil then
      t.icon = draw.new(ui.Sprite, p.layer)
    end
    if model.text ~= nil and t.label == nil then
      t.label = draw.text(p.layer, FONTS.small, ui.AlignMode.CENTRE, 0, 0, 0, 0)
    end
    if t.icon ~= nil then
      set(t.icon, "hidden", sprite == nil)
      if sprite ~= nil then
        fit(t.icon, x + inset, y + inset, model.w - 2 * inset, model.h - 2 * inset)
        draw.icon(t.icon, sprite)
      end
    end
    if t.label ~= nil then
      set(t.label, "hidden", model.text == nil)
      if model.text ~= nil then
        fit(t.label, x, y, model.w, model.h)
        set(t.label, "content", model.text)
      end
    end
  end

  local function hideTile(t)
    set(t.face, "hidden", true)
    if t.icon ~= nil then
      set(t.icon, "hidden", true)
    end
    if t.label ~= nil then
      set(t.label, "hidden", true)
    end
  end

  -- Destroys the panel, leaving the layer for src/view to place.
  function s.destroy()
    if p ~= nil then
      p.cover:Destroy()
      p.layer:Destroy()
      p = nil
    end
    s.hovered = false
  end

  -- The panel takes no look.
  function s.setLook()
    return false
  end

  -- Whether update would draw: the panel is built, or nothing blocks building it. While it would not, the
  -- game's buttons have no tiles over them.
  function s.canDraw()
    return p ~= nil or not deps.blocked()
  end

  function s.update(shown, buttons)
    local state = saved.sidebar()
    s.inUse = state.on
    if not state.on or not shown or (p == nil and deps.blocked()) then
      s.destroy()
      return nil, false
    end
    p = p or build()
    local left, top = hudparts.screenPos(layer, 0, 0)
    local folded = state.collapsed
    local column = buttons and sidebar.column(buttons, left, top, folded) or nil
    if column ~= nil and #column.tiles == 0 then
      column = nil
    end
    local face = column and column.w or BAR_W
    local w, h = face + TAB_W, column and column.h or BAR_H
    local moved = bounds.w ~= w or bounds.h ~= h
    bounds.w, bounds.h = w, h
    size(layer, COLUMN_W + TAB_W, h)
    size(p.layer, COLUMN_W + TAB_W, h)
    fit(p.face, 0, 0, face, h)
    p.tab.group.place(face, (h - TAB_H) // 2)
    pointArrow(folded)
    set(p.cover, "hidden", column == nil)
    if column then
      fit(p.cover, 0, 0, column.w, column.h - PAD)
    else
      s.hovered = false
    end
    local tiles = column and column.tiles or NO_TILES
    for i, model in ipairs(tiles) do
      showTile(tile(i), model, left, top)
    end
    for i = #tiles + 1, #p.tiles do
      hideTile(p.tiles[i])
    end
    return column, moved
  end

  return s
end

return sidebar
