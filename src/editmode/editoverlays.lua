-- Edit mode's overlays: a tinted outline over each HUD element's shown bounds, with a header that names the element
-- and holds its Anchor button. An element too small for a header, a resource bar and the locked element use one
-- shared header above them, over every overlay, so no other element covers its button. The outlines go by the HUD's
-- scale, and the headers and handles keep their size.
local draw = require("src/ui/draw")
local matchparent = require("src/editmode/matchparent")
local paint = require("src/ui/paint")

local editoverlays = {}

local set = draw.set
local rect = draw.rect
local text = draw.text
local hitArea = draw.hitArea
local on = draw.on
local hideAll = draw.hideAll
local FONTS = draw.FONTS
local COLOURS = draw.COLOURS

-- Rough width of a small-font character, for sizing tags to their text.
local CHAR_W = 6
local TAG_H = 16
-- Elements shorter than this, or narrower than their header, show it above their outline.
local HEADER_INSIDE_H = 40
-- The side of the handle in the corner of an element that can be resized.
local HANDLE = 10
local FIT = "Match parent"
-- What an anchored element's button calls the side of its target it sits on.
local SIDES = { left = "left", right = "right", top = "above", bottom = "below" }
-- The down arrow on that button, saying it opens.
local ARROW_W, ARROW_H = 8, 4

-- A header on a layer of its own on parent, in pixels: a tag and an Anchor button, for fill to size.
local function header(parent)
  local layer = draw.new(ui.Layer, parent)
  draw.scale(layer, 1)
  local h = { layer = layer }
  h.tagBg = rect(layer, COLOURS.accent, 0, 0, 0, TAG_H)
  h.tag = text(layer, FONTS.small, ui.AlignMode.TOPLEFT, 5, 0, 200, TAG_H)
  set(h.tag, "rgb", COLOURS.accentText)
  set(h.tag, "isShadowed", false)
  h.button = hitArea(rect(layer, COLOURS.panel, 0, 0, 0, TAG_H))
  h.buttonText = text(layer, FONTS.small, ui.AlignMode.TOPLEFT, 0, 0, 200, TAG_H)
  h.arrow = draw.new(ui.Canvas, layer)
  draw.size(h.arrow, ARROW_W, ARROW_H)
  for i = 0, ARROW_H - 1 do
    paint.rect(h.arrow, i, i, ARROW_W - 2 * i, 1, draw.opaque(COLOURS.accentText))
  end
  return h
end

-- Fills a header button and colours its text to read on that fill: light on the dark panel, dark on a light one.
local function paintButton(bg, label, fill)
  local plain = fill == COLOURS.panel
  set(bg, "rgb", fill)
  set(label, "rgb", plain and COLOURS.text or COLOURS.accentText)
  set(label, "isShadowed", plain)
end

