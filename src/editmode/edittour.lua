-- Edit mode's tour, a card for each thing there is to know: moving a part, its anchor, moving it by a pixel, the
-- minimap button, and finishing, which closes edit mode too. A shade over everything but what a card is about, which
-- has a white outline or ring, takes the clicks on the rest, and what it is about can be tried out meanwhile. A card
-- about something that does not show is left out.
local bardefs = require("src/settings/bardefs")
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local edittoolbar = require("src/editmode/edittoolbar")
local layout = require("src/lib/layout")
local paragraphs = require("src/ui/paragraphs")
local util = require("src/lib/util")

local edittour = {}

local set = draw.set
local FONTS = draw.FONTS
local COLOURS = draw.COLOURS

local W, PAD = 380, 16
local TITLE_Y, TITLE_H, TEXT_Y = 10, 20, 40
local TEXT = { x = PAD, w = W - 2 * PAD, chars = 50, space = 10 }
local BUTTON_H, BUTTON_GAP = 30, 8
-- How dark the shade is, and the space between a part and its outline.
local SHADE, ROOM = 0.66, 4
-- Between the toolbar and the card about it.
local UNDER = 12
-- The picture of a right click menu: its width, its rows' height and where their text starts.
local MENU_W, ROW_H, ROW_X = 230, 20, 8
-- Where a part sits on what it is anchored to, by the anchor's side.
local SIDES = { left = "left of", right = "right of", top = "above", bottom = "below" }

