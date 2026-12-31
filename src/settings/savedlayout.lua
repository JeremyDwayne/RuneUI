-- Saved HUD layout: each element's position and anchor, a place for each combat style's stack bars, and edit mode's
-- grid. A position is saved from the edge of the window it is near, by src/lib/layout, and read and given from the
-- window's bottom middle, in the units the HUD draws in. Pure: reads and writes go through a store with get(key) and
-- set(key, table), so specs use a fake.
local bardefs = require("src/settings/bardefs")
local fields = require("src/settings/fields")
local layout = require("src/lib/layout")
local savedbuffrows = require("src/settings/savedbuffrows")
local savedcooldownbars = require("src/settings/savedcooldownbars")
local showrules = require("src/track/showrules")
local util = require("src/lib/util")

local savedlayout = {}

local whole = util.whole
local STACKS = bardefs.GROUP

-- A place x and y from the bottom centre of the game window.
local function spot(x, y)
  return { x = x, y = y, anchorX = 0.5, anchorY = 1 }
end

-- The default places with full first rows: 9 major, 9 rotation, 4 utility and 10 Defensives tiles, 220 by 40 frames,
-- and no stacks or familiar. The major bar sits on top, the rotation bar under it with a frame either side, then the
-- global cooldown on the adrenaline bar, the stack bars, the cast bar, utility, the defensives and the familiar's bars
-- stack centred below. Debuffs sit under each frame, the upkeep buffs and conjures above the player's, and the combat
-- mode left of it.
savedlayout.DEFAULT_POSITIONS = {
  major = spot(-165, -396),
  rotation = spot(-188, -357),
  player = spot(-408, -357),
  combatMode = spot(-435, -362),
  target = spot(188, -357),
  -- In a 1710 by 1041 window, BOSS_LEFT of its width right of the middle and BOSS_TOP of the way down it.
  boss = spot(171, -854),
  globalbar = spot(-188, -315),
  resource = spot(-188, -311),
  stacks = spot(-188, -297),
  castbar = spot(-188, -295),
  utility = spot(-63, -259),
  custom1 = spot(-159, -229),
  familiarLife = spot(-159, -199),
  familiarPoints = spot(-159, -199),
  custom2 = spot(-408, -435),
  custom3 = spot(-151, -193),
  custom4 = spot(-151, -151),
  targetDebuffs = spot(87, -318),
  playerDebuffs = spot(-411, -318),
  upkeepBuffs = spot(-411, -394),
  combatBuffs = spot(-172, -441),
  -- The party grid, free: a quarter of the window in from its left edge, and centred down it or a little higher.
  party = spot(-428, -624),
  meter = spot(414, -362),
  -- Off until turned on, side by side above the target frame.
  ammoIcon = spot(188, -406),
  ammoText = spot(239, -380),
  -- The group sidebar, on the left edge of a 1710 by 1041 window and SIDEBAR_TOP of the way down it.
  sidebar = spot(-855, -728),
}
-- Each stack bar taken out of the group starts where it is.
for _, name in ipairs(bardefs.STACKS) do
  savedlayout.DEFAULT_POSITIONS[name] = savedlayout.DEFAULT_POSITIONS.stacks
