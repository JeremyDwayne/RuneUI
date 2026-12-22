-- Builds the party grid's display model from the game's group window, the players in view, the tags the player
-- gives members and the saved tier settings. Pure: no client calls, so specs drive it with fake reads from
-- src/adapter's shape.
local frames = require("src/frames")
local tagplaces = require("src/tagplaces")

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
  duo = { w = 112, h = 45, columns = 2, rows = 2, showSelf = false },
  party = { w = 112, h = 45, columns = 5, rows = 5, showSelf = false },
  large = { w = 112, h = 40, columns = 4, rows = 7, showSelf = false },
  raid = { w = 92, h = 32, columns = 5, rows = 5, showSelf = true },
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
-- Where each tier's tags sit until the player changes them, as src/tagplaces arrange takes them: the place's id, "row"
-- or "column" growth, the tags in a line, how many show before the rest are counted, and their text size.
party.TAG_DEFAULTS = { tagPlace = "in7", tagGrow = "row", tagLine = 3, tagMost = 3, tagSize = 10 }
-- A cell's labels in the order the Party page's Labels tab lists them, each with its id, name and default src/labels
-- setting. In a Raid cell's one line the name keeps the line's height wherever it is placed.
local function label(id, title, place)
  return { id = id, label = title, default = { on = true, place = place, x = 0, y = 0, size = "hud", colour = "hud" } }
end
party.LABELS = { label("name", "Name", 2), label("number", "Number", 8) }

-- Each of tier id's labels' default setting by id, in new tables. A Raid cell's name starts at the left over its tags.
function party.defaultLabels(id)
  local out = {}
  for _, def in ipairs(party.LABELS) do
    local setting = {}
    for field, value in pairs(def.default) do
      setting[field] = value
    end
    out[def.id] = setting
  end
  if id == "raid" then
    out.name.place = 1
  end
  return out
end

for id, tier in pairs(party.TIER_DEFAULTS) do
  for _, defaults in ipairs({ party.GRID_DEFAULTS, party.LOOK_DEFAULTS, party.TAG_DEFAULTS }) do
    for field, value in pairs(defaults) do
      tier[field] = value
    end
  end
  tier.labels = party.defaultLabels(id)
  -- Every size fills columns, a raid's cells with their tags at the bottom left and the rest with them stacked left of
  -- each.
  tier.fill = "columns"
  if id ~= "raid" then
    tier.tagPlace, tier.tagGrow = "left2", "column"
  end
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