-- The middle of the top of name's part with its header, for a popup to open above it.
local function above(edit, name)
  local box = edit.overlays.box(name)
  return { x = box.x + box.w // 2, y = box.y }
end

-- What each card is about. pick(edit, names) gives the name of the part it shows, from names, those in use in stacking
-- order, or nil to leave the card out. A card without it is about the minimap button where button is true, and else
-- about the toolbar. enter(edit, name) readies the part, and text(edit, name, button) gives the paragraphs as things
-- stand, button being whether the minimap button shows.
local CARDS = {
  {
    title = "Drag a part to move it",
    -- The one that the most parts hang from.
    pick = function(edit, names)
      local best, most = nil, -1
      for _, name in ipairs(names) do
        local count = #layout.chain(edit.saved.anchors(), name)
        if count > most then
          best, most = name, count
        end
      end
      return best
    end,
    enter = function(edit, name)
      edit.overlays.raise(edit.overlays.byName[name])
      edit.overlays.refresh()
    end,
    text = function(edit, name)
      local chain, carried, others = layout.chain(edit.saved.anchors(), name), 0, -1
      for each, o in pairs(edit.overlays.byName) do
        if o.element.inUse ~= false then
          others = others + 1
          carried = carried + (util.indexOf(chain, each) and 1 or 0)
        end
      end
      local what = 2 * carried > others and "Most of the HUD is anchored to it and comes along."
        or "Parts anchored to it come along."
      return {
        "Start with " .. edit.label(name) .. ". " .. what,
        "Parts snap to each other and to the grid. Hold Shift to move freely.",
      }
    end,
  },
  {
    title = "Click a part to change its anchor",
    pick = function(edit, names)
      local anchors, first = edit.saved.anchors(), nil
      for _, name in ipairs(names) do
        if anchors[name] ~= nil and util.indexOf(names, anchors[name].target) then
          first = name == "upkeepBuffs" and name or first or name
        end
      end
      return first
    end,
    enter = function(edit, name)
      edit.pick.open(name, above(edit, name))
    end,
    text = function(edit, name)
      local anchor = edit.saved.anchors()[name]
      return {
        anchor == nil and edit.label(name) .. " has no anchor now, so it moves by itself."
          or ("%s is anchored %s %s, so the two move together."):format(
            edit.label(name),
            SIDES[anchor.side],
            edit.label(anchor.target)
          ),
        "Pick another side or spacing here, or remove the anchor to place it by itself. Width makes it as wide as "
          .. "another part.",
      }
    end,
  },
  {
    title = "Shift click a part to move it by one pixel",
    -- Not a stack bar, which a Shift click opens a list for too.
    pick = function(_, names)
      local first = nil
      for _, name in ipairs(names) do
        if name == "target" then
          return name
        elseif not bardefs.isStack(name) then
          first = first or name
        end
      end
      return first
    end,
    enter = function(edit, name)
      edit.lock(edit.overlays.byName[name])
    end,
    text = function()
      return {
        "It turns white while it is locked. H, J, K and L move it left, down, up and right.",
        "Esc unlocks it.",
      }
    end,
  },
  {
    title = "Open RuneUI from the minimap",
    button = true,
    text = function(_, _, button)
      if not button then
        return { "The button is hidden now. RuneUI's panel on the ribbon can show it, and opens the options too." }
      end
      return {
        "Click this button to open the options. Drag it along the minimap's edge, or anywhere else.",
        "Right click it for Edit mode and these switches.",
      }
    end,
  },
  {
    title = "Start over, or finish",
    text = function(_, _, button)
      local parts = {
        "Reset positions places every part clear of the game windows you have open. Finish or Done closes edit mode.",
        "Hold Shift and hover over the HUD to see what each part is.",
      }
      if not button then
        table.insert(parts, 2, "To come back, pick Edit mode in the options.")
      end
      return parts
    end,
  },
}

-- The shade over the window on parent, hidden, in pixels from the window's top left. Returns show(w, h, hole, other),
-- which darkens a window of w by h but for hole, a rect or nil, and outlines that and other, one drawn over the shade,
-- or nil. No size hides it.
local function shade(parent)
  local layer = draw.span(parent)
  set(layer, "hidden", true)
  local sides = {}
  for i = 1, 4 do
    sides[i] = draw.hitArea(draw.rect(layer, COLOURS.border, 0, 0, 0, 0))
    set(sides[i], "alpha", SHADE)
  end
  local edge, otherEdge = draw.outline(layer, COLOURS.highlight, 2), draw.outline(layer, COLOURS.highlight, 2)

  local function side(i, x, y, w, h)
    draw.pos(sides[i], x, y)
    draw.size(sides[i], math.max(0, w), math.max(0, h))
  end

  return function(w, h, hole, other)
    set(layer, "hidden", w == nil)
    if w == nil then
      return
    end
    draw.hideAll(edge, hole == nil)
    hole = hole or { x = 0, y = 0, w = 0, h = 0 }
    local left, top = clamp(hole.x, 0, w), clamp(hole.y, 0, h)
    local right, bottom = clamp(hole.x + hole.w, 0, w), clamp(hole.y + hole.h, 0, h)
    side(1, 0, 0, w, top)
    side(2, 0, bottom, w, h - bottom)
    side(3, 0, top, left, bottom - top)
    side(4, right, top, w - right, bottom - top)
    draw.placeOutline(edge, left, top, right - left, bottom - top)
    draw.hideAll(otherEdge, other == nil)
    if other ~= nil then
      draw.placeOutline(otherEdge, other.x, other.y, other.w, other.h)
    end
  end
end

-- A picture of a right click menu on parent. Returns show(entries, y), which draws it with entries, each { text }, from
-- y down and returns where it ends. None hides it.
local function menuPicture(parent)
  local layer = draw.new(ui.Layer, parent)
  local edge = draw.rect(layer, COLOURS.spotEdge, 0, 0, 0, 0)
  local face = draw.inside(layer, COLOURS.border, 0, 0, MENU_W, 2)
  local rows = {}
  return function(entries, y)
    set(layer, "hidden", #entries == 0)
    if #entries == 0 then
      return y
    end
    for i, entry in ipairs(entries) do
      rows[i] = rows[i]
        or draw.text(layer, FONTS.tipText, ui.AlignMode.TOPLEFT, ROW_X, 1 + (i - 1) * ROW_H, MENU_W - 2 * ROW_X, ROW_H)
      set(rows[i], "content", entry.text)
    end
    local h = #entries * ROW_H + 2
    draw.pos(layer, PAD, y)
    draw.size(layer, MENU_W, h)
    draw.size(edge, MENU_W, h)
    draw.size(face, MENU_W - 2, h - 2)
    return y + h
  end
end

-- edit is what src/editmode/editmode shares with its parts, minimap is src/elements/minimapicon, and menu() gives the
-- entries of its right click menu, each { text }. Built after what the shade covers and before the anchor popup, which
-- draws over it. Returns { start(), close(), follow(), destroy() }: start shows the first card, close returns whether
-- the tour was open, and follow keeps the shade and the card to what they are about once anything moved.
function edittour.create(edit, minimap, menu)
  local tour = {}
  local over = draw.span(edit.root)
  local darken = shade(over)
  -- The cards shown, each { about, name }, and which one is, nil while the tour is closed.
  local cards, at = {}, nil

  local layer = draw.new(ui.Layer, over)
  set(layer, "hidden", true)
  -- The card as a src/editmode/popups popup, which may cover the parts it is not about, as the shade does.
  local popup = { layer = layer, w = W, h = 0, covers = true }
  local border = draw.rect(layer, COLOURS.spotEdge, 0, 0, 0, 0)
  local face = draw.hitArea(draw.inside(layer, COLOURS.popup, 0, 0, W, 2))
  local title = draw.text(layer, FONTS.smallSeconds, ui.AlignMode.TOPLEFT, PAD, TITLE_Y, W - 2 * PAD, TITLE_H)
  local write = paragraphs.create(layer, COLOURS.text, TEXT)
  local picture = menuPicture(layer)
  local count = draw.text(layer, FONTS.body, ui.AlignMode.TOPLEFT, PAD, 0, 60, BUTTON_H)
  local show

  local function button(label, w, fill, onClick)
    return { w = w, group = controls.button(layer, label, 0, 0, w, BUTTON_H, fill, onClick).group }
  end
  local skip = button("Skip tour", 88, "edged", function()
    tour.close()
  end)
  local back = button("Back", 62, "edged", function()
    show(at - 1)
  end)
  local forward = button("Next", 62, "accent", function()
    show(at + 1)
  end)
  local finish = button("Finish", 74, "accent", edit.finish)

  -- Writes the card and fits it to its text.
  local function fill()
    local card, last = cards[at], at == #cards
    set(title, "content", card.about.title)
    local shown = minimap.at() ~= nil
    local y = write(card.about.text(edit, card.name, shown), TEXT_Y)
    local pictured = card.about.button and shown
    y = picture(pictured and menu() or {}, y + (pictured and TEXT.space or 0)) + UNDER
    set(count, "content", at .. " of " .. #cards)
    draw.pos(count, PAD, y)
    local x, hidden = W - PAD, { [finish] = not last, [forward] = last, [back] = at == 1, [skip] = last }
    for _, each in ipairs({ finish, forward, back, skip }) do
      each.group.set("hidden", hidden[each])
      if not hidden[each] then
        each.group.place(x - each.w, y)
        x = x - each.w - BUTTON_GAP
      end
    end
    popup.h = y + BUTTON_H + PAD
    draw.size(layer, W, popup.h)
    draw.size(border, W, popup.h)
    draw.size(face, W - 2, popup.h - 2)
  end

  -- What the card is about, a rect in pixels from the window's bottom center, and the anchor popup's while that is open
  -- on it. Nil for the minimap button, which is drawn over the shade.
  local function lit()
    local name = cards[at].name
    if cards[at].about.button then
      return nil
    elseif name == nil then
      local bar = edittoolbar.BOX
      return { x = bar.x, y = bar.y - edit.pixels(edit.h), w = bar.w, h = bar.h }
    end
    local r, anchors = edit.inPixels(edit.overlays.box(name)), edit.popups.box(edit.menu)
    if edit.pick.editing == name and edit.pick.gauge ~= nil then
      r = layout.round(r, edit.pick.gauge)
    end
    return r, anchors and edit.inPixels(anchors)
  end

  -- Whether the player has to see the rest of the HUD, to drop a part or to pick what to anchor it to.
  local function seesAll()
    local name = cards[at].name
    return name ~= nil and (edit.pick.name ~= nil or edit.drag.moving() or edit.elements[name].inUse == false)
  end

  -- Puts a card about no part beside the minimap button while it is about that and it shows, or else under the
  -- toolbar. The window is w by h pixels.
  local function place(w, h)
    local ring = cards[at].about.button and minimap.at()
    if not ring then
      draw.place(layer, -W // 2, edittoolbar.BOX.y + edittoolbar.BOX.h + UNDER, 0.5, 0)
    else
      local middle = { x = ring.x + ring.w // 2, y = ring.y + ring.h // 2 }
      local x, y = layout.beside(middle, W, popup.h, { ring }, { x = 0, y = 0, w = w, h = h })
      draw.place(layer, x or 0, y or 0, 0, 0)
    end
  end

  function tour.follow()
    if at == nil then
      return
    end
    fill()
    local w, h = edit.pixels(edit.w), edit.pixels(edit.h)
    -- A rect on the shade, with room round it.
    local function onShade(r, room)
      return r and { x = r.x + w // 2 - room, y = r.y + h - room, w = r.w + 2 * room, h = r.h + 2 * room }
    end
    if cards[at].name == nil then
      place(w, h)
    end
    if seesAll() then
      darken()
    else
      local hole, anchors = lit()
      darken(w, h, onShade(hole, ROOM), onShade(anchors, 0))
    end
  end

  -- Puts away what the card shown now had opened.
  local function leave()
    at = nil
    edit.popups.close(popup)
    edit.widths.close()
    edit.pick.cancel()
    edit.panel.close()
    edit.lock(nil)
    minimap.mark(nil)
  end

  -- The names of the elements in use, in stacking order.
  local function inUse()
    local names = {}
    for _, name in ipairs(edit.overlays.names) do
      if edit.elements[name].inUse ~= false then
        names[#names + 1] = name
      end
    end
    return names
  end

  function show(i)
    leave()
    local card = cards[i]
    if card.name ~= nil then
      -- What is in use, or anchored to what, can differ by now.
      card.name = card.about.pick(edit, inUse()) or card.name
      card.about.enter(edit, card.name)
    end
    at = i
    fill()
    set(layer, "hidden", false)
    if card.name ~= nil then
      -- Beside the anchor popup, when the card is about that.
      local anchors = edit.popups.box(edit.menu)
      edit.popups.open(
        popup,
        card.name,
        anchors and { x = anchors.x + anchors.w, y = anchors.y + anchors.h // 2 } or above(edit, card.name)
      )
    elseif card.about.button then
      minimap.mark(over, tour.follow)
    end
    tour.follow()
  end

  function tour.start()
    cards = {}
    for _, card in ipairs(CARDS) do
      local name = card.pick and card.pick(edit, inUse())
      if name ~= nil or card.pick == nil and (not card.button or minimap.at() ~= nil) then
        cards[#cards + 1] = { about = card, name = name }
      end
    end
    show(1)
  end

  function tour.close()
    if at == nil then
      return false
    end
    leave()
    set(layer, "hidden", true)
    darken()
    return true
  end

  function tour.destroy()
    minimap.mark(nil)
    draw.destroy(over)
  end

  return tour
end

return edittour
