-- Builds the party grid's display model from the game's group window, the players in view, the tags the player
-- gives members and the saved tier settings. Pure: no client calls, so specs drive it with fake reads from
-- src/game/adapter's shape.
local frames = require("src/track/frames")
local grows = require("src/lib/grows")
local labeldefs = require("src/lib/labeldefs")
local layout = require("src/lib/layout")
local tagplaces = require("src/lib/tagplaces")
local textures = require("src/data/textures")
local util = require("src/lib/util")

local party = {}

-- Group size tiers, smallest first, each with the largest group it covers and its name on the Party frames page.
party.TIERS = {
  { id = "duo", label = "Duo", upTo = 2 },
  { id = "party", label = "Party", upTo = 5 },
  { id = "large", label = "Large", upTo = 7 },
  { id = "raid", label = "Raid" },
}
-- Each tier's cell width and height, the most cells in a row and in a column, and whether the player's own
-- cell shows, with GRID_DEFAULTS, LOOK_DEFAULTS and labels, each label's setting by id.
party.TIER_DEFAULTS = {
  duo = { w = 120, h = 45, columns = 2, rows = 2, showSelf = false },
  party = { w = 120, h = 45, columns = 5, rows = 5, showSelf = false },
  large = { w = 120, h = 40, columns = 4, rows = 7, showSelf = false },
  raid = { w = 92, h = 32, columns = 5, rows = 5, showSelf = true },
}
-- How narrow and wide a cell can be where the grid is as wide as something else.
local FILL = { min = 40, max = 1000 }
-- The way each tier's grid grows, one of src/lib/grows WAYS: along rows of up to the tier's columns, or down or up
-- columns of up to its rows. The corner it starts at stays put as the group grows.
local GRID_DEFAULTS = { grow = "downright" }
-- How each tier's cells look until the player changes them. "hud" follows Global settings' border, texture, font, edge
-- and text colour, healthColour is a src/lib/healthcolour value once they have one, and lifepoints is one of
-- party.LIFEPOINTS.
local LOOK_DEFAULTS = {
  colour = "default",
  healthColour = false,
  border = "hud",
  barTexture = "hud",
  barTextureStrength = textures.START,
  font = "hud",
  edge = "hud",
  textColour = "hud",
  lifepoints = "amount",
}
-- Where each tier's tags sit until the player changes them, as src/lib/tagplaces arrange takes them: the place's id,
-- "row" or "column" growth, the tags in a line, how many show before the rest are counted, and their text size.
party.TAG_DEFAULTS = { tagPlace = "in7", tagGrow = "row", tagLine = 3, tagMost = 3, tagSize = 10 }
-- A cell's labels in the order the Party frames page lists them. In a Raid cell's one line the name keeps the
-- line's height wherever it is placed.
party.LABELS = { labeldefs.new("name", 2), labeldefs.new("number", 8) }

-- Each of tier id's labels' default setting by id, in new tables. A Raid cell's name starts at the left over its
-- tags.
function party.defaultLabels(id)
  local out = labeldefs.defaults(party.LABELS)
  if id == "raid" then
    out.name.place = 1
  end
  return out
end

for id, tier in pairs(party.TIER_DEFAULTS) do
  for _, defaults in ipairs({ GRID_DEFAULTS, LOOK_DEFAULTS, party.TAG_DEFAULTS }) do
    for field, value in pairs(defaults) do
      tier[field] = value
    end
  end
  tier.labels = party.defaultLabels(id)
  -- A raid's cells have their tags at the bottom left, and the rest have them stacked left of each.
  if id ~= "raid" then
    tier.tagPlace, tier.tagGrow = "left2", "column"
  end
end
-- What a cell's number shows of its member's lifepoints. Where a member out of view is, or Dead, shows in its place
-- whichever is picked, and alone with Status only.
party.LIFEPOINTS = {
  { id = "amount", label = "Amount" },
  { id = "percent", label = "Percent" },
  { id = "none", label = "Status only" },
}
-- The most cells the grid shows, and the space between two.
local MAX_CELLS = 30
party.GAP = 2
-- The tag that marks the base tank and the most characters a tag holds.
party.BASE_TANK = "BT"
party.MAX_TAG = 10
-- Open reads in a row a tagged member must be missing from before their tag is dropped, about 1.8 s.
party.LEFT_READS = 3
-- The least height of a Raid cell that holds its name over its tags. A shorter one puts both on one line.
local TWO_LINES = 28
-- A cell under this share of its lifepoints is low.
local LOW = 0.3
local NO_TAGS = {}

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

