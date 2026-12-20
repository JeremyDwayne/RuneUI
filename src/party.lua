-- Builds the party grid's display model from the game's group window, the players in view, the tags the player
-- gives members and the saved tier settings. Pure: no client calls, so specs drive it with fake reads from
-- src/adapter's shape.
local frames = require("src/frames")

local party = {}

-- Group size tiers, smallest first, each with the largest group it covers and its name on the Party page.
party.TIERS = {
  { id = "duo", label = "Duo", upTo = 2 },
  { id = "party", label = "Party", upTo = 5 },
  { id = "large", label = "Large", upTo = 7 },
  { id = "raid", label = "Raid" },
}
-- Each tier's cell width and height, the most cells in a row and in a column, and whether the player's own
-- cell shows, with party.GRID_DEFAULTS, party.LOOK_DEFAULTS and labels, each label's setting by id.
party.TIER_DEFAULTS = {
  duo = { w = 112, h = 46, columns = 2, rows = 2, showSelf = false },
  party = { w = 84, h = 40, columns = 5, rows = 5, showSelf = false },
  large = { w = 80, h = 38, columns = 4, rows = 4, showSelf = false },
  raid = { w = 66, h = 22, columns = 5, rows = 5, showSelf = true },
}
-- How each tier's grid fills and grows: fill "rows" lays cells along a row of up to the tier's columns before starting
-- the next, and "columns" down a column of up to its rows. growX is "right" or "left" and growY "down" or "up":
-- the grid starts at the opposite corner, which stays put as the group grows.
party.GRID_DEFAULTS = { fill = "rows", growX = "right", growY = "down" }
-- How each tier's cells look until the player changes them. "hud" follows the Style page's font, edge and text
-- colour, and lifepoints is one of party.LIFEPOINTS.
party.LOOK_DEFAULTS = {
  colour = "default",
  font = "hud",
  edge = "hud",
  textColour = "hud",
  lifepoints = "amount",
}
-- A cell's labels in the order the Party page's Labels tab lists them, each with its id, name and default src/labels
-- setting. In a Raid cell's one line the name keeps the line's height wherever it is placed.
local function label(id, title, place)
  return { id = id, label = title, default = { on = true, place = place, x = 0, y = 0, size = "hud", colour = "hud" } }
end
party.LABELS = { label("name", "Name", 2), label("number", "Number", 8) }

-- Each label's default setting by id, in new tables.
function party.defaultLabels()
  local out = {}
  for _, def in ipairs(party.LABELS) do
    local setting = {}
    for field, value in pairs(def.default) do
      setting[field] = value
    end
    out[def.id] = setting
  end
  return out
end

for _, tier in pairs(party.TIER_DEFAULTS) do
  for _, defaults in ipairs({ party.GRID_DEFAULTS, party.LOOK_DEFAULTS }) do
    for field, value in pairs(defaults) do
      tier[field] = value
    end
  end
  tier.labels = party.defaultLabels()
end
-- What a cell's number shows of its member's lifepoints. Far and Dead show in its place whichever is picked.
party.LIFEPOINTS = {
  { id = "amount", label = "Amount" },
  { id = "percent", label = "Percent" },
  { id = "none", label = "None" },
}
-- The most cells the grid shows, and the space between two.
party.MAX_CELLS = 30
party.GAP = 2
-- The tag that marks the base tank, and the most characters a tag holds.
party.BASE_TANK = "BT"
party.MAX_TAG = 10
-- Open reads in a row a tagged member must be missing from before their tag is dropped, about 1.8 s.
party.LEFT_READS = 3
-- A cell under this share of its lifepoints is low.
local LOW = 0.3

-- name as tags, the players in view and the group's leader are matched by: lower case, with the game's other
-- spaces as a space.
function party.key(name)
  return (name:gsub("\u{A0}", " "):gsub("[\xA0_]", " "):lower())
end

-- The id of the tier a group of size members falls in.
function party.tier(size)
  for _, tier in ipairs(party.TIERS) do
    if tier.upTo == nil or size <= tier.upTo then
      return tier.id
    end
  end
end

