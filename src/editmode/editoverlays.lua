-- Edit mode's overlays: a tinted outline over each HUD element's box, with a header that names the element
-- and holds its Anchor button. The element under the mouse, or the locked one, has a shared header instead, over every
-- overlay so no other element covers it, with a Width button too. That one sits above an element too small for a header
-- and above the locked one. The outlines go by the HUD's scale, and the headers and handles keep their size.
local draw = require("src/ui/draw")
local layout = require("src/lib/layout")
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
-- How far inside its element's outline a header sits.
local INSET = 2
-- What an anchored element's button calls the side of its target it sits on.
local SIDES = { left = "left", right = "right", top = "above", bottom = "below" }
-- The down arrow on a button that opens something.
local ARROW_W, ARROW_H = 8, 4

-- The colour text and arrows take on a button's fill: light on the dark panel, dark on a light one.
local function inkOn(fill)
  return fill == COLOURS.panel and COLOURS.text or COLOURS.accentText
end

-- Puts a down arrow for a button of fill on canvas.
local function paintArrow(canvas, fill)
  canvas:Clear()
  draw.size(canvas, ARROW_W, ARROW_H)
  for i = 0, ARROW_H - 1 do
    paint.rect(canvas, i, i, ARROW_W - 2 * i, 1, draw.opaque(inkOn(fill)))
  end
end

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
  paintArrow(h.arrow, COLOURS.chip)
  return h
end

-- Fills a header button and colours its text to read on that fill.
local function paintButton(bg, label, fill)
  set(bg, "rgb", fill)
  set(label, "rgb", inkOn(fill))
  set(label, "isShadowed", fill == COLOURS.panel)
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
  draw.pos(o.header.layer, INSET, INSET)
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

-- Whether the shared header goes above overlay o, not inside it as o's own does.
local function above(edit, o)
  return o.small or o == edit.locked
end

-- The shared header and the locked element's white outline, built after every overlay so none covers them. Returns
-- { owner, w, place(), take(o), covers(o) }: owner is the overlay that has it, the locked one or else the last one
-- hovered, w its width there, place shows it there, take gives it to overlay o, or to none for nil, and covers says
-- whether o goes without its own.
local function sharedHeader(edit)
  local shared = { owner = nil, w = 0 }
  local front = draw.new(ui.Layer, edit.hud)
  local frontEdge = draw.outline(front, COLOURS.highlight, 2)
  set(front, "hidden", true)
  local own = header(edit.hud)
  local layer = own.layer
  -- The Width button, teal while the element's width follows another's, its box on edit.root, and its last fill.
  local button = hitArea(rect(layer, COLOURS.panel, 0, 0, 0, TAG_H))
  local label = text(layer, FONTS.small, ui.AlignMode.TOPLEFT, 0, 0, 200, TAG_H)
  local arrow = draw.new(ui.Canvas, layer)
  local at, filled = { x = 0, y = 0, w = 0, h = TAG_H }, nil
  set(layer, "hidden", true)

  -- Shows the Width button of o after its other one, or hides it while one is picked to anchor to. Returns its width.
  local function placeWidth(o)
    local words, follows
    if edit.pick.name == nil then
      words, follows = edit.widths.text(o.name)
    end
    hideAll({ button, label, arrow }, words == nil)
    if words == nil then
      return 0
    end
    local face, w = follows and COLOURS.accent or COLOURS.panel, #words * CHAR_W + ARROW_W + 18
    set(label, "content", words)
    draw.pos(button, o.headerW, 0)
    draw.size(button, w, TAG_H)
    draw.pos(label, o.headerW + 6, 0)
    draw.pos(arrow, o.headerW + w - ARROW_W - 6, (TAG_H - ARROW_H) // 2)
    if face ~= filled then
      filled = face
      paintButton(button, label, face)
      paintArrow(arrow, face)
    end
    return w
  end

  -- Shows the header at its owner, and the outline over a locked one, unless that is picking, which draws a dashed
  -- outline instead.
  function shared.place()
    local o = shared.owner
    local shown = o ~= nil and o.at ~= nil
    set(layer, "hidden", not shown)
    set(front, "hidden", not shown or o ~= edit.locked or edit.pick.name == o.name)
    if not shown then
      return
    end
    local b = layout.boxOf(o.element)
    draw.place(front, o.at.x + b.x, o.at.y + b.y, o.at.anchorX, o.at.anchorY)
    draw.size(front, b.w, b.h)
    outlineInside(front, frontEdge, b.w, b.h)
    local x, y = edit.pixels(o.at.x + b.x), edit.pixels(o.at.y + b.y)
    if above(edit, o) then
      y = y - TAG_H - 2
    else
      x, y = x + INSET, y + INSET
    end
    draw.place(layer, x, y, o.at.anchorX, o.at.anchorY)
    at.w = placeWidth(o)
    fill(own, o, at.w)
    shared.w = o.headerW + at.w
    at.x = math.floor(o.at.anchorX * edit.pixels(edit.w)) + x + o.headerW
    at.y = math.floor(o.at.anchorY * edit.pixels(edit.h)) + y
  end

  function shared.covers(o)
    return o.small or o == shared.owner
  end

  function shared.take(o)
    local last = shared.owner
    shared.owner = o
    for _, each in pairs({ last, o }) do
      set(each.header.layer, "hidden", shared.covers(each))
    end
    shared.place()
    edit.tour.follow()
  end

  on(own.button, "ONCLICK", function(_, x)
    draw.pressAt(own.button, x)
    edit.pick.press(shared.owner)
  end)
  on(button, "ONCLICK", function()
    edit.widths.open(shared.owner.name, at)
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

  -- Places o over its element at position, sized to the element's box.
  function overlays.place(o, position)
    local b = layout.boxOf(o.element)
    local x, y = position.x + b.x, position.y + b.y
    o.at = position
    o.small = b.h < edit.px(HEADER_INSIDE_H) or b.w < edit.px(o.headerW + 2 * INSET)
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
    set(o.header.layer, "hidden", shared.covers(o))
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
    edit.tour.follow()
  end

  -- Shows o, or hides it with its hit areas and the shared header over it.
  function overlays.show(o, shown)
    set(o.layer, "hidden", not shown)
    set(o.grab, "hidden", not shown)
    if o.handle ~= nil then
      set(o.handle, "hidden", not shown)
    end
    if not shown and shared.owner == o then
      shared.take(nil)
    end
  end

  -- The box name's element shows in, with the header above it when there is one, from the window's bottom center.
  function overlays.box(name)
    local r, o = edit.rectOf(name), overlays.byName[name]
    local up = above(edit, o) and edit.px(TAG_H + 2) or 0
    local w = edit.px(o == shared.owner and shared.w or o.headerW)
    return { x = r.x, y = r.y - up, w = math.max(r.w, w), h = r.h + up }
  end

  -- Gives o the shared header, which the next refresh shows.
  function overlays.raise(o)
    shared.owner = o
  end

  for _, o in pairs(overlays.byName) do
    on(o.grab, "ONMOUSEOVER", function()
      if shared.owner ~= o and edit.locked == nil and edit.pick.editing == nil then
        shared.take(o)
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
