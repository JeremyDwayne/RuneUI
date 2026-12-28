-- The group sidebar: a panel two buttons wide with a tile over each of the game's group window buttons, which
-- src/game/groupwindow moves under the tiles, so a click lands on the game's own button. RuneUI's own button, its logo,
-- comes after them and opens the options. The tab on the panel's right edge folds it to Leave Group alone and back. A
-- clear cover says when the cursor is on the buttons, the only time they take clicks.
local sidebar = {}

local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local hudparts = require("src/elements/hudparts")
local paint = require("src/ui/paint")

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
-- The logo in its tile, as big as the game's icons in theirs.
local LOGO = 20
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

-- Lays src/game/adapter's groupButtons out as a column with its corner at 0, 0: the group size, then
-- the buttons two to a row with RuneUI's own after the last, or, folded, only Leave Group in a column one tile wide.
-- Returns { x, y, w, h, tiles, band, logo }: tiles holds the group size's { x, y, w, h, text } and each button's { x,
-- y, w, h, sprite, static }, band is the { x, y, w, h } across the column that the buttons' rows take, nil with no
-- button of the game's, and logo the box of RuneUI's own, nil while folded.
function sidebar.column(buttons, folded)
  local across = folded and 1 or 2
  local width = folded and FOLDED_W or COLUMN_W
  local tiles = {}
  local y = PAD
  for _, b in ipairs(buttons) do
    if b.text ~= nil and not folded then
      tiles[#tiles + 1] = { x = PAD, y = y, w = INNER, h = LABEL_H, text = b.text }
      y = y + LABEL_H + GAP
    end
  end
  local labels, count = #tiles, 0
  -- The next button's box.
  local function slot()
    local column, row = count % across, count // across
    count = count + 1
    return { x = PAD + column * (SLOT + GAP), y = y + row * (SLOT + GAP), w = SLOT, h = SLOT }
  end
  for _, b in ipairs(buttons) do
    if b.text == nil and (b.leave or not folded) then
      local tile = slot()
      tile.sprite, tile.static = b.sprite, b.static
      tiles[#tiles + 1] = tile
    end
  end
  local logo = not folded and slot() or nil
  local h = (count + across - 1) // across * (SLOT + GAP)
  local band = #tiles > labels and { x = 0, y = y, w = width, h = h } or nil
  return { x = 0, y = 0, w = width, h = y + h + PAD, tiles = tiles, band = band, logo = logo }
end

-- column, a sidebar.column on layer, with its boxes as hudparts.screenBox gives them, where the game's own buttons go.
local function onScreen(layer, column)
  local function placed(box)
    return hudparts.screenBox(layer, box.x, box.y, box.w, box.h)
  end
  local out = placed(column)
  out.band, out.tiles = column.band and placed(column.band), {}
  for i, tile in ipairs(column.tiles) do
    out.tiles[i] = placed(tile)
    out.tiles[i].static = tile.static
  end
  return out
end

-- What the party frames do with the game's group window, from state: { on, collapsed, map, frame, open, members,
-- canDraw }: the sidebar's settings, whether the world map is open, src/game/adapter's groupFrame, whether the window
-- is open, how many members it lists and whether the sidebar can draw. Returns:
-- - held, whether src/game/groupwindow holds the window, only while the window has its frame to itself
-- - sidebar, "full" for the buttons, "status" for the group size of a window that shares its frame, or nil
-- - tiles, whether held buttons get tiles, which on a folded sidebar is Leave Group alone
-- - cells, whether member cells cover the window's rows
function sidebar.mode(state)
  if not state.on or state.map then
    return { held = false, cells = false }
  end
  if state.frame == "alone" then
    local held = state.canDraw
    local tiles = held and state.open and (not state.collapsed or state.members > 0)
    return { held = held, sidebar = state.open and "full" or nil, tiles = tiles, cells = state.open and not held }
  end
  return { held = false, sidebar = state.frame == "shared" and state.open and "status" or nil, cells = state.open }
end

-- The group size alone of src/game/adapter's groupButtons, for the sidebar while the window shares its frame and the
-- game's buttons cannot sit under its tiles.
function sidebar.status(buttons)
  local labels = {}
  for _, b in ipairs(buttons) do
    if b.text ~= nil then
      labels[#labels + 1] = b
    end
  end
  return labels
end

-- The sidebar as a src/elements/view element on root, the plugin layer over game windows. Its hovered field is
-- whether the cursor is on the game's buttons. deps: { saved = src/settings/settings, blocked() = whether the options
-- window or edit mode is open, changed = runs after a fold and as hovered changes, pointed(static) = takes the static
-- id of the game's button under the cursor, or nil, as the cursor moves and on each update with it on a tile, image =
-- the plugin's icon resource, or nil for a letter, open = runs by a click on it }.
function sidebar.create(root, deps)
  local saved = deps.saved
  local layer = draw.new(ui.Layer, root)
  size(layer, COLUMN_W + TAB_W, BAR_H)
  local bounds = { x = 0, y = 0, w = COLUMN_W + TAB_W, h = BAR_H }
  local s = { layer = layer, bounds = bounds, inUse = saved.sidebar().on, hovered = false }
  -- The built panel's parts, nil while there is none, and the tile the cursor is on, nil for none.
  local p = nil
  local over = nil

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
    parts.logo = controls.button(panel, "", 0, 0, SLOT, SLOT, "plain", function()
      deps.open()
    end)
    local mark, inset = hudparts.logo(panel, deps.image, SLOT, LOGO)
    parts.logo.group.add(mark, inset, inset)
    parts.arrow = parts.tab.group.add(draw.new(ui.Canvas, panel), 0, 0)
    size(parts.arrow, TAB_W, TAB_H)
    return parts
  end

  -- Draws the tab's arrow, pointing left to fold the column and right to unfold it. A label cannot, as one
  -- reading "<" draws nothing.
  local function pointArrow(folded)
    if not draw.stale(p.arrow, folded) then
      return
    end
    p.arrow:Clear()
    local rgba = draw.opaque(COLOURS.text)
    for i = 0, ARROW - 1 do
      local x = folded and (TAB_W + ARROW) // 2 - 1 - i or (TAB_W - ARROW) // 2 + i
      paint.rect(p.arrow, x, TAB_H // 2 - i, 1, 2 * i + 1, rgba)
    end
  end

  -- Tile i, built the first time the game shows that many buttons: a flat face, with an icon or a label added
  -- when the tile first needs one.
  local function tile(i)
    local t = p.tiles[i]
    if t == nil then
      t = { face = rect(p.layer, COLOURS.button, 0, 0, 0, 0) }
      p.tiles[i] = t
      draw.on(t.face, "ONMOUSEOVER", function()
        over = t
        deps.pointed(t.static)
      end)
      draw.on(t.face, "ONMOUSELEAVE", function()
        if over == t then
          over = nil
          deps.pointed(nil)
        end
      end)
    end
    return t
  end

  -- Draws model, a column tile, on t.
  local function showTile(t, model)
    local x, y = model.x, model.y
    t.static = model.static
    set(t.face, "hidden", model.text ~= nil)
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
        fit(t.icon, x + 2, y + 2, model.w - 4, model.h - 4)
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
    t.static = nil
    set(t.face, "hidden", true)
    if t.icon ~= nil then
      set(t.icon, "hidden", true)
    end
    if t.label ~= nil then
      set(t.label, "hidden", true)
    end
  end

  -- Destroys the panel, leaving the layer for src/elements/view to place.
  function s.destroy()
    if p ~= nil then
      draw.destroy(p.cover)
      draw.destroy(p.layer)
      p, over = nil, nil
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

  -- Runs each server tick with whether the group window stands open behind the HUD and src/game/adapter's
  -- groupButtons, nil while folded. Builds the panel once shown, never while blocked so it cannot stack over the
  -- options window, and destroys it once not. Returns the column drawn at its layer's place on the screen, for
  -- src/game/groupwindow to put the game's buttons under, or nil, and whether its bounds changed.
  function s.update(shown, buttons)
    local state = saved.sidebar()
    s.inUse = state.on
    if not state.on or not shown or (p == nil and deps.blocked()) then
      s.destroy()
      return nil, false
    end
    p = p or build()
    local folded = state.collapsed
    local column = buttons and sidebar.column(buttons, folded) or nil
    if column ~= nil and #column.tiles == 0 then
      column = nil
    end
    local face = column and column.w or BAR_W
    local w, h = face + TAB_W, column and column.h or BAR_H
    local moved = hudparts.setBounds(s, 0, 0, w, h)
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
    local logo = column and column.logo
    p.logo.group.set("hidden", logo == nil)
    if logo then
      p.logo.group.place(logo.x, logo.y)
    end
    local tiles = column and column.tiles or NO_TILES
    for i, model in ipairs(tiles) do
      showTile(tile(i), model)
    end
    for i = #tiles + 1, #p.tiles do
      hideTile(p.tiles[i])
    end
    -- A button that comes or goes puts another under a still cursor.
    if over ~= nil then
      deps.pointed(over.static)
    end
    return column and onScreen(layer, column), moved
  end

  return s
end

return sidebar