end
-- src/lib/layout anchors matching DEFAULT_POSITIONS with full rows: everything hangs off the major bar, so dragging
-- it moves them all. The resource bars hang from one another, with the stack bars together as
-- src/elements/stackgroup's "stacks", so stacks push the cast bar, utility and the added bars down as they show.
-- The familiar's bars hang under Defensives, where they move nothing in the fight as a familiar comes and goes.
-- Adrenaline's gap leaves room for the global cooldown on top of it.
savedlayout.DEFAULT_ANCHORS = {
  rotation = { target = "major", side = "bottom", align = "center", gap = 4, offset = 0 },
  player = { target = "rotation", side = "left", align = "center", gap = 0, offset = 0 },
  target = { target = "rotation", side = "right", align = "center", gap = 0, offset = 0 },
  combatMode = { target = "player", side = "left", align = "center", gap = 3, offset = 0 },
  resource = { target = "rotation", side = "bottom", align = "center", gap = 6, offset = 0 },
  globalbar = { target = "resource", side = "top", align = "center", gap = 0, offset = 0 },
  stacks = { target = "resource", side = "bottom", align = "center", gap = 2, offset = 0 },
  castbar = { target = "stacks", side = "bottom", align = "center", gap = 2, offset = 0 },
  utility = { target = "castbar", side = "bottom", align = "center", gap = 16, offset = 0 },
  custom1 = { target = "utility", side = "bottom", align = "center", gap = 0, offset = 0 },
  familiarLife = { target = "custom1", side = "bottom", align = "center", gap = 2, offset = 0 },
  familiarPoints = { target = "familiarLife", side = "bottom", align = "center", gap = 2, offset = 0 },
  custom2 = { target = "upkeepBuffs", side = "top", align = "left", gap = 4, offset = 0 },
  custom3 = { target = "familiarPoints", side = "bottom", align = "center", gap = 6, offset = 0 },
  custom4 = { target = "custom3", side = "bottom", align = "center", gap = 6, offset = 0 },
  targetDebuffs = { target = "target", side = "bottom", align = "right", gap = 2, offset = 0 },
  playerDebuffs = { target = "player", side = "bottom", align = "left", gap = 2, offset = 0 },
  upkeepBuffs = { target = "player", side = "top", align = "left", gap = 4, offset = 0 },
  combatBuffs = { target = "major", side = "top", align = "center", gap = 10, offset = 0 },
  -- The first added buff row, a template's Defensives, sits over the combat buffs.
  buffs1 = { target = "combatBuffs", side = "top", align = "center", gap = 2, offset = 0 },
}
-- A cooldown bar or buff row added starts free in the middle of the window, x from its centre and y from its middle,
-- each a step from the last so none covers another. A row starts under where a bar would.
local ADDED = { x = -150, y = -20, step = 24, steps = 6, rowX = -160, rowY = 16 }
-- The window height DEFAULT_POSITIONS are written for, which places added elements when the window's is unknown.
local WINDOW_H = 1041
-- The default major bar's top sits this many thousandths of the window height above its bottom, below the
-- player's character, which the camera keeps near the middle of the window at any size.
savedlayout.MAJOR_HEIGHT = 315
-- One saved in its place.
local HEIGHT = fields.strict({ min = 1, max = 1000 })
-- The default sidebar's top sits this fraction of the window height below its top.
local SIDEBAR_TOP = 0.3
-- The default boss frame's left side is this fraction of the window width right of its middle, and its top this one of
-- the height below its top, clear of the game's messages.
local BOSS_LEFT, BOSS_TOP = 0.1, 0.18
-- How far the default party grid's top sits above the window's middle, about half a column of five party cells.
local PARTY_HALF = 104
-- How far its top sits above the Conjures bar's at least: a column of seven party cells and a gap.
local PARTY_COLUMN = 296
-- How far apart the lines of edit mode's grid can be.
savedlayout.GRID = { min = 4, max = 128, step = 4 }
local GRID = fields.strict(savedlayout.GRID, 16)
local POSITION_FIELDS = { "x", "y", "anchorX", "anchorY" }
-- A src/lib/layout rect with no size.
local POINT = { x = 0, y = 0, w = 0, h = 0 }

-- An added bar's or buff row's starting position in a window windowHeight high, or nil when name is not one.
local function addedPosition(name, windowHeight)
  local number = savedcooldownbars.customNumber(name)
  local x, y = ADDED.x, ADDED.y
  if number == nil then
    number = savedbuffrows.rowNumber(name)
    x, y = ADDED.rowX, ADDED.rowY
  end
  if number == nil then
    return nil
  end
  local step = number % ADDED.steps * ADDED.step
  return spot(x + step, y + step - math.floor(windowHeight / 2))
end

-- Whether name is an element's: one with a default place, or any added cooldown bar or buff row.
function savedlayout.isElement(name)
  return savedlayout.DEFAULT_POSITIONS[name] ~= nil
    or savedcooldownbars.customNumber(name) ~= nil
    or savedbuffrows.rowNumber(name) ~= nil
end