-- Current and maximum lifepoints from a row's "current/max" text, or nil.
local function parse(text)
  local current, max = (text or ""):match("^(%d+)/(%d+)$")
  current, max = tonumber(current), tonumber(max)
  if max ~= nil and max > 0 then
    return current, max
  end
end

-- The party.key of the leader a group window title names, or nil.
local function leaderOf(title)
  local name = title and title:match("^(.*)'s group$")
  return name and party.key(name)
end

-- Tracks the group between server ticks.
-- - near(name, isNear) follows a player entering or leaving view.
-- - read(reads) takes each tick's src/adapter groupReads, keeping the last roster while the window is closed.
-- - setTag(name, tag) gives a member of that roster a tag of 1 to MAX_TAG characters, or clears it for any other
--   text or nil, and tag(name) reads it back. Tags live only in memory: read drops the tag of a member missing
--   from LEFT_READS open reads in a row.
-- - model(own, tiers) returns the grid: own is { name, lifepoints, max } for the player, tiers is { [tier
--   id] = settings } as TIER_DEFAULTS. The model is
--   { hidden } with nothing to show, else { tier, raid, closed, w, h, boxW, boxH, x, y, width, height, cells }:
--   boxW by boxH fits the largest grid any tier can reach, and x, y, width and height are the shown grid's box
--   inside it. cells is a list of { name, row, x, y, tag, role, leader, fill, text, state, far, lifepoints }: row
--   is the member's place in the group window's list, fill is nil for a member whose lifepoints are unknown, text
--   is nil in a Raid cell, state is "low", "dead" or nil, leader is the rank sprite of the group's leader, and
--   role and lifepoints are the hover's lines. No member is left out: a full row or column starts the next.
-- - rowModel(own, tiers, boxes, left, top) gives the same model with a cell over each of the group window's rows.
function party.tracker()
  local t = {}
  local rows = {}
  local leader = nil
  local open = false
  -- How many entities in view carry each name, and each member's tag, by party.key.
  local inView = {}
  local tags = {}
  -- How many open reads in a row each tagged member has been missing from, by party.key.
  local missing = {}

  function t.near(name, isNear)
    if name == nil then
      return
    end
    local key = party.key(name)
    inView[key] = math.max(0, (inView[key] or 0) + (isNear and 1 or -1))
  end

  -- Whether the roster holds a member with party.key key.
  local function inRoster(key)
    for _, row in ipairs(rows) do
      if party.key(row.name) == key then
        return true
      end
    end
    return false
  end

  function t.read(reads)
    open = reads.open
    if open then
      rows = reads.rows
      leader = leaderOf(reads.title)
      -- A list read short for a tick, as while the client rebuilds its rows, keeps the tags; a member missing
      -- from LEFT_READS reads in a row has left.
      for key in pairs(tags) do
        local misses = (missing[key] or 0) + 1
        if inRoster(key) then
          missing[key] = nil
        elseif misses >= party.LEFT_READS then
          tags[key], missing[key] = nil, nil
        else
          missing[key] = misses
        end
      end
    end
  end

  function t.setTag(name, tag)
    local key = party.key(name)
    if not inRoster(key) then
      return
    end
    tag = type(tag) == "string" and tag:match("^%s*(.-)%s*$") or ""
    tags[key] = #tag >= 1 and #tag <= party.MAX_TAG and tag or nil
    missing[key] = nil
  end

  function t.tag(name)
    return tags[party.key(name)]
  end

  -- The text of a member's number in a party.LIFEPOINTS format.
  local function numberText(c, current, max, format)
    if c.far or c.state == "dead" then
      return c.far and "Far" or "Dead"
    elseif current == nil or max == nil or format == "none" then
      return ""
    end
    return format == "percent" and frames.percentText(current, max) or frames.formatAmount(current)
  end

  -- row's cell, with its number in format, or none for nil, and whether it is the player's own.
  local function cell(row, own, format)
    local key = party.key(row.name)
    local isSelf = own.name ~= nil and key == party.key(own.name)
    local current, max = parse(row.lifepoints)
    if isSelf and own.lifepoints ~= nil then
      current, max = own.lifepoints, own.max or max
    elseif not open then
      current = nil
    end
    local known = current ~= nil and max ~= nil
    local tag = tags[key]
    local c = {
      name = row.name,
      tag = tag,
      role = tag == party.BASE_TANK and "Base tank" or tag,
      leader = key == leader and row.rank or nil,
      far = not isSelf and (inView[key] or 0) == 0,
    }
    if known then
      c.fill = clamp(current / max, 0, 1)
      c.lifepoints = frames.withCommas(current) .. " / " .. frames.withCommas(max)
      c.state = current == 0 and "dead" or current / max < LOW and "low" or nil
    end
    if format ~= nil then
      c.text = numberText(c, current, max, format)
    end
    return c, isSelf
  end

  -- The width and height of count cells of tier filled as it says, and the cells in a line.
  local function extent(tier, count)
    local byRows = tier.fill == "rows"
    local perLine = byRows and tier.columns or tier.rows
    local along = math.min(perLine, count)
    local lines = (count - 1) // perLine + 1
    local across, down = byRows and along or lines, byRows and lines or along
    return across * (tier.w + party.GAP) - party.GAP, down * (tier.h + party.GAP) - party.GAP, perLine
  end

  function t.model(own, tiers)
    local id = party.tier(#rows)
    local tier = tiers[id]
    local raid = id == "raid"
    local cells = {}
    for index, row in ipairs(rows) do
      local c, isSelf = cell(row, own, not raid and tier.lifepoints or nil)
      if (tier.showSelf or not isSelf) and #cells < party.MAX_CELLS then
        c.row = index
        cells[#cells + 1] = c
      end
    end
    if #cells == 0 then
      return { hidden = true }
    end
    local boxW, boxH = 0, 0
    for _, each in ipairs(party.TIERS) do
      local w, h = extent(tiers[each.id], each.upTo or party.MAX_CELLS)
      boxW, boxH = math.max(boxW, w), math.max(boxH, h)
    end
    local width, height, perLine = extent(tier, #cells)
    local byRows = tier.fill == "rows"
    local left, up = tier.growX == "left", tier.growY == "up"
    for i, c in ipairs(cells) do
      local along, line = (i - 1) % perLine, (i - 1) // perLine
      local x = (byRows and along or line) * (tier.w + party.GAP)
      local y = (byRows and line or along) * (tier.h + party.GAP)
      c.x = left and boxW - x - tier.w or x
      c.y = up and boxH - y - tier.h or y
    end
    return {
      hidden = false,
      tier = id,
      raid = raid,
      closed = not open,
      w = tier.w,
      h = tier.h,
      boxW = boxW,
      boxH = boxH,
      x = left and boxW - width or 0,
      y = up and boxH - height or 0,
      width = width,
      height = height,
      cells = cells,
    }
  end

  -- The group window's rows as cells: one per member whose row has a box in boxes, src/adapter's groupRowBoxes,
  -- at that box less left, top, the layer's place on the screen. The player's own row and a large group's
  -- numbers are kept, unlike the grid. Returns { hidden } while no row has a box, else a model as model gives
  -- with overRows true, each cell the size of the first box.
  function t.rowModel(own, tiers, boxes, left, top)
    local id = party.tier(#rows)
    local cells, first = {}, nil
    for index, row in ipairs(rows) do
      local box = boxes[index]
      if box then
        first = first or box
        local c = cell(row, own, tiers[id].lifepoints)
        c.row, c.x, c.y = index, box.x - left, box.y - top
        cells[#cells + 1] = c
      end
    end
    if first == nil then
      return { hidden = true }
    end
    local boxW, boxH = 0, 0
    for _, c in ipairs(cells) do
      boxW, boxH = math.max(boxW, c.x + first.w), math.max(boxH, c.y + first.h)
    end
    return {
      hidden = false,
      tier = id,
      overRows = true,
      raid = false,
      closed = false,
      w = first.w,
      h = first.h,
      boxW = boxW,
      boxH = boxH,
      x = 0,
      y = 0,
      width = boxW,
      height = boxH,
      cells = cells,
    }
  end

  return t
end

return party
