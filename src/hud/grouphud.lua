-- The group on the HUD: the party grid, the sidebar of the game's own group buttons, the cells over the game's group
-- window, and the picker that sets a member's roles.
local adapter = require("src/game/adapter")
local bossroles = require("src/data/bossroles")
local draw = require("src/ui/draw")
local frames = require("src/track/frames")
local groupplaces = require("src/game/groupplaces")
local groupwindow = require("src/game/groupwindow")
local hudparts = require("src/elements/hudparts")
local rolepicker = require("src/hud/rolepicker")
local sidebar = require("src/elements/sidebar")
local view = require("src/elements/view")

local grouphud = {}

local CLOSED = { open = false }
local NO_ROWS = {}
local HIDDEN = { hidden = true }

-- hud is the layer the party grid draws on and over the one above the game's windows, where the rest goes, both at the
-- HUD's scale. tooltip is the party grid's. deps: { saved = src/settings/settings, on and wants = the src/data/modules
-- tables main.lua refills, tracker = a src/track/party tracker, configuring() = whether the options window or edit
-- mode is open, placeAll() placing what is anchored to the sidebar, refresh() redrawing the HUD, openParty() opening
-- the options on the Party frames page }. Returns the functions below, and party and sidebar, which edit mode places.
function grouphud.create(hud, over, tooltip, deps)
  local saved, on, wants, tracker = deps.saved, deps.on, deps.wants, deps.tracker
  local grid = view.partyGrid(hud, tooltip)
  local cellTooltip = view.tooltip(over, true)
  local cells = view.partyGrid(over, cellTooltip)
  -- These cover rows of the game's, which draws them at its own size.
  draw.scale(cells.layer, 1)
  local bar = sidebar.create(over, {
    saved = saved,
    blocked = deps.configuring,
    changed = deps.refresh,
    pointed = groupplaces.point,
    image = adapter.image("ribbon"),
    open = deps.openParty,
  })
  local picker = rolepicker.create(over, {
    tags = tracker.tags,
    toggleTag = tracker.toggleTag,
    clearTags = tracker.clearTags,
    bosses = bossroles,
    refresh = deps.refresh,
  })
  -- The player's own name and lifepoints, refilled each tick, and the group window as last read.
  local own = {}
  local reads = CLOSED

  local s = { party = grid, sidebar = bar }

  -- Redraws the party grid from the game's group window and the player's own reads, or hides it while the Party
  -- frames module is off. Returns whether its bounds changed.
  function s.update(playerReads)
    local group = wants.group and adapter.groupReads() or CLOSED
    tracker.read(group)
    -- The names over heads read the group too, while nothing here is on.
    reads = on.party and group or CLOSED
    own.name = playerReads.name
    own.lifepoints = playerReads.lifepoints
    own.max = frames.labelMax(playerReads.lifepointsLabel)
    grid.inUse = on.party
    return grid.update(on.party and tracker.model(own, saved.partyTiers(), grid.fitted) or HIDDEN)
  end

  -- Draws the cells over the group window's member rows while mode, src/elements/sidebar's, wants them.
  local function updateCells(mode)
    local boxes = mode.cells and adapter.groupRowBoxes(reads.rows) or nil
    local model = HIDDEN
    if boxes ~= nil then
      local left, up = hudparts.screenPos(cells.layer, 0, 0)
      model = tracker.rowModel(own, saved.partyTiers(), boxes, left, up)
    end
    cells.update(model)
  end

  -- Stands the party grid and the sidebar in for the game's group window, by src/elements/sidebar's mode, each server
  -- tick. With the setting off or the world map open, everything goes back.
  -- - A window alone in its frame is held transparent, so no window tabbed beside it is touched. While it is open,
  --   each of its buttons sits under a sidebar tile and each member row's click area under that member's cell.
  -- - A window that shares its frame shows as the game draws it. The sidebar then shows only the group's size, and a
  --   party cell covers each member row.
  function s.updateSidebar(mapOpen)
    local state = saved.sidebar()
    local open = reads.open
    local mode = sidebar.mode({
      on = state.on,
      collapsed = state.collapsed,
      map = mapOpen,
      frame = state.on and not mapOpen and adapter.groupFrame() or nil,
      open = open,
      members = open and #reads.rows or 0,
      canDraw = bar.canDraw(),
    })
    local held = mode.held
    -- The window's buttons and rows are moved only while it is held and open.
    local placed = held and open
    local listed = placed and reads.rows or NO_ROWS
    groupwindow.hold(held, listed, open, mode.tiles)
    local buttons = nil
    if placed then
      buttons = adapter.groupButtons()
    elseif mode.sidebar == "status" and not state.collapsed then
      buttons = sidebar.status(adapter.groupButtons())
    end
    local column, moved = bar.update(mode.sidebar ~= nil, buttons)
    if moved then
      deps.placeAll()
    end
    groupplaces.place(placed and grid.rowBoxes() or nil, #listed, held and column or nil, bar.hovered)
    updateCells(mode)
  end

  -- The member whose row in the game's group window a right click menu entry is on, or nil. Makes no client call
  -- while the window is closed or lists no one, and two reads for an entry that is not on an interface.
  function s.menuMember(e)
    if not reads.open or #reads.rows == 0 then
      return nil
    end
    local row = adapter.groupRowEntry(e)
    local member = row and reads.rows[row]
    return member and member.name
  end

  -- The member whose cell the mouse is over, or nil.
  function s.hoveredMember()
    return cells.hovered() or grid.hovered()
  end

  -- Opens the role picker for the member called name beside their cell, or mid screen when they have left the group
  -- while the menu was open.
  function s.pickRole(name)
    local x, y = cells.cornerOf(name)
    if x == nil then
      x, y = grid.cornerOf(name)
    end
    if x ~= nil then
      picker.open(name, draw.px(over, x) + 4, draw.px(over, y))
    else
      local w, h = draw.window(over)
      picker.open(name, (w or 0) // 2, (h or 0) // 3)
    end
  end

  -- Closes the role picker. Returns whether it was open.
  function s.closePicker()
    local open = picker.isOpen()
    picker.close()
    return open
  end

  s.shift = cellTooltip.shift

  -- Takes a src/settings/style look for what is not one of the HUD's elements.
  function s.setLook(look)
    cells.setLook(look)
    cellTooltip.setLook(look)
  end

  -- Destroys what is not one of the HUD's elements.
  function s.destroy()
    picker.close()
    draw.destroy(cells.layer)
    cellTooltip.destroy()
  end

  return s
end

return grouphud
