-- Turns the one resource bar element of earlier versions into the src/settings/bardefs bars: their sizes, colours and
-- text from the appearance, and anchors that draw each where the old element drew it, with whatever was anchored to
-- it. The old element held, from its bar out, the global cooldown on the side that faced the nearest cooldown bar,
-- then a row per stack and a bar each for the familiar's lifepoints and special move points. Pure: reads and writes
-- go through a store with get(key) and set(key, table), so specs use a fake.
local layout = require("src/lib/layout")
local savedappearance = require("src/settings/savedappearance")
local savedcooldownbars = require("src/settings/savedcooldownbars")
local savedlayout = require("src/settings/savedlayout")
local savedresourcebars = require("src/settings/savedresourcebars")
local util = require("src/lib/util")

local barupgrade = {}

local tableOr = util.tableOr

-- The old element: its bar's top inside its layer, the room it kept for the global cooldown, a row's height with its
-- gap, a familiar bar's, and the gap between two of its parts, or from the global cooldown to a row.
local BAR_Y = 71
local STRIP_ROOM = 9
local ROW = 10
local FAMILIAR = 16
local GAP = 2
local ROW_GAP = 4
local ROWS = { "souls", "necrosis", "bloodlust" }
local FAMILIARS = { "familiarLife", "familiarPoints" }
-- The rows drawn while the side of the global cooldown is worked out: a necromancer's.
local ROWS_SHOWN = 2
-- The global cooldown turned to the other side only for a cooldown bar nearer by this much.
local SWAY = 2 * STRIP_ROOM
-- Anchors a profile had when it saved none for the element.
local ANCHORS = {
  resource = { target = "rotation", side = "bottom", align = "center", gap = 0, offset = 0 },
  castbar = { target = "resource", side = "bottom", align = "center", gap = 0, offset = 0 },
}

-- A saved height, or nil when it is not a number, which leaves the height src/settings/savedupgrade kept.
local function height(value)
  return type(value) == "number" and value or nil
end

-- Saves each bar's settings from the old appearance fields over those already saved, malformed ones included, which
-- src/settings/savedresourcebars drops.
local function saveBars(store, old)
  local bars = {
    resource = { width = old.barWidth, height = height(old.barHeight) },
    castbar = {
      match = old.castMatchWidth,
      width = old.castWidth,
      height = height(old.castHeight),
      colour = old.castColour,
      font = old.castFont,
      textSize = old.castTextSize,
    },
    familiarLife = { on = old.familiarLife },
    familiarPoints = { on = old.familiarPoints },
  }
  if old.spenders == "player" then
    local width = savedappearance.load(store).appearance().playerWidth
    for _, name in ipairs(ROWS) do
      bars[name] = { match = false, width = width }
    end
  end
  local saved = tableOr(store.get(savedresourcebars.KEY))
  for name, bar in pairs(bars) do
    local into = tableOr(saved[name])
    for field, value in pairs(bar) do
      into[field] = value
    end
    saved[name] = into
  end
  store.set(savedresourcebars.KEY, saved)
end

-- The layout as the old version read it: src/settings/savedlayout's functions over the saved anchors with the old
-- defaults.
local function oldLayout(store, windowHeight, windowWidth)
  local saved, places = store.get("anchors"), tableOr(store.get("layout"))
  local anchors = util.copy(type(saved) == "table" and saved or savedlayout.DEFAULT_ANCHORS)
  for name, anchor in pairs(ANCHORS) do
    if type(saved) ~= "table" or saved[name] == nil and places[name] == nil then
      anchors[name] = anchor
    end
  end
  return savedlayout.load({
    get = function(key)
      if key == "anchors" then
        return anchors
      end
      return store.get(key)
    end,
  }, windowHeight, windowWidth)
end

-- The side of the old bar, "top" or "bottom", the global cooldown was on: the one facing the cooldown bar nearest it.
local function stripSide(store, places, spenders)
  local look = savedappearance.load(store).appearance()
  local bars = savedresourcebars.load(store).resourceBars()
  local cooldownBars = savedcooldownbars.load(store)
  local rows = ROWS_SHOWN * ROW
  local extra = spenders == "player" and 0 or rows
  for _, name in ipairs(FAMILIARS) do
    extra = extra + (bars[name].on and FAMILIAR or 0)
  end
  local bar = bars.resource
  local cast, matched = bars.castbar, tableOr(tableOr(store.get(savedresourcebars.KEY)).castbar).match ~= false
  local bounds = {
    player = { x = 0, y = 0, w = look.playerWidth, h = look.playerHeight + (spenders == "player" and rows or 0) },
    target = { x = 0, y = 0, w = look.targetWidth, h = look.targetHeight },
    resource = {
      x = 0,
      y = BAR_Y - STRIP_ROOM - (spenders == "above" and extra or 0),
      w = bar.width,
      h = bar.height + extra + STRIP_ROOM,
    },
    castbar = { x = 0, y = 0, w = matched and bar.width or cast.width, h = cast.height },
  }
  for _, name in ipairs(cooldownBars.cooldownBarNames()) do
    local record = cooldownBars.cooldownBar(name)
    local count = #cooldownBars.barAbilities(name, "necromancy")
    bounds[name] = layout.grid(count, record.size, record.gap, record.perRow, record.grow, layout.BASE_TILES).bounds
  end
  local resolved = layout.resolve(places.positions(), places.anchors(), bounds)
  local barX = resolved.resource.x + bar.width / 2
  local barY = resolved.resource.y + BAR_Y + bar.height / 2
  local top, bottom = math.huge, math.huge
  for _, name in ipairs(cooldownBars.cooldownBarNames()) do
    local r = layout.rect(resolved[name], bounds[name])
    if r.w > 0 then
      local dx, dy = r.x + r.w / 2 - barX, r.y + r.h / 2 - barY
      local distance = math.sqrt(dx * dx + dy * dy)
      if dy < 0 then
        top = math.min(top, distance)
      else
        bottom = math.min(bottom, distance)
      end
    end
  end
  return bottom + SWAY < top and "bottom" or "top"
