-- Edit mode's anchors. Pressing an element's button, or clicking it, opens the src/editmode/anchormenu popup on its
-- anchor, where every change shows on the HUD at once. An element with none first picks its target: the HUD dims, a
-- click on another element opens the popup's sketch, and a click on a spot there anchors the first to it.
local bardefs = require("src/settings/bardefs")
local draw = require("src/ui/draw")
local layout = require("src/lib/layout")
local paint = require("src/ui/paint")
local widthlist = require("src/editmode/widthlist")

local anchorpick = {}

local set = draw.set
local COLOURS = draw.COLOURS
local WHITE = draw.opaque(COLOURS.highlight)
local BLACK = draw.opaque(COLOURS.border)

-- Puts canvas at at, a rect from the window's bottom center.
local function placeAt(canvas, at)
  draw.place(canvas, at.x, at.y, 0.5, 1)
  draw.size(canvas, at.w, at.h)
end

-- Draws a dashed box of w by h on canvas at x, y from the window's bottom center.
local function dashedAt(canvas, x, y, w, h)
  placeAt(canvas, { x = x, y = y, w = w, h = h })
  canvas:Clear()
  paint.dashedBox(canvas, 0, 0, w, h, 2, WHITE)
  set(canvas, "hidden", false)
end

-- The measure of an anchor's gap: how wide its line's ends are, its label's size, the smallest gap it shows, and how
-- far it sits from the end of the side the two elements share.
local MEASURE = { ends = 16, w = 48, h = 18, least = 4, inset = 80 }
local measureText = nil

