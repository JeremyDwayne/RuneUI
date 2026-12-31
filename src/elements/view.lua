-- The HUD's elements and what is done to all of them: made to match a saved list, placed, hidden, faded and given a
-- look. An element is { layer, bounds, setLook(look) } and what draws it, usually update(model). bounds is the box
-- its shown parts take up, { x, y, w, h } from its origin in the layer, or from the layer's corner with none, and
-- setLook takes a src/settings/style look and returns whether the bounds changed. One that can follow another's width
-- has fit(w), as src/elements/widthfit takes it. One with parts beside its layer has placed(at) too, run as view.place
-- places that, and areas, the hit areas among them.
local ammoicon = require("src/elements/ammoicon")
local ammotext = require("src/elements/ammotext")
local bardefs = require("src/settings/bardefs")
local bossframe = require("src/elements/bossframe")
local buffrow = require("src/elements/buffrow")
local castbar = require("src/elements/castbar")
local cooldownbar = require("src/elements/cooldownbar")
local draw = require("src/ui/draw")
local globalbar = require("src/elements/globalbar")
local layout = require("src/lib/layout")
local meter = require("src/elements/meter")
local modesymbols = require("src/elements/modesymbols")
local outerborders = require("src/elements/outerborders")
local partyframe = require("src/elements/partyframe")
local resourcebar = require("src/elements/resourcebar")
local stackbar = require("src/elements/stackbar")
local stackgroup = require("src/elements/stackgroup")
local tooltip = require("src/ui/tooltip")
local unitframe = require("src/elements/unitframe")
local util = require("src/lib/util")
local widthfit = require("src/elements/widthfit")

local view = {}

view.tooltip = tooltip.create
view.playerFrame = unitframe.player
view.targetFrame = unitframe.target
view.bossFrame = bossframe.create
view.cooldownBar = cooldownbar.create
view.buffRow = buffrow.create
view.partyGrid = partyframe.create
view.meter = meter.create
view.ammoIcon = ammoicon.create
view.ammoText = ammotext.create
view.combatMode = modesymbols.create
view.stackGroup = stackgroup.create
view.BUFF_ROWS = buffrow.ROWS
view.bordersChanged = outerborders.changed
view.apart = outerborders.apart
view.drawBorders = outerborders.draw

local RESOURCE_BARS = {
  global = globalbar.create,
  fill = resourcebar.create,
  stacks = stackbar.create,
  cast = castbar.create,
}

-- The src/settings/bardefs resource bar called name on root: a src/elements/barshell, with show(model) to draw it.
function view.resourceBar(root, name)
  return RESOURCE_BARS[bardefs.BY_NAME[name].kind](root, name)
end

-- Every resource bar on root, by name.
function view.resourceBars(root)
  local bars = {}
  for _, def in ipairs(bardefs.BARS) do
    bars[def.name] = view.resourceBar(root, def.name)
  end
  return bars
end

-- The components a cooldown tile takes with its count, name, bar and outlined text, and those kept free for what the
-- game and other plugins build next.
local TILE_PARTS = 38
local SPARE = 200

-- Whether root has room for more cooldown tiles, with some to spare. See draw.room.
function view.roomFor(root, tiles)
  return draw.room(root, tiles * TILE_PARTS + SPARE)
end

local NO_ORIGIN = { x = 0, y = 0 }

-- Places an element by its origin, the point inside its layer its bounds are measured from, when it has one.
-- at: { x, y, anchorX, anchorY }, with anchors as fractions of the game window.
function view.place(element, at)
  local origin = element.origin or NO_ORIGIN
  draw.place(element.layer, at.x - origin.x, at.y - origin.y, at.anchorX, at.anchorY)
  if element.placed ~= nil then
    element.placed(at)
  end
end

-- src/lib/layout's resolve for elements, by name, in their bounds.
local function resolveBare(elements, positions, anchors, homes)
  local bounds = {}
  for name, element in pairs(elements) do
    bounds[name] = element.bounds
  end
  return layout.resolve(positions, anchors, bounds, homes)
end

-- Moves each of elements, by name, that would pass an edge of the game window, height by width, back inside it, with
-- what hangs from it. The rest are what src/lib/layout's resolve returned, the first two of which this changes to
-- match. Gives each element heldX and heldY, how far it had to go itself.
local function keepInside(elements, resolved, against, onto, height, width)
  local moved = {}
  -- How far the element called name goes, { x, y }.
  local function move(name)
    if moved[name] ~= nil then
      return moved[name]
    end
    local by = { x = 0, y = 0 }
    moved[name] = by
    if onto[name] ~= nil then
      local target, r = move(onto[name]), against[name]
      by.x, by.y = target.x, target.y
      against[name] = { x = r.x + by.x, y = r.y + by.y, w = r.w, h = r.h }
    end
    local at, element = resolved[name], elements[name]
    local box = element ~= nil and layout.boxOf(element)
    if box then
      local x, y = 0, 0
      if box.w > 0 and box.h > 0 then
        x, y = layout.inside(layout.rect({ x = at.x + by.x, y = at.y + by.y }, box), width, height)
      end
      element.heldX, element.heldY = x, y
      by.x, by.y = by.x + x, by.y + y
    end
    -- A place of its own, as at can be the one saved.
    resolved[name] = { x = at.x + by.x, y = at.y + by.y, anchorX = at.anchorX, anchorY = at.anchorY }
    return by
  end
  for name in pairs(elements) do
    move(name)
  end
