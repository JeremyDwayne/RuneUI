-- Edit mode's anchor pick: pressing an element's Anchor button dims the HUD, a click on another element opens the
-- src/editmode/anchormenu diagram, and a click on a side there anchors the first to it. Pressing an anchored
-- element's button clears its anchor instead.
local bardefs = require("src/settings/bardefs")
local draw = require("src/ui/draw")
local layout = require("src/lib/layout")
local matchparent = require("src/editmode/matchparent")

local anchorpick = {}

local set = draw.set
local WHITE = draw.opaque(draw.COLOURS.highlight)

-- Draws a dashed box of w by h on canvas at x, y from the window's bottom center.
local function dashedAt(canvas, x, y, w, h)
  draw.place(canvas, x, y, 0.5, 1)
  draw.size(canvas, w, h)
  draw.dashedBox(canvas, w, h, 2, WHITE)
  set(canvas, "hidden", false)
end

-- edit is what src/editmode/editmode shares with its parts. Returns the pick: name is the element whose anchor is
-- being chosen, hover the one under the mouse and target the one the menu is open for, each nil without one.
function anchorpick.create(edit)
  local saved = edit.saved
  local pick = { name = nil, hover = nil, target = nil }
  -- Dashed outlines over the picking element, and where the hovered spot would put it.
  local outline = draw.new(ui.Canvas, edit.root)
  local landing = draw.new(ui.Canvas, edit.root)
  draw.hideAll({ outline, landing }, true)

  -- Keeps the dashed outline over the picking element.
  function pick.place()
    if pick.name ~= nil then
      local r = edit.rectOf(pick.name)
      dashedAt(outline, r.x, r.y, r.w, r.h)
    end
  end

  local function start(o)
    pick.name = o.name
    edit.toolbar.prompt("Click the element to anchor " .. edit.label(o.name) .. " to")
    draw.size(edit.dim, edit.w, edit.h)
    set(edit.dim, "hidden", false)
    pick.place()
    edit.toolbar.show()
    edit.overlays.refresh()
  end

  local function closeMenu()
    edit.menu.close()
    set(landing, "hidden", true)
    pick.target = nil
  end

  -- Ends the pick, returning whether one was under way.
  function pick.cancel()
    if pick.name == nil then
      return false
    end
    closeMenu()
    pick.name, pick.hover = nil, nil
    draw.hideAll({ edit.dim, outline }, true)
    edit.toolbar.show()
    edit.overlays.refresh()
    return true
  end

  -- Opens the menu for a click on overlay o, or says why the picking element cannot anchor to it. Returns false with
  -- no pick under way.
  function pick.choose(o)
    if pick.name == nil then
      return false
    end
    local from, to = edit.label(pick.name), edit.label(o.name)
    if layout.canAnchor(saved.anchors(), pick.name, o.name) then
      pick.target = o.name
      edit.menu.open("Anchor " .. from .. " to " .. to, to)
    else
      closeMenu()
      edit.toolbar.prompt(to .. (o.name == pick.name and " cannot anchor to itself" or " is anchored to " .. from))
    end
    return true
  end

  -- Shows where spot, a { side, align } of the menu, would put the picking element, or hides it for nil.
  function pick.preview(spot)
    set(landing, "hidden", spot == nil)
    if spot ~= nil then
      local b = edit.elements[pick.name].bounds
      local anchor = { side = spot.side, align = spot.align, gap = 0, offset = 0 }
      local x, y = layout.place(anchor, edit.rectOf(pick.target), b.w, b.h)
      dashedAt(landing, x, y, b.w, b.h)
    end
  end

  -- Anchors the picking element at spot, and ends the pick.
  function pick.anchor(spot)
    local anchor = { target = pick.target, side = spot.side, align = spot.align, gap = 0, offset = 0 }
    anchor.follow = pick.target == bardefs.GROUP
    saved.setAnchor(pick.name, anchor)
    pick.cancel()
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

  -- Runs overlay o's button: cancels its own pick, chooses it as another's target, clears its anchor, leaving it
  -- where it is, or starts a pick for it.
  function pick.press(o)
    if pick.name == o.name then
      pick.cancel()
    elseif pick.choose(o) then
      return
    elseif saved.anchors()[o.name] ~= nil then
      matchparent.keepWidth(saved, o.name, edit.elements)
      saved.setPosition(o.name, edit.resolved[o.name])
      saved.setAnchor(o.name, nil)
      edit.refreshHud()
      edit.placeAll()
    else
      start(o)
    end
  end

  function pick.destroy()
    outline:Destroy()
    landing:Destroy()
  end

  return pick
end

return anchorpick