-- Draws on canvas the gap between r and t, rects in pixels anchored to one another on side: a line across it with an
-- end on each, clear past the edge of the upper or left one, and saved, its size at 100%. Returns where that is, a rect
-- in pixels too, or hides it for a gap too small to hold one.
local function measure(canvas, r, t, side, clear, gap, saved)
  local m = MEASURE
  set(canvas, "hidden", gap < m.least)
  if gap < m.least then
    return
  end
  measureText = measureText or draw.textConfig(draw.FONTS.small, ui.AlignMode.CENTRE, COLOURS.highlight)
  canvas:Clear()
  local across = side == "left" or side == "right"
  local pos, size = "x", "w"
  if across then
    pos, size = "y", "h"
  end
  local from = math.max(r[pos], t[pos])
  local along = math.max(from, math.min(r[pos] + r[size], t[pos] + t[size]) - m.inset)
  if across then
    local w = math.max(gap, m.w)
    local x = (w - gap) // 2
    local at = { x = (side == "left" and r.x + r.w or t.x + t.w) + clear - x, y = along, w = w, h = m.ends + 2 + m.h }
    placeAt(canvas, at)
    paint.rect(canvas, x, 0, gap, m.ends, BLACK)
    paint.rect(canvas, x, 0, 2, m.ends, WHITE)
    paint.rect(canvas, x + gap - 2, 0, 2, m.ends, WHITE)
    paint.rect(canvas, x, m.ends // 2 - 1, gap, 2, WHITE)
    paint.rect(canvas, (w - m.w) // 2, m.ends + 2, m.w, m.h, BLACK)
    paint.text(canvas, (w - m.w) // 2, m.ends + 2, m.w, m.h, saved .. " px", measureText)
    return at
  end
  local h = math.max(gap, m.h)
  local y = (h - gap) // 2
  local at = { x = along, y = (side == "top" and r.y + r.h or t.y + t.h) + clear - y, w = m.ends + 2 + m.w, h = h }
  placeAt(canvas, at)
  paint.rect(canvas, 0, y, m.ends, gap, BLACK)
  paint.rect(canvas, 0, y, m.ends, 2, WHITE)
  paint.rect(canvas, 0, y + gap - 2, m.ends, 2, WHITE)
  paint.rect(canvas, m.ends // 2 - 1, y, 2, gap, WHITE)
  paint.rect(canvas, m.ends + 2, (h - m.h) // 2, m.w, m.h, BLACK)
  paint.text(canvas, m.ends + 2, (h - m.h) // 2, m.w, m.h, saved .. " px", measureText)
  return at
end

-- edit is what src/editmode/editmode shares with its parts. Returns the pick: name is the element choosing its target,
-- hover the one under the mouse and target the one chosen, editing the element whose anchor the popup is open on, and
-- gauge where its measure is, each nil without one.
function anchorpick.create(edit)
  local saved = edit.saved
  local pick = { name = nil, hover = nil, target = nil, editing = nil, gauge = nil }
  -- Dashed outlines over the picking element, and where the hovered spot would put it, and the open anchor's measure.
  local outline = draw.new(ui.Canvas, edit.hud)
  local landing = draw.new(ui.Canvas, edit.hud)
  local gauge = draw.new(ui.Canvas, edit.hud)
  draw.scale(gauge, 1)
  draw.hideAll({ outline, landing, gauge }, true)

  -- The element the popup is open for, or picks for.
  local function subject()
    return pick.name or pick.editing
  end

  -- Whether name's element is in use and in sight.
  local function inSight(name)
    return edit.elements[name].inUse ~= false and not edit.panel.hidden[name]
  end

  local function closeMenu()
    edit.popups.close(edit.menu)
    edit.menu.hide()
    draw.hideAll({ landing, gauge }, true)
    pick.target, pick.gauge = nil, nil
  end

  -- Ends what is under way, returning whether anything was. The shared header goes back over a locked element.
  function pick.cancel()
    if subject() == nil then
      return false
    end
    closeMenu()
    pick.name, pick.hover, pick.editing = nil, nil, nil
    draw.hideAll({ edit.dim, outline }, true)
    edit.toolbar.show()
    if edit.locked ~= nil then
      edit.overlays.raise(edit.locked)
    end
    edit.overlays.refresh()
    edit.catchClicks()
    return true
  end

  -- Opens the popup on name's anchor, where it already is when it is open, unless name has none or went out of sight
  -- meanwhile. at is where, as src/editmode/popups takes it.
  local function open(name, at)
    if not inSight(name) then
      pick.cancel()
      return
    end
    pick.name, pick.hover, pick.target, pick.editing = nil, nil, nil, name
    draw.hideAll({ edit.dim, outline, landing }, true)
    edit.overlays.raise(edit.overlays.byName[name])
    edit.toolbar.show()
    edit.overlays.refresh()
    pick.place()
    if pick.editing ~= nil then
      edit.popups.open(edit.menu, name, at)
      edit.catchClicks()
    end
  end
  pick.open = open

  -- Keeps the dashed outline over the picking element, or the popup and its measure as the anchor it is open on is.
  -- Ends either once its element is out of sight, and the popup once its anchor is gone.
  function pick.place()
    if subject() ~= nil and not inSight(subject()) then
      pick.cancel()
      return
    end
    if pick.name ~= nil then
      local r = edit.rectOf(pick.name)
      dashedAt(outline, r.x, r.y, r.w, r.h)
    end
    local name = pick.editing
    if name == nil then
      return
    end
    local anchor = saved.anchors()[name]
    if anchor == nil then
      pick.cancel()
      return
    end
    edit.menu.show(edit.label(name), edit.label(anchor.target), anchor)
    local element = edit.elements[name]
    local r = layout.rect(edit.resolved[name], layout.placedPart(element.bounds))
    local target, clear = edit.against[name] or edit.rectOf(anchor.target), edit.pixels(element.clear)
    pick.gauge =
      measure(gauge, edit.inPixels(r), edit.inPixels(target), anchor.side, clear, edit.pixels(anchor.gap), anchor.gap)
  end

  -- Has name pick another element to anchor to.
  local function start(name)
    pick.cancel()
    pick.name = name
    edit.toolbar.prompt("Click the element to anchor " .. edit.label(name) .. " to")
    draw.size(edit.dim, edit.w, edit.h)
    set(edit.dim, "hidden", false)
    pick.place()
    edit.toolbar.show()
    edit.overlays.refresh()
  end

  -- Saves name's anchor with the fields of changes in place of its own. One given the stack bars group as its target
  -- goes where they do from then on.
  local function save(name, changes)
    local anchor = { gap = 0, offset = 0 }
    for _, from in ipairs({ saved.anchors()[name] or {}, changes }) do
      for field, value in pairs(from) do
        anchor[field] = value
      end
    end
    if changes.target ~= nil then
      anchor.follow = changes.target == bardefs.GROUP
    end
    saved.setAnchor(name, anchor)
    edit.placeAll()
  end

  -- Takes a click on overlay o as the picking element's target, or says why that cannot anchor to it. One anchored
  -- already keeps its side and spacing there, and another has the popup open for its spot. Returns false with no pick
  -- under way.
  function pick.choose(o)
    local name = pick.name
    if name == nil then
      return false
    end
    local from, to = edit.label(name), edit.label(o.name)
    if not layout.canAnchor(saved.anchors(), name, o.name) then
      closeMenu()
      edit.toolbar.prompt(to .. (o.name == name and " cannot anchor to itself" or " is anchored to " .. from))
    elseif saved.anchors()[name] ~= nil then
      save(name, { target = o.name })
      open(name)
    else
      pick.target = o.name
      edit.menu.show(from, to, nil)
      edit.popups.open(edit.menu, name)
    end
    return true
  end

  -- Shows where spot, a { side, align } of the popup, would put its element, or hides it for nil.
  function pick.preview(spot)
    set(landing, "hidden", spot == nil)
    if spot ~= nil then
      local name = subject()
      local element, current = edit.elements[name], saved.anchors()[name]
      local anchor = { side = spot.side, align = spot.align, gap = current and current.gap or 0, offset = 0 }
      local onto = pick.target or element.onto
      local other = edit.elements[onto]
      local t = other and layout.rect(edit.resolved[onto], other.bounds)
      local b, placed = element.bounds, layout.placedPart(element.bounds)
      local x, y = layout.place(anchor, current and edit.against[name] or t, placed.w, placed.h)
      local at = { x = x - placed.x, y = y - placed.y }
      if other ~= nil then
        local across, down = edit.view.apart(element, other, spot.side, layout.rect(at, b), t)
        b = (across ~= 0 or down ~= 0) and element.around or b
        at.x, at.y = at.x + across, at.y + down
      end
      local r = layout.rect(at, b)
      local across, down = layout.inside(r, edit.w, edit.h)
      dashedAt(landing, r.x + across, r.y + down, r.w, r.h)
    end
  end

  -- Anchors the popup's element at spot, keeping its spacing.
  function pick.anchor(spot)
    local name = subject()
    save(name, { target = pick.target, side = spot.side, align = spot.align, offset = 0 })
    open(name)
  end

  -- Changes the gap or offset of the anchor the popup is open on. A field can report its number after the popup closed.
  function pick.change(field, value)
    if pick.editing ~= nil then
      save(pick.editing, { [field] = value })
    end
  end

  function pick.retarget()
    start(pick.editing)
  end

  -- Removes the anchor the popup is open on, leaving its element where it is and as wide.
  function pick.remove()
    local name = pick.editing
    widthlist.keep(saved, name)
    saved.setPosition(name, edit.resolved[name])
    saved.setAnchor(name, nil)
    pick.cancel()
    edit.refreshHud()
    edit.placeAll()
  end

  -- Notes the mouse reaching or leaving overlay o, which outlines it as a target.
  function pick.over(o, over)
    if pick.name == nil or pick.name == o.name then
      return
    end
    if over then
      pick.hover = o.name
    elseif pick.hover == o.name then
      pick.hover = nil
    end
    edit.overlays.refresh()
  end

  -- Runs overlay o's button, or a click on it: takes it as a pick's target, cancels its own pick or popup, opens its
  -- anchor, or starts a pick for one with none.
  function pick.press(o)
    if subject() == o.name then
      pick.cancel()
    elseif pick.choose(o) then
      return
    elseif saved.anchors()[o.name] ~= nil then
      pick.cancel()
      open(o.name)
    else
      start(o.name)
    end
  end

  -- Readies for a press on the element name: closes the popup when it is another's, and puts away the measure, which
  -- pick.place draws again once the element is let go.
  function pick.pressed(name)
    if pick.editing ~= name then
      pick.cancel()
    end
    set(gauge, "hidden", true)
  end

  return pick
end

return anchorpick