-- Takes each cell of model, a tracker's of tier, that does not fit whole with its tags in w by h beside those before it
-- out of the model, but never the first. Returns the box of those left with their tags, { x, y, w, h } in the model's
-- box.
function party.fitCells(model, tier, w, h)
  local cells = {}
  local left, top, right, bottom = math.huge, math.huge, -math.huge, -math.huge
  for _, c in ipairs(model.cells) do
    local set = c.tags or { x = 0, y = 0, w = tier.w, h = tier.h }
    local l, t = math.min(left, c.x, c.x + set.x), math.min(top, c.y, c.y + set.y)
    local r = math.max(right, c.x + tier.w, c.x + set.x + set.w)
    local b = math.max(bottom, c.y + tier.h, c.y + set.y + set.h)
    if #cells == 0 or r - l <= w and b - t <= h then
      cells[#cells + 1] = c
      left, top, right, bottom = l, t, r, b
    end
  end
  model.cells = cells
  return { x = left, y = top, w = right - left, h = bottom - top }
end

-- Tracks the group between server ticks.
-- - near(name, isNear) follows a player entering or leaving view.
-- - read(reads) takes each tick's src/adapter groupReads, keeping the last roster while the window is closed.
-- - toggleTag(name, tag) gives a member of that roster a tag of 1 to MAX_TAG characters, or takes it off one who has
--   it. clearTags(name) takes them all off, and tags(name) lists them in the order given, read only. Tags live only in
--   memory: read drops those of a member missing from LEFT_READS open reads in a row.
-- - model(own, tiers) returns the grid: own is { name, lifepoints, max } for the player, tiers is { [tier id] =
--   settings } as TIER_DEFAULTS. The model is { hidden } with nothing to show, else { tier, oneLine, closed, w, h,
--   boxW, boxH, x, y, originX, originY, width, height, cells }: boxW by boxH fits the largest grid any tier can reach
--   with room for the shown one's tags, x, y, width and height are the shown cells' box inside it, and originX and
--   originY that room left of and over them. Tags never move a cell or widen that box. cells is a list of { name, row,
--   x, y, tags, role, leader, fill, text, state, far, lifepoints }: row is the member's place in the group window's
--   list, tags their src/tagplaces arrange set, the same table until one changes, or nil with none, fill is nil for a
--   member whose lifepoints are unknown, text is nil in a Raid cell, state is "low", "dead" or nil, leader is the rank
--   sprite of the group's leader, and role and lifepoints are the hover's lines. oneLine says whether a cell holds its
--   tags, name and icon on a single line. No member is left out: a full row or column starts the next.
-- - rowModel(own, tiers, boxes, left, top) gives the same model with a cell over each of the group window's rows, whose
--   tags all sit inside the cells.
function party.tracker()
  local t = {}
  local rows = {}
  local leader = nil
  local open = false
  -- How many entities in view carry each name, each member's tags, and those arranged for the grid and for the group
  -- window's rows as last drawn, by party.key.
  local inView = {}
  local tags = {}
  local gridTags, rowTags = {}, {}
  -- How many open reads in a row each tagged member has been missing from, by party.key.
  local missing = {}

  function t.near(name, isNear)
    if name == nil then
      return
    end
    local key = party.key(name)
    local seen = (inView[key] or 0) + (isNear and 1 or -1)
    inView[key] = seen > 0 and seen or nil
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
          tags[key], missing[key], gridTags[key], rowTags[key] = nil, nil, nil, nil
        else
          missing[key] = misses
        end
      end
    end
  end

  function t.toggleTag(name, tag)
    local key = party.key(name)
    tag = tag:match("^%s*(.-)%s*$")
    if not inRoster(key) or #tag < 1 or #tag > party.MAX_TAG then
      return
    end
    local list, held = {}, false
    for _, each in ipairs(tags[key] or NO_TAGS) do
      if each == tag then
        held = true
      else
        list[#list + 1] = each
      end
    end
    if not held then
      list[#list + 1] = tag
    end
    tags[key] = #list > 0 and list or nil
    missing[key] = nil
  end

  function t.clearTags(name)
    tags[party.key(name)] = nil
  end

  function t.tags(name)
    return tags[party.key(name)] or NO_TAGS
  end

  -- The tags of the member with key arranged on tier's w by h cell, kept in arranged until they or the settings change,
  -- or nil with none. The ones over the group window's rows sit inside, as tags outside would cover the next row.
  local function arrange(arranged, key, tier, w, h, labels)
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
      local place = arranged == rowTags and tagplaces.inside(tier.tagPlace) or tier.tagPlace
      last.set = tagplaces.arrange(list, tier, place, w, h, labels)
      arranged[key] = last
    end
    return last.set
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
    local c = {
      name = row.name,
      key = key,
      role = roleText(tags[key]),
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

  -- The width and height of count cells of tier, filled as it says, and the cells in a line.
  local function extent(tier, count)
    local w, h, byRows = tier.w, tier.h, tier.fill == "rows"
    local perLine = byRows and tier.columns or tier.rows
    local along = math.min(perLine, count)
    local lines = (count - 1) // perLine + 1
    local across, down = byRows and along or lines, byRows and lines or along
    return across * (w + party.GAP) - party.GAP, down * (h + party.GAP) - party.GAP, perLine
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

  function t.model(own, tiers)
    local id = party.tier(#rows)
    local tier = tiers[id]
    local raid = id == "raid"
    local oneLine = raid and tier.h < TWO_LINES
    local cellLabels = oneLine and "beside" or raid and "name" or "both"
    local cells = {}
    for index, row in ipairs(rows) do
      local c, isSelf = cell(row, own, not raid and tier.lifepoints or nil)
      if (tier.showSelf or not isSelf) and #cells < party.MAX_CELLS then
        c.row = index
        c.tags = arrange(gridTags, c.key, tier, tier.w, tier.h, cellLabels)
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
    local overL, overT, overR, overB = overhang(cells, tier.w, tier.h)
    local width, height, perLine = extent(tier, #cells)
    local byRows = tier.fill == "rows"
    local left, up = tier.growX == "left", tier.growY == "up"
    for i, c in ipairs(cells) do
      local along, line = (i - 1) % perLine, (i - 1) // perLine
      local x = (byRows and along or line) * (tier.w + party.GAP)
      local y = (byRows and line or along) * (tier.h + party.GAP)
      c.x = overL + (left and boxW - x - tier.w or x)
      c.y = overT + (up and boxH - y - tier.h or y)
    end
    return {
      hidden = false,
      tier = id,
      oneLine = oneLine,
      closed = not open,
      w = tier.w,
      h = tier.h,
      boxW = overL + boxW + overR,
      boxH = overT + boxH + overB,
      x = overL + (left and boxW - width or 0),
      y = overT + (up and boxH - height or 0),
      originX = overL,
      originY = overT,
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
    local tier = tiers[id]
    local cells, first = {}, nil
    for index, row in ipairs(rows) do
      local box = boxes[index]
      if box then
        first = first or box
        local c = cell(row, own, tier.lifepoints)
        c.row, c.x, c.y = index, box.x - left, box.y - top
        c.tags = arrange(rowTags, c.key, tier, first.w, first.h, "both")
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