-- A saved position with every field a number, as integers, or nil.
local function copyPosition(pos)
  if type(pos) ~= "table" then
    return nil
  end
  local copy = {}
  for _, field in ipairs(POSITION_FIELDS) do
    if type(pos[field]) ~= "number" then
      return nil
    end
    copy[field] = whole(pos[field])
  end
  return copy
end

-- pos, a position from any point of a window windowHeight by windowWidth, as it is saved: a copy from the edge it is
-- near, or as it is with no window size. nil when it is malformed.
function savedlayout.toEdge(pos, windowHeight, windowWidth)
  pos = copyPosition(pos)
  if pos == nil or windowHeight == nil or windowWidth == nil then
    return pos
  end
  return copyPosition(layout.fromEdge(pos, windowWidth, windowHeight))
end

-- A saved anchor naming a known element, side and alignment, or nil.
local function copyAnchor(anchor)
  if type(anchor) ~= "table" or not savedlayout.isElement(anchor.target) then
    return nil
  end
  local aligns = layout.ALIGNS[anchor.side]
  if aligns == nil or util.indexOf(aligns, anchor.align) == nil then
    return nil
  end
  if type(anchor.gap) ~= "number" or type(anchor.offset) ~= "number" then
    return nil
  end
  return {
    target = anchor.target,
    side = anchor.side,
    align = anchor.align,
    gap = whole(anchor.gap),
    offset = whole(anchor.offset),
    follow = anchor.follow == true or nil,
  }
end

local function copyAnchors(saved)
  local anchors = {}
  for name, anchor in pairs(saved) do
    if savedlayout.isElement(name) then
      anchors[name] = copyAnchor(anchor)
    end
  end
  return anchors
end

-- Whether following targets from name leads back to name.
local function cyclic(anchors, name)
  local seen = {}
  local at = anchors[name]
  while at ~= nil and not seen[at.target] do
    if at.target == name then
      return true
    end
    seen[at.target] = true
    at = anchors[at.target]
  end
  return false
end

-- Whether anchor, name's or nil, is still the one it starts with.
local function isDefault(name, anchor)
  for field, value in pairs(savedlayout.DEFAULT_ANCHORS[name]) do
    if anchor == nil or anchor[field] ~= value then
      return false
    end
  end
  return true
end

-- The upkeep buffs' anchor in place of their default while the player frame and the cooldown bars are both off: under
-- the last bar in the middle of the HUD, the familiar's where anchors has them under Defensives or the cast bar, else
-- that one.
local function upkeepUnder(anchors)
  local life = anchors.familiarLife
  local under = life ~= nil and life.target == "castbar" and life.side == "bottom"
  local target = (under or isDefault("familiarLife", life)) and "familiarPoints" or "castbar"
  return { target = target, side = "bottom", align = "center", gap = 4, offset = 0 }
end

-- The player debuffs' then, while they show as icons, clear of the upkeep buffs.
local DEBUFFS_UNDER = { target = "upkeepBuffs", side = "bottom", align = "center", gap = 4, offset = 0 }

-- Saved anchors without malformed entries or cycles, or the defaults when none were ever saved. An element
-- with neither a saved anchor nor a saved position has never been placed, such as one added since anchors
-- were saved, so it takes its default anchor; removing an anchor saves a position.
local function readAnchors(saved, positions)
  if type(saved) ~= "table" then
    return copyAnchors(savedlayout.DEFAULT_ANCHORS)
  end
  local anchors = copyAnchors(saved)
  for name, default in pairs(savedlayout.DEFAULT_ANCHORS) do
    if saved[name] == nil and positions[name] == nil then
      anchors[name] = copyAnchor(default)
    end
  end
  local looped = {}
  for name in pairs(anchors) do
    looped[name] = cyclic(anchors, name)
  end
  for name, dropped in pairs(looped) do
    if dropped then
      anchors[name] = nil
    end
  end
  return anchors
end