-- Drops from model, a tracker's of tier, each cell that does not fit in w by h, with its tags, beside the cells kept
-- before it, and makes the model as large as those. The first always stays. Returns the box of those kept with their
-- tags, { x, y, w, h } in the model's box.
function party.fitCells(model, tier, w, h)
  local cells, wide, tall = {}, 0, 0
  local left, top, right, bottom = math.huge, math.huge, -math.huge, -math.huge
  for _, c in ipairs(model.cells) do
    local set = c.tags or { x = 0, y = 0, w = tier.w, h = tier.h }
    local l, t = math.min(left, c.x, c.x + set.x), math.min(top, c.y, c.y + set.y)
    local r = math.max(right, c.x + tier.w, c.x + set.x + set.w)
    local b = math.max(bottom, c.y + tier.h, c.y + set.y + set.h)
    if #cells == 0 or r - l <= w and b - t <= h then
      cells[#cells + 1] = c
      left, top, right, bottom = l, t, r, b
      wide, tall = math.max(wide, c.x + tier.w - model.x), math.max(tall, c.y + tier.h - model.y)
    end
  end
  model.cells, model.width, model.height = cells, wide, tall
  return { x = left, y = top, w = right - left, h = bottom - top }
end

-- A member's tags as the hover lists them, or nil with none.
local function roleText(list)
  if list == nil then
    return nil
  end
  local names = {}
  for i, tag in ipairs(list) do
    names[i] = tag == party.BASE_TANK and "Base tank" or tag
  end
  return table.concat(names, ", ")
end

-- What a cell has room for of away: "Offline" of "Offline. Last world: 205", and "W204" of "On world: 204".
local function awayText(away)
  local first = away:match("^[^.]+")
  local world = first and first:match("%d+")
  return world and "W" .. world or first
end

-- The text of a member's number in a party.LIFEPOINTS format.
local function numberText(c, current, max, format)
  if c.far then
    return c.away and awayText(c.away) or "Far"
  elseif c.state == "dead" then
    return "Dead"
  elseif current == nil or max == nil or format == "none" then
    return ""
  end
  return format == "percent" and frames.percentText(current, max) or frames.formatAmount(current)
end

-- The most cells in a line of tier's grid.
local function perLine(tier)
  return grows.BY_ID[tier.grow].column and tier.rows or tier.columns
end

-- The cells along a line and the lines of the room tier's grid of at most most cells, w wide and gap apart across it,
-- starts in, the way it grows and the room's width and height. A grid of one line runs on past its room.
local function roomOf(tier, most, w, gap)
  local way = grows.BY_ID[tier.grow]
  local per = perLine(tier)
  local along, lines = math.min(per, most), way.stacks and math.ceil(most / per) or 1
  local across, down = way.column and lines or along, way.column and along or lines
  return along, lines, way, across * (w + gap) - gap, down * (tier.h + party.GAP) - party.GAP
end

-- How far the tags of cells reach past their w by h cells: left, over, right and under.
local function overhang(cells, w, h)
  local left, top, right, bottom = 0, 0, 0, 0
  for _, c in ipairs(cells) do
    local set = c.tags
    if set ~= nil then
      left, top = math.max(left, -set.x), math.max(top, -set.y)
      right, bottom = math.max(right, set.x + set.w - w), math.max(bottom, set.y + set.h - h)
    end
  end
  return left, top, right, bottom
end

-- Tracks the group between server ticks, and gives the party grid's model and one for cells over the group window's
-- rows.
function party.tracker()
  local t = {}
  local rows = {}
  -- The names in rows, by party.key.
  local members = {}
  local leader = nil
  local open = false
  -- How many entities in view carry each name, each member's tags, and those arranged for the grid and for the group
  -- window's rows as last drawn, by party.key.
  local inView = {}
  local tags = {}
  local gridTags, rowTags = {}, {}
  -- How many open reads in a row each tagged member has been missing from, by party.key.
  local missing = {}

  -- Follows a player entering or leaving view.
  function t.near(name, isNear)
    if name == nil then
      return
    end
    local key = party.key(name)
    local seen = (inView[key] or 0) + (isNear and 1 or -1)
    inView[key] = seen > 0 and seen or nil
  end

  -- How many players the group had when it was last read, or nil for none.
  function t.size()
    return #rows > 0 and #rows or nil
  end

  -- Whether the group had a member with party.key key when it was last read.
  function t.inGroup(key)
    return members[key] == true
  end

  -- Takes each server tick's src/game/adapter groupReads. The last roster stays while the window is closed.
  function t.read(reads)
    open = reads.open
    if open then
      rows, members = reads.rows, {}
      for _, row in ipairs(rows) do
        members[party.key(row.name)] = true
      end
      leader = leaderOf(reads.title)
      -- A list read short for a tick, as while the client rebuilds its rows, keeps the tags; a member missing
      -- from LEFT_READS reads in a row has left.
      for key in pairs(tags) do
        local misses = (missing[key] or 0) + 1
        if members[key] then
          missing[key] = nil
        elseif misses >= party.LEFT_READS then
          tags[key], missing[key], gridTags[key], rowTags[key] = nil, nil, nil, nil
        else
          missing[key] = misses
        end
      end
    end
  end

  -- Gives a member of the roster a tag of 1 to MAX_TAG characters, or takes it off one who has it. Only memory holds
  -- tags.
  function t.toggleTag(name, tag)
    local key = party.key(name)
    tag = tag:match("^%s*(.-)%s*$")
    if not members[key] or #tag < 1 or #tag > party.MAX_TAG then
      return
    end
    local list, had = {}, false
    for _, each in ipairs(tags[key] or NO_TAGS) do
      if each == tag then
        had = true
      else
        list[#list + 1] = each
      end
    end
    if not had then
      list[#list + 1] = tag
    end
    tags[key] = #list > 0 and list or nil
    missing[key] = nil
  end

  function t.clearTags(name)
    tags[party.key(name)] = nil
  end

  -- A member's tags in the order given, read only.
  function t.tags(name)
    return tags[party.key(name)] or NO_TAGS
  end

  -- The tags of the member with key arranged on tier's w by h cell, kept in arranged until they or the settings
  -- change, or nil with none. With inside true they sit inside the cell whatever the tier's place for them.
  local function arrange(arranged, key, tier, w, h, labels, inside)
    local list = tags[key]
    if list == nil then
      arranged[key] = nil
      return nil
    end
    local last = arranged[key]
    local same = last ~= nil and last.list == list and last.cellW == w and last.cellH == h and last.labels == labels
    for field in pairs(party.TAG_DEFAULTS) do
      same = same and last[field] == tier[field]
    end
    if not same then
      last = { list = list, cellW = w, cellH = h, labels = labels }
      for field in pairs(party.TAG_DEFAULTS) do
        last[field] = tier[field]
      end
      local place = inside and tagplaces.inside(tier.tagPlace) or tier.tagPlace
      last.set = tagplaces.arrange(list, tier, place, w, h, labels)
      arranged[key] = last
    end
    return last.set
  end

  -- The cell of row, a member in the group window's list, with its number in format, or none for nil, and whether it
  -- is the player's own. away is what the group window says of a member who is offline or on another world, and far
  -- whether the member is away or out of view. fill, lifepoints and state are nil while the member's lifepoints are
  -- unknown, as an away member's are.
  local function cell(row, own, format)
    local key = party.key(row.name)
    local isSelf = own.name ~= nil and key == party.key(own.name)
    local away = not isSelf and open and row.status and util.plain(row.status) or nil
    local current, max = parse(row.lifepoints)
    if isSelf and own.lifepoints ~= nil then
      current, max = own.lifepoints, own.max or max
    elseif not open then
      current = nil
    end
    local known = current ~= nil and max ~= nil
    local c = {
      name = row.name,
      key = key,
      role = roleText(tags[key]),
      leader = key == leader and row.rank or nil,
      far = away ~= nil or not isSelf and (inView[key] or 0) == 0,
      away = away,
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

  -- The party grid. own is { name, lifepoints, max } for the player, and tiers holds settings as TIER_DEFAULTS by
  -- tier id. The cells across it fill fit, or for nil are as wide as their tier's. Returns { hidden = true } with
  -- nothing to show, else the model below. A full row or column starts the next.
  function t.model(own, tiers, fit)
    local tierID = party.tier(#rows)
    local tier = tiers[tierID]
    local raid = tierID == "raid"
    local oneLine = raid and tier.h < TWO_LINES
    local cellLabels = oneLine and "beside" or raid and "name" or "both"
    local cells = {}
    for index, row in ipairs(rows) do
      local c, isSelf = cell(row, own, not raid and tier.lifepoints or nil)
      if (tier.showSelf or not isSelf) and #cells < MAX_CELLS then
        c.row = index
        cells[#cells + 1] = c
      end
    end
    if #cells == 0 then
      return { hidden = true }
    end
    local cellW, gap = tier.w, party.GAP
    if fit ~= nil then
      cellW, gap = layout.fill(fit, layout.across(#cells, perLine(tier), tier.grow), gap, FILL)
    end
    for _, c in ipairs(cells) do
      c.tags = arrange(gridTags, c.key, tier, cellW, tier.h, cellLabels)
    end
    local boxW, boxH, most = 0, 0, MAX_CELLS
    for _, each in ipairs(party.TIERS) do
      local upTo, other = each.upTo or MAX_CELLS, tiers[each.id]
      local _, _, _, w, h = roomOf(other, upTo, other.w, party.GAP)
      boxW, boxH = math.max(boxW, w), math.max(boxH, h)
      most = each.id == tierID and upTo or most
    end
    local overL, overT, overR, overB = overhang(cells, cellW, tier.h)
    local along, lines, way, roomW, roomH = roomOf(tier, most, cellW, gap)
    local g = { count = #cells, max = most, per = along, grow = tier.grow, room = along, lines = lines, margin = 0 }
    g.x, g.y = way.x == "left" and boxW - roomW or 0, way.y == "up" and boxH - roomH or 0
    g.w, g.h, g.stepX, g.stepY, g.fitted = cellW, tier.h, cellW + gap, tier.h + party.GAP, fit ~= nil
    layout.cells(g)
    for i, c in ipairs(cells) do
      local x, y = layout.at(g, i)
      c.x, c.y = overL + x, overT + y
    end
    return {
      hidden = false,
      tier = tierID,
      -- Whether a cell holds its tags, name and icon on a single line.
      oneLine = oneLine,
      closed = not open,
      w = cellW,
      h = tier.h,
      -- Room for the largest grid any tier can reach, and for the shown one's tags.
      boxW = overL + math.max(g.originX + boxW, g.layerW) + overR,
      boxH = overT + math.max(g.originY + boxH, g.layerH) + overB,
      -- The shown cells' place in that room, and the room left of and over the grid for tags, which never move a
      -- cell.
      x = overL + g.originX + g.bounds.x,
      y = overT + g.originY + g.bounds.y,
      originX = overL + g.originX,
      originY = overT + g.originY,
      width = g.bounds.w,
      height = g.bounds.h,
      cells = cells,
    }
  end

  -- The same model with a cell over each of the group window's rows, for each row with a box in boxes,
  -- src/game/adapter's groupRowBoxes, less left and top, the layer's place on the screen. The player's own row and a
  -- large group's numbers stay, and every tag sits inside its cell.
  function t.rowModel(own, tiers, boxes, left, top)
    local tierID = party.tier(#rows)
    local tier = tiers[tierID]
    local cells, first = {}, nil
    for index, row in ipairs(rows) do
      local box = boxes[index]
      if box then
        first = first or box
        local c = cell(row, own, tier.lifepoints)
        c.row, c.x, c.y = index, box.x - left, box.y - top
        -- Tags outside a row would cover the next.
        c.tags = arrange(rowTags, c.key, tier, first.w, first.h, "both", true)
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
      tier = tierID,
      overRows = true,
      oneLine = false,
      closed = false,
      w = first.w,
      h = first.h,
      boxW = boxW,
      boxH = boxH,
      x = 0,
      y = 0,
      originX = 0,
      originY = 0,
      width = boxW,
      height = boxH,
      cells = cells,
    }
  end

  return t
end

return party