-- Shows overlay o's tag and button in header h, leaving more room after them.
local function fill(h, o, more)
  draw.size(h.layer, o.headerW + (more or 0), TAG_H)
  set(h.tag, "content", o.label)
  draw.size(h.tagBg, o.tagW, TAG_H)
  draw.pos(h.button, o.tagW, 0)
  draw.size(h.button, o.buttonW, TAG_H)
  draw.pos(h.buttonText, o.tagW + 6, 0)
  set(h.buttonText, "content", o.buttonLabel)
  draw.pos(h.arrow, o.headerW - ARROW_W - 6, (TAG_H - ARROW_H) // 2)
  set(h.arrow, "hidden", not o.opens)
  paintButton(h.button, h.buttonText, o.buttonFill)
end

-- Draws edge, a draw.outline 2 pixels wide, inside a box w by h on layer.
local function outlineInside(layer, edge, w, h)
  local line = draw.px(layer, edge.thickness)
  draw.placeOutline(edge, line, line, math.max(0, w - 2 * line), math.max(0, h - 2 * line))
end

-- The overlay of one element, hidden: its layer over grab, the clear hit area that takes its hover and its press, and
-- handle, one more in the corner of an element with a resize, built after grab so it takes the press.
local function build(hud, name, element)
  local o = { name = name, element = element }
  o.grab = hitArea(rect(hud, COLOURS.accent, 0, 0, 0, 0))
  set(o.grab, "alpha", 0)
  set(o.grab, "hidden", true)
  o.layer = draw.new(ui.Layer, hud)
  o.tint = rect(o.layer, COLOURS.accent, 0, 0, 0, 0)
  o.edge = draw.outline(o.layer, COLOURS.accent, 2)
  o.header = header(o.layer)
  draw.pos(o.header.layer, 2, 2)
  if element.resize ~= nil then
    local side = draw.px(hud, HANDLE)
    o.handleMark = rect(o.layer, COLOURS.highlight, 0, 0, side, side)
    o.handle = hitArea(rect(hud, COLOURS.accent, 0, 0, side, side))
    set(o.handle, "alpha", 0)
    set(o.handle, "hidden", true)
  end
  set(o.layer, "hidden", true)
  return o
end

-- Whether overlay o uses the shared header in place of its own.
local function floats(edit, o)
  return o.small or o == edit.locked
end

-- The shared header and the locked element's white outline, built after every overlay so none covers them. Returns
-- { owner, place(), destroy() }: owner is the overlay it shows over, the locked one or else the last one hovered.
local function sharedHeader(edit)
  local saved = edit.saved
  local shared = { owner = nil }
  local front = draw.new(ui.Layer, edit.hud)
  local frontEdge = draw.outline(front, COLOURS.highlight, 2)
  set(front, "hidden", true)
  local own = header(edit.hud)
  local layer = own.layer
  -- A resource bar's Match parent button, teal with a tick while on.
  local fitButton = hitArea(rect(layer, COLOURS.panel, 0, 0, 0, TAG_H))
  local fitText = text(layer, FONTS.small, ui.AlignMode.TOPLEFT, 0, 0, 200, TAG_H)
  set(fitText, "content", FIT)
  local fitTick = draw.new(ui.Canvas, layer)
  draw.size(fitTick, 12, 10)
  paint.tick(fitTick, COLOURS.accentText)
  set(layer, "hidden", true)

  -- Shows Match parent at x, on or off, or hides it when match is nil. Returns its width.
  local function placeFit(match, x)
    hideAll({ fitButton, fitText }, match == nil)
    set(fitTick, "hidden", not match)
    if match == nil then
      return 0
    end
    local w = #FIT * CHAR_W + (match and 28 or 12)
    draw.pos(fitButton, x, 0)
    draw.size(fitButton, w, TAG_H)
    paintButton(fitButton, fitText, match and COLOURS.accent or COLOURS.panel)
    draw.pos(fitTick, x + 6, (TAG_H - 10) // 2)
    draw.pos(fitText, x + (match and 22 or 6), 0)
    return w
  end

  -- Shows the header above its owner, unless that has its own, and the outline over a locked one, unless that is
  -- picking, which draws a dashed outline instead.
  function shared.place()
    local o = shared.owner
    local shown = o ~= nil and floats(edit, o) and o.at ~= nil
    set(layer, "hidden", not shown)
    set(front, "hidden", not shown or o ~= edit.locked or edit.pick.name == o.name)
    if not shown then
      return
    end
    local b = o.element.bounds
    draw.place(front, o.at.x + b.x, o.at.y + b.y, o.at.anchorX, o.at.anchorY)
    draw.size(front, b.w, b.h)
    outlineInside(front, frontEdge, b.w, b.h)
    local x, y = edit.pixels(o.at.x + b.x), edit.pixels(o.at.y + b.y)
    draw.place(layer, x, y - TAG_H - 2, o.at.anchorX, o.at.anchorY)
    local match = nil
    if edit.pick.name == nil then
      match = matchparent.on(saved, o.name)
    end
    fill(own, o, placeFit(match, o.headerW))
  end

  on(own.button, "ONCLICK", function(_, x)
    draw.pressAt(own.button, x)
    edit.pick.press(shared.owner)
  end)
  on(fitButton, "ONCLICK", function()
    matchparent.flip(saved, shared.owner.name, edit.elements)
    edit.refreshHud()
    edit.placeAll()
  end)

  return shared
end

-- Overlays for the elements in names, in stacking order, kept in byName with the names built in names. edit is what
-- src/editmode/editmode shares with its parts. src/editmode/editdrag gives each its hold, and its sizer when it has a
-- handle.
function editoverlays.create(edit, names)
  local saved = edit.saved
  local overlays = { byName = {}, names = {} }
  for _, name in ipairs(names) do
    if edit.elements[name] ~= nil then
      overlays.byName[name] = build(edit.hud, name, edit.elements[name])
      overlays.names[#overlays.names + 1] = name
    end
  end
  local shared = sharedHeader(edit)

  -- Places o over its element at position, sized to the element's shown bounds.
  function overlays.place(o, position)
    local b = o.element.bounds
    local x, y = position.x + b.x, position.y + b.y
    o.at = position
    local tooSmall = b.h < edit.px(HEADER_INSIDE_H) or b.w < edit.px(o.headerW + 4)
    o.small = tooSmall or matchparent.bars(saved, o.name) ~= nil
    draw.place(o.layer, x, y, position.anchorX, position.anchorY)
    draw.size(o.layer, b.w, b.h)
    draw.size(o.tint, b.w, b.h)
    o.hold.rest(x, y, b.w, b.h, position.anchorX, position.anchorY)
    outlineInside(o.layer, o.edge, b.w, b.h)
    if o.handle ~= nil then
      local side, inset = edit.px(HANDLE), edit.px(HANDLE + 2)
      draw.pos(o.handleMark, b.w - inset, b.h - inset)
      o.sizer.rest(x + b.w - inset, y + b.h - inset, side, side, position.anchorX, position.anchorY)
    end
    set(o.header.layer, "hidden", floats(edit, o))
    if o == shared.owner then
      shared.place()
    end
  end

  -- What o's button reads and its fill: Picking, the target, side and spacing of the anchor it holds, or Anchor.
  local function buttonOf(o, anchor)
    if edit.pick.name == o.name then
      return "Picking", COLOURS.highlight
    elseif anchor ~= nil then
      return edit.label(anchor.target) .. ", " .. SIDES[anchor.side] .. ", " .. anchor.gap, COLOURS.chip
    end
    return "Anchor", COLOURS.panel
  end

  -- Draws every overlay and its header as things stand: teal, white and dashed while picking, or white while locked,
  -- open in the anchor popup, hovered as the pick's target, or on the overlap panel's row under the mouse.
  function overlays.refresh()
    local anchors = saved.anchors()
    for name, o in pairs(overlays.byName) do
      local picking = edit.pick.name == name
      local white = o == edit.locked or name == edit.pick.editing
      white = white or name == edit.pick.hover or name == edit.panel.hover
      set(o.tint, "rgb", (picking or white) and COLOURS.highlight or COLOURS.accent)
      set(o.tint, "alpha", picking and 0.08 or white and 0.14 or 0.15)
      hideAll(o.edge, picking)
      for _, side in ipairs(o.edge) do
        set(side, "rgb", white and COLOURS.highlight or COLOURS.accent)
      end
      o.label = edit.label(name) .. (o == edit.locked and " locked" or "")
      o.tagW = #o.label * CHAR_W + 10
      o.buttonLabel, o.buttonFill = buttonOf(o, anchors[name])
      o.opens = anchors[name] ~= nil and not picking
      o.buttonW = #o.buttonLabel * CHAR_W + (o.opens and ARROW_W + 18 or 12)
      o.headerW = o.tagW + o.buttonW
      fill(o.header, o)
      draw.size(o.header.tag, o.tagW - 5, TAG_H)
      if edit.resolved[name] ~= nil then
        overlays.place(o, edit.resolved[name])
      end
    end
  end

  -- Shows o, or hides it with its hit areas and the shared header over it.
  function overlays.show(o, shown)
    set(o.layer, "hidden", not shown)
    set(o.grab, "hidden", not shown)
    if o.handle ~= nil then
      set(o.handle, "hidden", not shown)
    end
    if not shown and shared.owner == o then
      shared.owner = nil
      shared.place()
    end
  end

  -- The box name's element shows in, with the header above it when that floats, from the window's bottom center.
  function overlays.box(name)
    local r, o = edit.rectOf(name), overlays.byName[name]
    if not floats(edit, o) then
      return r
    end
    local up = edit.px(TAG_H + 2)
    return { x = r.x, y = r.y - up, w = math.max(r.w, edit.px(o.headerW)), h = r.h + up }
  end

  -- Gives o the shared header, which the next refresh shows.
  function overlays.raise(o)
    shared.owner = o
  end

  for _, o in pairs(overlays.byName) do
    on(o.grab, "ONMOUSEOVER", function()
      if shared.owner ~= o and edit.locked == nil and edit.pick.editing == nil then
        shared.owner = o
        shared.place()
      end
      edit.pick.over(o, true)
    end)
    on(o.grab, "ONMOUSELEAVE", function()
      edit.pick.over(o, false)
    end)
    on(o.header.button, "ONCLICK", function(_, x)
      draw.pressAt(o.header.button, x)
      edit.pick.press(o)
    end)
  end

  return overlays
end

return editoverlays