-- The saved places of the stack bars group: { perStyle, home = the anchor last chosen for it, styles = { [style] = {
-- anchor, position, home } } }, each style's kept only while each has its own.
local function readPlaces(saved)
  saved = util.tableOr(saved)
  local places = { perStyle = saved.perStyle == true, home = copyAnchor(saved.home), styles = {} }
  for _, style in ipairs(showrules.STYLES) do
    local place = util.tableOr(saved.styles)[style]
    if places.perStyle and type(place) == "table" then
      local own = { anchor = copyAnchor(place.anchor), position = copyPosition(place.position) }
      own.home = copyAnchor(place.home)
      places.styles[style] = own
    end
  end
  return places
end

local function readPositions(saved)
  local positions = {}
  for name, pos in pairs(util.tableOr(saved)) do
    if savedlayout.isElement(name) then
      positions[name] = copyPosition(pos)
    end
  end
  return positions
end

-- DEFAULT_POSITIONS raised or lowered together so the major bar sits majorHeight, MAJOR_HEIGHT when nil, above the
-- bottom, with the sidebar on the left edge of a window windowWidth wide, the boss frame up right of its middle and the
-- party grid a quarter of it in, centred down it or higher to clear the Conjures bar. With no window size they are
-- DEFAULT_POSITIONS as written.
function savedlayout.start(windowHeight, windowWidth, majorHeight)
  if windowHeight == nil then
    return savedlayout.DEFAULT_POSITIONS
  end
  local up = math.floor(windowHeight * ((majorHeight or savedlayout.MAJOR_HEIGHT) / 1000) + 0.5)
  local shift = -up - savedlayout.DEFAULT_POSITIONS.major.y
  local out = {}
  for name, pos in pairs(savedlayout.DEFAULT_POSITIONS) do
    out[name] = spot(pos.x, pos.y + shift)
  end
  if windowWidth ~= nil then
    out.sidebar.x = -math.floor(windowWidth / 2)
    out.sidebar.y = -math.floor(windowHeight * (1 - SIDEBAR_TOP))
    out.boss.x = math.floor(windowWidth * BOSS_LEFT)
    out.boss.y = -math.floor(windowHeight * (1 - BOSS_TOP))
    out.party.x = math.floor(windowWidth / 4) - math.floor(windowWidth / 2)
    out.party.y = math.min(-math.floor(windowHeight / 2) - PARTY_HALF, out.custom2.y - PARTY_COLUMN)
  end
  return out
end