end

-- The bars that took the old element's place, top to bottom.
local function stackOrder(spenders, strip)
  local order = {}
  local function add(names)
    for _, name in ipairs(names) do
      order[#order + 1] = name
    end
  end
  local above = spenders == "above"
  if above then
    add(FAMILIARS)
    add(ROWS)
  end
  add(strip == "top" and { "globalbar", "resource" } or { "resource", "globalbar" })
  if not above then
    if spenders ~= "player" then
      add(ROWS)
    end
    add(FAMILIARS)
  end
  return order
end

local function anchorTo(target, side, align, gap)
  return { target = target, side = side, align = align, gap = gap, offset = 0 }
end

-- The gap between two neighbours of a stackOrder.
local function gapBetween(a, b)
  if a == "globalbar" and b ~= "resource" or b == "globalbar" and a ~= "resource" then
    return ROW_GAP
  end
  return GAP
end

-- Re-anchors anchors, in place, from the old element to order, the bars that take its place.
local function reanchor(anchors, order, strip)
  local first, last = order[1], order[#order]
  -- The room the old bounds kept past the global cooldown, when it is the outermost bar.
  local topRoom = first == "globalbar" and GAP or 0
  local bottomRoom = last == "globalbar" and GAP or 0
  -- How far the bar sat from the old bounds' top, bottom and middle while no row or familiar showed.
  local above = strip == "top" and STRIP_ROOM or 0
  local shifts = { top = above, bottom = above - STRIP_ROOM, center = (2 * above - STRIP_ROOM) // 2 }

  for _, anchor in pairs(anchors) do
    if anchor.target == "resource" then
      if anchor.side == "top" then
        anchor.target, anchor.gap = first, anchor.gap + topRoom
      elseif anchor.side == "bottom" then
        anchor.target, anchor.gap = last, anchor.gap + bottomRoom
      elseif anchor.align == "top" then
        anchor.target, anchor.offset = first, anchor.offset - topRoom
      elseif anchor.align == "bottom" then
        anchor.target, anchor.offset = last, anchor.offset + bottomRoom
      else
        anchor.offset = anchor.offset - shifts.center
      end
    end
  end

  -- The bar that takes the old element's own anchor, which the rest hang from in both directions.
  local anchor = anchors.resource
  local start, align = "resource", "center"
  if anchor ~= nil then
    if anchor.side == "bottom" then
      start, align, anchor.gap = first, anchor.align, anchor.gap + topRoom
    elseif anchor.side == "top" then
      start, align, anchor.gap = last, anchor.align, anchor.gap + bottomRoom
    else
      anchor.offset = anchor.offset + shifts[anchor.align]
    end
  end
  anchors.resource = nil
  anchors[start] = anchor
  local at = 1
  while order[at] ~= start do
    at = at + 1
  end
  for i = at + 1, #order do
    anchors[order[i]] = anchorTo(order[i - 1], "bottom", align, gapBetween(order[i - 1], order[i]))
  end
  for i = at - 1, 1, -1 do
    anchors[order[i]] = anchorTo(order[i + 1], "top", align, gapBetween(order[i], order[i + 1]))
  end
end

-- Hangs the stack rows under the player frame, and what hung under the frame under them.
local function underPlayer(anchors)
  for _, anchor in pairs(anchors) do
    if anchor.target == "player" and anchor.side == "bottom" then
      anchor.target = ROWS[#ROWS]
    end
  end
  local over = "player"
  for _, name in ipairs(ROWS) do
    anchors[name] = anchorTo(over, "bottom", "left", GAP)
    over = name
  end
end

-- Upgrades the profile store holds, in a game window windowHeight by windowWidth.
function barupgrade.run(store, windowHeight, windowWidth)
  local old = tableOr(store.get("appearance"))
  saveBars(store, old)
  local places = oldLayout(store, windowHeight, windowWidth)
  local strip = stripSide(store, places, old.spenders)
  local moved = old.spenders == "above" or old.spenders == "player"
  if type(store.get("anchors")) ~= "table" and not moved and strip == "top" then
    -- The default places are the same.
    return
  end
  local anchors = places.anchors()
  for _, names in ipairs({ ROWS, FAMILIARS, { "globalbar" } }) do
    for _, name in ipairs(names) do
      anchors[name] = nil
    end
  end
  reanchor(anchors, stackOrder(old.spenders, strip), strip)
  if old.spenders == "player" then
    underPlayer(anchors)
  end
  store.set("anchors", anchors)
  local positions = tableOr(store.get("layout"))
  local at = positions.resource
  if type(at) == "table" and type(at.y) == "number" then
    at.y = at.y + BAR_Y
    store.set("layout", positions)
  end
end

return barupgrade
