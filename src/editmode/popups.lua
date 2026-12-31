-- Where edit mode's popups sit: beside the click that opened them, clear of every part of the HUD, the toolbar and each
-- other. A popup is { layer, w, h, covers }, its size as it last drew, and whether it may cover parts it does not work
-- on.
local draw = require("src/ui/draw")
local edittoolbar = require("src/editmode/edittoolbar")
local layout = require("src/lib/layout")

local popups = {}

-- edit is what src/editmode/editmode shares with its parts. Returns { open, settle, close, box }.
function popups.create(edit)
  -- The open popups in the order opened, each { popup, name, x, y, w, h }: the part it works on, where it sits and its
  -- size there.
  local open = {}
  local self = {}

  -- popup's size in the HUD's units, which everything here but where it is put is in.
  local function sizeOf(popup)
    return edit.px(popup.w), edit.px(popup.h)
  end

  local function find(popup)
    for i, entry in ipairs(open) do
      if entry.popup == popup then
        return i, entry
      end
    end
  end

  -- What entry's popup has to stay clear of, all of it first, then less while there is no room: every part in use,
  -- then only its own and the one that is anchored to, then nothing but the toolbar and the other popups.
  local function avoids(entry)
    local own = edit.overlays.box(entry.name)
    local fixed = {}
    local bar = edittoolbar.BOX
    fixed[1] = { x = edit.px(bar.x), y = edit.px(bar.y) - edit.h, w = edit.px(bar.w), h = edit.px(bar.h) }
    for _, other in ipairs(open) do
      if other ~= entry then
        local w, h = sizeOf(other.popup)
        fixed[#fixed + 1] = { x = other.x, y = other.y, w = w, h = h }
      end
    end
    local every = { own, table.unpack(fixed) }
    for name, o in pairs(edit.overlays.byName) do
      if o.element.inUse ~= false and edit.resolved[name] ~= nil then
        every[#every + 1] = edit.rectOf(name)
      end
    end
    local anchor = edit.saved.anchors()[entry.name]
    local pair = { own, table.unpack(fixed) }
    if anchor ~= nil and edit.resolved[anchor.target] ~= nil and edit.elements[anchor.target] ~= nil then
      pair[#pair + 1] = edit.rectOf(anchor.target)
    end
    return entry.popup.covers and { pair, fixed } or { every, pair, fixed }
  end

  -- Puts entry's popup as near to at, a point from the window's bottom center, as it goes.
  local function place(entry, at)
    local w, h = sizeOf(entry.popup)
    local area = { x = -edit.w // 2, y = -edit.h, w = edit.w, h = edit.h }
    local x, y = nil, nil
    for _, avoid in ipairs(avoids(entry)) do
      if x == nil then
        x, y = layout.beside(at, w, h, avoid, area)
      end
    end
    entry.x, entry.y, entry.w, entry.h = x or area.x, y or area.y, w, h
    draw.place(entry.popup.layer, edit.pixels(entry.x), edit.pixels(entry.y), 0.5, 1)
    edit.tour.follow()
  end

  -- Puts popup, which works on the part called name, beside at, a point from the window's bottom center, or the cursor
  -- for nil, or leaves it where it is when it is open already.
  function self.open(popup, name, at)
    local _, entry = find(popup)
    if entry ~= nil then
      entry.name = name
      self.settle()
      return
    end
    entry = { popup = popup, name = name, x = 0, y = 0 }
    local mx, my = draw.cursor()
    if at == nil and mx ~= nil then
      at = { x = edit.px(mx) - edit.w // 2, y = edit.px(my) - edit.h }
    end
    local own = edit.overlays.box(name)
    open[#open + 1] = entry
    place(entry, at or { x = own.x + own.w // 2, y = own.y + own.h // 2 })
  end

  -- Whether entry's popup covers its part or reaches past the window by more than rounding does, or covers anything
  -- else in having grown since the last call.
  local function misplaced(entry)
    local x, y, w, h = entry.x, entry.y, sizeOf(entry.popup)
    if x < -edit.w // 2 or y < -edit.h or x + w > edit.w // 2 + 1 or y + h > 1 then
      return true
    end
    local grown = w > entry.w or h > entry.h
    entry.w, entry.h = w, h
    for _, r in ipairs(grown and avoids(entry)[1] or { edit.overlays.box(entry.name) }) do
      if layout.touches(x, y, w, h, r, 0) then
        return true
      end
    end
    return false
  end

  -- Moves each misplaced popup no further than it needs to go.
  function self.settle()
    for _, entry in ipairs(open) do
      if misplaced(entry) then
        local w, h = sizeOf(entry.popup)
        place(entry, { x = entry.x + w // 2, y = entry.y + h // 2 })
      end
    end
  end

  -- Where popup is, a rect from the window's bottom center, or nil while it is closed.
  function self.box(popup)
    local _, entry = find(popup)
    return entry
  end

  function self.close(popup)
    local i = find(popup)
    if i ~= nil then
      table.remove(open, i)
    end
  end

  return self
end

return popups