-- Loads the layout from store, dropping malformed values. windowHeight and windowWidth, the game window's size
-- in the HUD's units, place the default HUD and what is kept from an edge; specs leave them out.
function savedlayout.load(store, windowHeight, windowWidth)
  local majorHeight = HEIGHT.check(util.tableOr(store.get("start")).height)
  local defaults = savedlayout.start(windowHeight, windowWidth, majorHeight)
  local positions = readPositions(store.get("layout"))
  local anchors = readAnchors(store.get("anchors"), positions)
  local places = readPlaces(store.get("stackPlaces"))
  places.home = places.home or copyAnchor(anchors[STACKS])
  -- The combat style whose place the group has, nil until one is used.
  local placedFor = nil
  local editMode = util.tableOr(store.get("editMode"))
  editMode = { snap = editMode.snap ~= false, grid = GRID.check(editMode.grid) or GRID.default }

  local s = {}

  -- Gives the window another size in the HUD's units, as the HUD's scale or the window changes.
  function s.setWindow(height, width)
    windowHeight, windowWidth = height, width
    defaults = savedlayout.start(height, width, majorHeight)
  end

  -- Has the default HUD start with the major bar's top up over the bottom of the window, whatever size that comes to
  -- have, or where it does by itself with nil.
  function s.startAt(up)
    majorHeight = up and HEIGHT.check(math.floor(1000 * up / windowHeight + 0.5))
    store.set("start", { height = majorHeight })
    s.setWindow(windowHeight, windowWidth)
  end

  -- Saves every element's place and anchor.
  function s.saveLayout()
    store.set("layout", positions)
    store.set("anchors", anchors)
  end

  -- The stack bars group's place now.
  local function placeNow()
    return { anchor = copyAnchor(anchors[STACKS]), position = copyPosition(positions[STACKS]), home = places.home }
  end

  -- Saves the stack bars group's places, the style in hand's as the group now has it.
  local function savePlace()
    if places.perStyle and placedFor ~= nil then
      places.styles[placedFor] = placeNow()
    end
    store.set("stackPlaces", places)
  end

  -- Takes name, a bar deleted or put in the stack bars group, out of the group's places: its home becomes the anchor
  -- it has now, and a style's place that hung from name becomes the default.
  local function leaveTarget(name)
    if places.home ~= nil and places.home.target == name then
      places.home = copyAnchor(anchors[STACKS])
    end
    for _, place in pairs(places.styles) do
      if place.anchor ~= nil and place.anchor.target == name then
        place.anchor = copyAnchor(savedlayout.DEFAULT_ANCHORS[STACKS])
      end
      if place.home ~= nil and place.home.target == name then
        place.home = copyAnchor(place.anchor)
      end
    end
    savePlace()
  end

  -- Every element's position, saved or default, by name. An added bar's reads as its starting one until placed. The
  -- major bar's default centres a row majorWidth wide, or its default row without one.
  function s.positions(majorWidth)
    local out = util.copy(defaults)
    if majorWidth ~= nil then
      out.major = copyPosition(defaults.major)
      out.major.x = -(majorWidth // 2)
    end
    for name, pos in pairs(positions) do
      local known = windowHeight ~= nil and windowWidth ~= nil
      out[name] = known and layout.fromMiddle(pos, windowWidth, windowHeight) or pos
    end
    return setmetatable(out, {
      __index = function(_, name)
        return addedPosition(name, windowHeight or WINDOW_H)
      end,
    })
  end

  -- Has name at pos, from the window's bottom middle, until it is saved.
  local function put(name, pos)
    positions[name] = savedlayout.toEdge(pos, windowHeight, windowWidth)
  end

  function s.setPosition(name, pos)
    put(name, pos)
    store.set("layout", positions)
    if name == STACKS then
      savePlace()
    end
  end

  -- Moves name, any but the stack bars group, by dx, dy: its position, or while it is anchored its gap and offset. A
  -- drag shows each step with this, and saves the last with s.saveLayout.
  function s.moveElement(name, dx, dy)
    local anchor = anchors[name]
    if anchor == nil then
      local from = s.positions()[name]
      put(name, { x = from.x + dx, y = from.y + dy, anchorX = from.anchorX, anchorY = from.anchorY })
      return
    end
    -- The two change alike whatever the sizes, so a point is moved from a point.
    local x, y = layout.place(anchor, POINT, 0, 0)
    local to = layout.capture({ x = x + dx, y = y + dy, w = 0, h = 0 }, POINT, anchor.side, anchor.align)
    anchor.gap, anchor.offset = to.gap, to.offset
  end

  -- Places a bar or buff row just added at its starting position, free of the default anchor its name may have.
  function s.placeAdded(name)
    anchors[name] = nil
    s.setPosition(name, addedPosition(name, windowHeight or WINDOW_H))
    store.set("anchors", anchors)
  end

  -- Restores the default positions and anchors, with one place for the stack bars group.
  function s.resetPositions()
    positions = {}
    anchors = copyAnchors(savedlayout.DEFAULT_ANCHORS)
    places = { perStyle = false, styles = {}, home = copyAnchor(anchors[STACKS]) }
    s.startAt(nil)
    s.saveLayout()
    savePlace()
  end

  -- { [name] = src/lib/layout anchor } for every anchored element, for reading alone. With upkeepAlone the upkeep buffs
  -- hang by upkeepUnder, and with debuffsAlone too the player debuffs by DEBUFFS_UNDER, each until it is placed, unless
  -- what one hangs from hangs from it.
  function s.anchors(upkeepAlone, debuffsAlone)
    if not upkeepAlone then
      return anchors
    end
    local out = util.copy(anchors)
    local function hang(name, anchor)
      if isDefault(name, anchors[name]) then
        out[name] = anchor
        out[name] = cyclic(out, name) and anchors[name] or anchor
      end
    end
    hang("upkeepBuffs", upkeepUnder(anchors))
    if debuffsAlone then
      hang("playerDebuffs", copyAnchor(DEBUFFS_UNDER))
    end
    return out
  end

  -- Anchors name by a src/lib/layout anchor, or unanchors it when anchor is nil. The caller checks layout.canAnchor on
  -- s.anchors() first, so only a default that s.anchors replaces can close a loop, and its replacement is kept.
  function s.setAnchor(name, anchor)
    local alone = s.anchors(true, true)
    anchors[name] = copyAnchor(anchor)
    if cyclic(anchors, name) then
      alone[name] = anchors[name]
      anchors = alone
    end
    store.set("anchors", anchors)
    if name == STACKS then
      -- Taking the group off its anchor, or changing only its gap, keeps the home it had.
      local home = places.home or {}
      local kept = anchor == nil
        or home.target == anchor.target and home.side == anchor.side and home.align == anchor.align
      places.home = kept and places.home or copyAnchor(anchor)
      savePlace()
    end
  end

  -- The anchor last chosen for each element that closes up what hangs from it once it is dragged away, for
  -- src/lib/layout's resolve: the stack bars group's, unless it leads back to the group.
  function s.homes()
    local seen, at = {}, places.home
    while at ~= nil and not seen[at.target] do
      if at.target == STACKS then
        return {}
      end
      seen[at.target] = true
      at = anchors[at.target]
    end
    return { [STACKS] = places.home }
  end

  -- The combat style whose place the stack bars group has, nil until one is used.
  function s.stackStyle()
    return placedFor
  end

  -- Whether the stack bars group has a place for each combat style, in place of one for them all.
  function s.stacksPerStyle()
    return places.perStyle
  end

  -- Gives the group a place for each style, each starting where it is now, or one for all, where it is now.
  function s.setStacksPerStyle(on)
    places.perStyle, places.styles = on, {}
    if on then
      for _, style in ipairs(showrules.STYLES) do
        places.styles[style] = placeNow()
      end
    end
    s.saveLayout()
    savePlace()
  end

  -- Puts the group in style's place when each style has its own, and returns whether that moved it. A place anchored
  -- to something that now hangs from the group is left out, and the group stays where it is.
  function s.useStackStyle(style)
    if style == nil or style == placedFor then
      return false
    end
    placedFor = style
    local place = places.perStyle and places.styles[style]
    if not place then
      return false
    end
    local before = anchors[STACKS]
    anchors[STACKS] = copyAnchor(place.anchor)
    if cyclic(anchors, STACKS) then
      anchors[STACKS] = before
      return false
    end
    positions[STACKS], places.home = copyPosition(place.position), place.home
    return true
  end

  -- Forgets the place of name, a stack bar put back in the group. What was anchored to it is anchored to the group,
  -- or goes to its own position where the group hangs from it.
  function s.rejoinStacks(name)
    if anchors[STACKS] ~= nil and anchors[STACKS].target == name then
      anchors[STACKS] = copyAnchor(savedlayout.DEFAULT_ANCHORS[STACKS])
    end
    for child, anchor in pairs(anchors) do
      if anchor.target == name then
        anchor.target, anchor.follow = STACKS, true
        if cyclic(anchors, child) then
          anchors[child] = nil
        end
      end
    end
    anchors[name], positions[name] = nil, nil
    s.saveLayout()
    leaveTarget(name)
  end

  -- Forgets a deleted bar's place. What was anchored to it takes its anchor, or its position when it had none.
  function s.removeElement(name)
    local anchor = anchors[name]
    local position = s.positions()[name]
    for child, childAnchor in pairs(anchors) do
      if childAnchor.target == name then
        if anchor == nil then
          put(child, position)
          anchors[child] = nil
        else
          anchors[child] = copyAnchor(anchor)
        end
      end
    end
    anchors[name] = nil
    positions[name] = nil
    s.saveLayout()
    leaveTarget(name)
  end

  -- Whether edit mode snaps drags and draws its grid.
  function s.snap()
    return editMode.snap
  end

  function s.setSnap(on)
    editMode.snap = on
    store.set("editMode", editMode)
  end

  -- How far apart the grid's lines are.
  function s.gridStep()
    return editMode.grid
  end

  function s.setGridStep(step)
    editMode.grid = GRID.check(step) or editMode.grid
    store.set("editMode", editMode)
  end

  return s
end

return savedlayout
