-- Edit mode: moves, anchors and resizes each HUD element from an outline over it. This module lists the elements,
-- locks onto one and places them all, and wires its parts: src/editmode/editoverlays the outlines,
-- src/editmode/editdrag their drags, src/editmode/anchorpick their anchors, src/editmode/overlappanel the list of
-- overlapping displays, src/editmode/stackpanel the stack bars, src/editmode/popups where those three open, and
-- src/editmode/edittoolbar the toolbar.
local anchormenu = require("src/editmode/anchormenu")
local anchorpick = require("src/editmode/anchorpick")
local bardefs = require("src/settings/bardefs")
local buffrows = require("src/data/buffrows")
local draw = require("src/ui/draw")
local editdrag = require("src/editmode/editdrag")
local editoverlays = require("src/editmode/editoverlays")
local edittoolbar = require("src/editmode/edittoolbar")
local layout = require("src/lib/layout")
local overlappanel = require("src/editmode/overlappanel")
local paint = require("src/ui/paint")
local popups = require("src/editmode/popups")
local showrules = require("src/track/showrules")
local stackpanel = require("src/editmode/stackpanel")
local util = require("src/lib/util")

local editmode = {}

local set = draw.set
local COLOURS = draw.COLOURS

-- HUD elements in stacking order, later ones on top, with the cooldown bars in use between BELOW and ABOVE and the
-- added buff rows last. A cooldown bar or an added buff row takes its label from deps.label.
local BELOW = {
  { name = "player", label = "Player" },
  { name = "target", label = "Target" },
  { name = "boss", label = "Boss" },
  { name = "combatMode", label = "Combat mode" },
}
for _, def in ipairs(bardefs.BARS) do
  if def.name == bardefs.STACKS[1] then
    BELOW[#BELOW + 1] = { name = bardefs.GROUP, label = "Stack bars" }
  end
  BELOW[#BELOW + 1] = { name = def.name, label = def.label }
end
local ABOVE = { table.unpack(buffrows) }
for _, entry in ipairs({
  { name = "party", label = "Party" },
  { name = "meter", label = "Damage meter" },
  { name = "ammoIcon", label = "Ammo icon" },
  { name = "ammoText", label = "Ammo text" },
  { name = "sidebar", label = "Group sidebar" },
}) do
  ABOVE[#ABOVE + 1] = entry
end
local LABELS = {}
for _, list in ipairs({ BELOW, ABOVE }) do
  for _, entry in ipairs(list) do
    LABELS[entry.name] = entry.label
  end
end

-- The grid that src/editmode/editdrag snaps to, with brighter lines every GRID_MAJOR and a teal line up the window's
-- center. Canvas colours are 0xRRGGBBAA.
local GRID = editdrag.GRID
local GRID_MAJOR = 64
local GRID_RGBA = 0xFFFFFF12
local GRID_MAJOR_RGBA = 0xFFFFFF24
local GRID_CENTER_RGBA = (COLOURS.accent << 8) | 0x73

local function drawGrid(grid, w, h)
  draw.size(grid, w, h)
  grid:Clear()
  local cx, line = w // 2, draw.px(grid, 1)
  for dx = GRID, cx, GRID do
    local rgba = dx % GRID_MAJOR == 0 and GRID_MAJOR_RGBA or GRID_RGBA
    paint.rect(grid, cx - dx, 0, line, h, rgba)
    paint.rect(grid, cx + dx, 0, line, h, rgba)
  end
  for dy = GRID, h, GRID do
    paint.rect(grid, 0, h - dy, w, line, dy % GRID_MAJOR == 0 and GRID_MAJOR_RGBA or GRID_RGBA)
  end
  paint.rect(grid, cx, 0, line, h, GRID_CENTER_RGBA)
end

-- The names of the elements edit mode may outline, in stacking order.
local function elementNames(saved)
  local names = {}
  local function add(name)
    names[#names + 1] = name
  end
  for _, entry in ipairs(BELOW) do
    add(entry.name)
  end
  for _, name in ipairs(saved.cooldownBarNames()) do
    add(name)
  end
  for _, entry in ipairs(ABOVE) do
    add(entry.name)
  end
  for _, name in ipairs(saved.addedBuffRowNames()) do
    add(name)
  end
  return names
end

-- Whether name is the stack bars group or one of its bars out of it.
local function isStack(name)
  return name == bardefs.GROUP or util.indexOf(bardefs.STACKS, name) ~= nil
end

-- deps: { saved = src/settings/settings, elements = src/elements/view elements by name, view = src/elements/view,
-- label = function returning a cooldown bar's or an added buff row's title by element name, reset = function asking to
-- reset positions, done = function run by the toolbar's Done, changed = function run as edit mode opens or closes,
-- typed = as src/editmode/editdrag takes it, style = the combat style in hand, barAway = src/hud/combathud's barAway,
-- refresh = function redrawing the HUD }. src/options/options builds edit mode as it opens, since every plugin shares
-- the plugin layer's dynamic ids, and leaving destroys it.
function editmode.create(root, deps)
  local saved = deps.saved
  local elements = deps.elements
  local mode = {}
  local stackPanel = nil

  -- What the parts share. Each part joins it as it is built below, which is how one calls another: hud, the layer at
  -- the HUD's scale for what lies over its elements, while the toolbar and the popups keep the game's size on root, the
  -- window's size in the HUD's units, w by h, every element's position resolved through its anchor, the rect each
  -- anchored one was placed against, by name, and the overlay a Shift click locked onto.
  local edit = {
    root = root,
    hud = draw.span(root),
    saved = saved,
    elements = elements,
    view = deps.view,
    refreshHud = deps.refresh,
    w = 0,
    h = 0,
    resolved = saved.positions(),
    against = {},
    locked = nil,
  }
  local scale = saved.hudScale() / 100
  draw.scale(edit.hud, scale)

  -- count pixels in the HUD's units, and units of the HUD's in pixels.
  function edit.px(count)
    return draw.px(edit.hud, count)
  end
  function edit.pixels(units)
    return draw.pixels(edit.hud, units)
  end

  -- What an element is called.
  function edit.label(name)
    if name == bardefs.GROUP then
      local style = saved.stacksPerStyle() and showrules.STYLE_LABELS[saved.stackStyle()]
      return (style and style .. " bars" or LABELS[name]) .. (elements[name].empty and ", empty" or "")
    end
    return LABELS[name] or deps.label(name) or name
  end

  -- The box name's element shows in, from the window's bottom center.
  function edit.rectOf(name)
    return layout.rect(edit.resolved[name], elements[name].bounds)
  end

  -- Reads the window's size, drawing the grid again when it changed.
  function edit.fitWindow()
    local w, h = draw.window(edit.hud)
    w, h = w or 0, h or 0
    if w ~= edit.w or h ~= edit.h then
      edit.w, edit.h = w, h
      drawGrid(edit.grid, w, h)
    end
  end

  -- Opens the stack bars panel for overlay o, built the first time. The overlap panel closes for it.
  local function openStackPanel(o)
    edit.panel.close()
    stackPanel = stackPanel
      or stackpanel.create(root, {
        saved = saved,
        style = deps.style,
        away = deps.barAway,
        changed = function()
          deps.refresh()
          mode.placeAll()
        end,
      })
    stackPanel.open()
    edit.popups.open(stackPanel, o.name)
  end

  -- Has a click on empty space unlock the locked element and close the anchor popup, while there is either.
  function edit.catchClicks()
    local wanted = edit.locked ~= nil or edit.pick.editing ~= nil
    if wanted then
      draw.size(edit.blank, edit.w, edit.h)
    end
    set(edit.blank, "hidden", not wanted)
  end

  -- Locks onto overlay o, or unlocks with nil. Its header stays over it until it is unlocked. The stack bars group, or
  -- a bar out of it, opens the stack bars panel.
  function edit.lock(o)
    edit.locked = o
    edit.catchClicks()
    if o ~= nil then
      edit.overlays.raise(o)
      edit.overlays.refresh()
    end
    if o ~= nil and isStack(o.name) then
      openStackPanel(o)
    elseif stackPanel ~= nil then
      edit.popups.close(stackPanel)
      stackPanel.close()
    end
    edit.overlays.refresh()
  end

  -- Opens the overlap panel for name, in place of the stack bars panel.
  function edit.listOverlaps(name)
    if stackPanel ~= nil and stackPanel.isOpen() then
      edit.lock(nil)
    end
    edit.panel.open(name)
  end

  -- The overlay to pick the element called name by: its own, or for a stack bar that is not out on its own its group's.
  -- Nil while that is not in use.
  local function pickedBy(name)
    local byName = edit.overlays.byName
    local own, group = byName[name], byName[bardefs.GROUP]
    if own ~= nil and own.element.inUse ~= false then
      return own
    end
    return isStack(name) and group.element.inUse ~= false and group or nil
  end

  -- Shows the overlay of each element in use that the overlap panel does not hide. One dragged as its overlay hides
  -- goes back. The lock of one gone out of use, such as a stack bar after a weapon swap, passes to its group.
  local function showOverlays()
    for name, o in pairs(edit.overlays.byName) do
      local gone = o.element.inUse == false
      edit.overlays.show(o, not gone and not edit.panel.hidden[name])
      if gone and edit.locked == o then
        edit.lock(pickedBy(name))
      end
    end
  end

  -- Places every element and its overlay from the saved positions and anchors, keeping a drag under way at the
  -- cursor. main.lua calls it on a tick where a cooldown row's bounds changed.
  function mode.placeAll()
    -- What is held is put back as edit mode is built again, for one, once a bar is gone.
    if mode.stale() then
      return
    end
    edit.fitWindow()
    showOverlays()
    edit.resolved, edit.against = deps.view.arrange(elements, saved.positions(), saved.anchors(), saved.homes())
    edit.overlays.refresh()
    edit.drag.refollow()
    edit.pick.place()
    edit.panel.outline()
    if stackPanel ~= nil then
      stackPanel.show()
    end
    edit.popups.settle()
  end
  edit.placeAll = mode.placeAll

  -- Leaves edit mode, which puts back a drag under way and destroys everything built here.
  local function leave()
    edit.pick.cancel()
    mode.destroy()
    deps.changed()
  end

  -- What sits under the overlays, then the parts from the bottom up, as what is built later draws on top: the grid,
  -- the outlines of hidden displays, a clear hit area over the window for edit.catchClicks, and the shade over the HUD
  -- while picking.
  edit.popups = popups.create(edit)
  edit.grid = draw.new(ui.Canvas, edit.hud)
  edit.panel = overlappanel.create(edit)
  edit.blank = draw.hitArea(draw.rect(edit.hud, COLOURS.accent, 0, 0, 0, 0))
  set(edit.blank, "alpha", 0)
  set(edit.blank, "hidden", true)
  draw.on(edit.blank, "ONCLICK", function()
    edit.pick.cancel()
    edit.lock(nil)
  end)
  edit.dim = draw.hitArea(draw.rect(edit.hud, COLOURS.border, 0, 0, 0, 0))
  set(edit.dim, "alpha", 0.5)
  set(edit.dim, "hidden", true)
  edit.overlays = editoverlays.create(edit, elementNames(saved))
  edit.pick = anchorpick.create(edit)
  edit.drag = editdrag.create(edit, deps.typed)
  edit.toolbar = edittoolbar.create(edit, deps.reset, function()
    leave()
    deps.done()
  end)
  edit.menu = anchormenu.create(root, {
    hover = edit.pick.preview,
    choose = edit.pick.anchor,
    change = edit.pick.change,
    retarget = edit.pick.retarget,
    remove = edit.pick.remove,
    close = edit.pick.cancel,
  })

  local editing = true

  -- Shows edit mode, once built, with the element called name picked when it is given and in use.
  function mode.open(name)
    mode.placeAll()
    edit.toolbar.show()
    deps.changed()
    local o = editing and pickedBy(name)
    if o then
      edit.lock(o)
    end
  end

  function mode.editing()
    return editing
  end

  -- The combat style whose stack bars show, while the stack bars panel is open.
  function mode.stackStyle()
    return stackPanel ~= nil and stackPanel.style() or nil
  end

  -- Whether the bars and buff rows in use are no longer the ones outlined, or the HUD's scale is another, so edit mode
  -- has to be built again.
  function mode.stale()
    if saved.hudScale() / 100 ~= scale then
      return true
    end
    local built = edit.overlays.byName
    for name, o in pairs(built) do
      if elements[name] ~= o.element then
        return true
      end
    end
    for _, name in ipairs(elementNames(saved)) do
      if elements[name] ~= nil and built[name] == nil then
        return true
      end
    end
    return false
  end

  -- Esc, with nothing held, cancels a pick or closes the anchor popup, or closes the overlap panel, or unlocks a locked
  -- element, or else leaves edit mode.
  function mode.escape()
    if edit.pick.cancel() or edit.panel.close() then
      return
    elseif edit.locked ~= nil then
      edit.lock(nil)
    else
      leave()
    end
  end

  -- Destroys every component edit mode built, once, with the handlers of its parts. Leaving edit mode runs it.
  function mode.destroy()
    if not editing then
      return
    end
    editing = false
    for _, part in ipairs({ edit.drag, edit.panel, edit.toolbar, edit.menu, stackPanel }) do
      part.destroy()
    end
    draw.destroy(edit.hud)
    stackPanel = nil
  end

  return mode
end

return editmode
