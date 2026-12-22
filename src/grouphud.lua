-- The group on the HUD: the party grid, the sidebar of the game's own group buttons, the cells over the game's group
-- window, and the picker that sets a member's roles.
local adapter = require("src/adapter")
local frames = require("src/frames")
local gameui = require("src/gameui")
local hudparts = require("src/hudparts")
local rolepicker = require("src/rolepicker")
local sidebar = require("src/sidebar")
local view = require("src/view")

local grouphud = {}

local CLOSED = { open = false }
local HIDDEN = { hidden = true }

-- hud is the layer the party grid draws on and top the one over the game's windows, where the rest goes. tooltip is
-- the party grid's. deps: { saved = src/settings, on and wants = the src/modules tables main.lua refills, tracker = a
-- src/party tracker, configuring() = whether the options window or edit mode is open, placeAll() placing what is
-- anchored to the sidebar, refresh() redrawing the HUD }. Returns the functions below, party and sidebar = the HUD's
-- elements, and cells = the grid over the group window's rows, which the rows place and edit mode does not.
function grouphud.create(hud, top, tooltip, deps)
  local saved, on, wants, tracker = deps.saved, deps.on, deps.wants, deps.tracker
  local grid = view.partyGrid(hud, tooltip)
  local cellTooltip = view.tooltip(top, true)
  local cells = view.partyGrid(top, cellTooltip)
  local bar = sidebar.create(top, { saved = saved, blocked = deps.configuring, changed = deps.refresh })
  local picker = rolepicker.create(top, {
    tags = tracker.tags,
    toggleTag = tracker.toggleTag,
    clearTags = tracker.clearTags,
    bosses = require("src/bossroles"),
    refresh = deps.refresh,
  })
  -- The player's own name and lifepoints, refilled each tick, and the group window as last read.
  local own = {}
  local reads = CLOSED

  local s = { party = grid, sidebar = bar, cells = cells }

  -- Redraws the party grid from the game's group window and the player's own reads, or hides it while the Party
  -- frames module is off. Returns whether its bounds changed.
  function s.update(playerReads)
    reads = wants.group and adapter.groupReads() or CLOSED
    tracker.read(reads)
    own.name = playerReads.name
    own.lifepoints = playerReads.lifepoints
    own.max = frames.labelMax(playerReads.lifepointsLabel)
    grid.inUse = on.party
    return grid.update(on.party and tracker.model(own, saved.partyTiers()) or HIDDEN)
  end

  -- Draws the cells over the group window's member rows while mode, src/sidebar's, wants them.
  local function updateCells(mode)
    local boxes = mode.cells and adapter.groupRowBoxes(#reads.rows) or nil
    local model = HIDDEN
    if boxes ~= nil then
      local left, up = hudparts.screenPos(cells.layer, 0, 0)
      model = tracker.rowModel(own, saved.partyTiers(), boxes, left, up)
    end
    cells.update(model)
  end

  -- Stands the party grid and the sidebar in for the game's group window while the setting is on, by src/sidebar's
  -- mode, each server tick. With the setting off or the world map open, everything goes back.
  -- - Alone in a window frame of its own, the window is held transparent, so no window tabbed beside it is touched,
  --   and the hold outlasts a closed window, so it is never seen on opening. While it is open, each of its buttons
  --   sits under a tile of the sidebar, or Leave Group alone under the folded sidebar's one tile, and each member
  --   row's click area under that member's cell. The layers above the rows take the sidebar in only while the cursor
  --   is on it.
  -- - Sharing its frame, the window shows as the game draws it, the sidebar shows only the group's size and Ready
  --   text, and a party cell covers each member row's name, number and bar.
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
    local rows = placed and #reads.rows or 0
    gameui.holdGroupWindow(held, rows, open, mode.tiles)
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
    local boxes = placed and grid.rowBoxes() or nil
    gameui.spreadGroupWindow(boxes, rows, held and column or nil, bar.hovered)
    if held and column ~= nil then
      gameui.placeGroupButtons(column)
    end
    gameui.placeGroupRows(boxes, rows)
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
      picker.open(name, x + 4, y)
    else
      picker.open(name, (tonumber(top.width) or 0) // 2, (tonumber(top.height) or 0) // 3)
    end
  end

  -- Closes the role picker. Returns whether it was open.
  function s.closePicker()
    local open = picker.isOpen()
    picker.close()
    return open
  end

  s.tick = picker.tick
  s.shift = cellTooltip.shift

  -- Destroys what is not one of the HUD's elements.
  function s.destroy()
    picker.close()
    picker.tick()
    cells.layer:Destroy()
    cellTooltip.destroy()
  end

  return s
end

return grouphud