end

-- Makes room between elements, by name, for the borders outerborders.fit gave them, keeps them in the game window, and
-- puts each bar in the stack bars group where the group has it. saved is src/settings/settings, and the rest are what
-- src/lib/layout's resolve took and returned, of which this returns the first two.
local function settle(elements, saved, anchors, resolved, against, onto)
  outerborders.spread(elements, anchors, resolved, against, onto)
  keepInside(elements, resolved, against, onto, saved.hudWindow())
  local group = elements[bardefs.GROUP]
  if group ~= nil then
    local anchor = anchors[bardefs.GROUP]
    group.settle(elements, resolved, anchor and anchor.align)
  end
  return resolved, against
end

-- Makes room for the borders of elements, a list of ones outside the HUD placed one under another by anchors.
function view.spread(elements, positions, anchors)
  outerborders.spread(elements, anchors, resolveBare(elements, positions, anchors, {}))
end

-- Where elements, by name, go as saved, src/settings/settings, says: src/lib/layout's resolve, with room for their
-- borders and all of each in the game window. positions and anchors take the place of the saved ones when given.
function view.resolve(elements, saved, positions, anchors)
  positions, anchors = positions or saved.positions(), anchors or saved.anchors()
  return settle(elements, saved, anchors, resolveBare(elements, positions, anchors, saved.homes()))
end

-- The box of each of elements, by name, that is on the screen, { x, y, w, h } from the window's bottom middle, and
-- whether an edge of the window keeps one from its place. resolved is view.resolve's.
function view.shown(elements, resolved)
  local boxes, held = {}, false
  for name, element in pairs(elements) do
    if element.inUse ~= false and not element.layer.hidden and element.bounds.w > 0 then
      boxes[#boxes + 1] = layout.rect(resolved[name], layout.boxOf(element))
      held = held or element.heldX ~= 0 or element.heldY ~= 0
    end
  end
  return boxes, held
end

-- How often view.arrange places everything again at most: a row whose lines turn moves those that hang from it, which
-- can turn them too.
local TURNS = 4

-- Has the lines of each buff row among elements, by name, go where they are in sight and clear of what it hangs from.
-- resolved and against are src/lib/layout's. Returns whether a row's bounds changed.
local function stackRows(elements, resolved, against)
  local moved = false
  for name, element in pairs(elements) do
    if element.stack ~= nil then
      local _, h = draw.window(element.layer)
      local line = layout.rect(resolved[name], layout.placedPart(element.bounds))
      moved = h ~= nil and element.stack(layout.clearWay(line, against[name], h)) or moved
    end
  end
  return moved
end

-- Fits elements, by name, to the widths they follow and places them at positions resolved from src/lib/layout anchors
-- against their bounds, with the borders round them, all as saved, src/settings/settings, says, and none past an edge
-- of the game window. Called at load and on a tick where an element's bounds or border, or the window, changed. Returns
-- the resolved positions and, by name, the rect each anchored element was placed against.
function view.arrange(elements, saved)
  local positions, anchors, homes = saved.positions(), saved.anchors(), saved.homes()
  widthfit.fit(elements, anchors, homes, saved.matchOf)
  local group = elements[bardefs.GROUP]
  if group ~= nil then
    group.pack(elements)
  end
  local resolved, against, onto = resolveBare(elements, positions, anchors, homes)
  for _ = 1, TURNS do
    if not stackRows(elements, resolved, against) then
      break
    end
    resolved, against, onto = resolveBare(elements, positions, anchors, homes)
  end
  outerborders.fit(elements, saved)
  settle(elements, saved, anchors, resolved, against, onto)
  outerborders.draw(elements, resolved)
  for name, element in pairs(elements) do
    view.place(element, resolved[name])
  end
  return resolved, against
end

-- Makes elements, by name, hold those of wanted, a list of names, in place of last, the list before it: destroys each
-- one left out and adds each new one as create(name) returns it. Returns whether one went or came.
function view.match(elements, last, wanted, create)
  local changed = false
  for _, name in ipairs(last) do
    if util.indexOf(wanted, name) == nil then
      elements[name].destroy()
      elements[name] = nil
      changed = true
    end
  end
  for _, name in ipairs(wanted) do
    if elements[name] == nil then
      elements[name] = create(name)
      changed = true
    end
  end
  return changed
end

-- Lets draw.hideHud hide and draw.fade fade every element, by name: the world map hides the HUD, and the Out of combat
-- setting fades or hides it. Elements given as steady only the world map hides.
function view.hudLayers(elements, steady)
  for _, element in pairs(elements) do
    draw.hudLayer(element.layer, steady)
  end
end

-- Gives each element its look; returns whether any element's bounds changed.
function view.setLook(elements, look)
  local moved = false
  for _, element in pairs(elements) do
    if element.setLook(look) then
      moved = true
    end
  end
  return moved
end

return view
