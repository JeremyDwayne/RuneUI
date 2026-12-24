-- The bars along one edge of a cooldown tile: one for each charge of its ability, one for its spender's stacks, and one
-- that empties as its buff runs. parts is the src/elements/cooldowntile, and parts.barEdge the edge, "top", "bottom",
-- "left" or "right". Each bar is built the first time its tile shows one.
local tilebars = {}

local bardefs = require("src/settings/bardefs")
local draw = require("src/ui/draw")
local highlight = require("src/elements/highlight")
local icontile = require("src/elements/icontile")
local set = draw.set
local pos = draw.pos
local rect = draw.rect
local addPart = icontile.add
local COLOURS = draw.COLOURS

-- How deep a bar is, a stacks bar while any of it holds a whole cast, and a buff's, whose fill is inset 1 px.
tilebars.DEPTH = 3
tilebars.LIT = 5
tilebars.DRAIN = 5
-- The pixels between the bars of two charges, and what shows of a bar where it is not full.
local CHARGE_GAP = 2
local CHARGE_TRACK = 0x5a5a5a

-- Builds a tile's borders, before the first of the bars along its edge, which draw over them.
local function buildBorders(parts)
  highlight.canvas(parts, "ready")
  highlight.canvas(parts, "run")
end

-- Builds the bar of each charge an ability can have, over one dark strip along a tile's edge.
local function buildCharges(parts)
  buildBorders(parts)
  local layer = parts.layer
  parts.chargeStrip = addPart(parts, rect(layer, COLOURS.border, 0, 0, 0, 0))
  parts.charges = {}
  for i = 1, 2 do
    local track = addPart(parts, rect(layer, CHARGE_TRACK, 0, 0, 0, 0))
    parts.charges[i] = { track = track, fill = addPart(parts, rect(layer, COLOURS.highlight, 0, 0, 0, 0)) }
  end
end

-- Builds the bar of a spender's stacks along a tile's edge.
local function buildBar(parts)
  buildBorders(parts)
  local layer = parts.layer
  parts.track = addPart(parts, rect(layer, COLOURS.border, 0, 0, 0, 0))
  parts.fill = addPart(parts, rect(layer, COLOURS.highlight, 0, 0, 0, 0))
  parts.gold = addPart(parts, rect(layer, COLOURS.highlight, 0, 0, 0, 0))
  parts.notchEdge = addPart(parts, rect(layer, COLOURS.border, 0, 0, 0, 0))
  parts.notch = addPart(parts, rect(layer, COLOURS.highlight, 0, 0, 0, 0))
  parts.bar = { parts.track, parts.fill, parts.gold, parts.notchEdge, parts.notch }
end

-- Puts part, a piece of a bar deep pixels deep, along the edge parts' bars are on, from pixels along it and long long,
-- off pixels in from it. A bar on the left or right runs up from the bottom.
local function along(parts, part, from, long, deep, off)
  local edge, side = parts.barEdge, parts.side
  local far = (edge == "bottom" or edge == "right") and side - deep - off or off
  if edge == "top" or edge == "bottom" then
    pos(part, parts.left + from, parts.top + far)
    draw.size(part, long, deep)
  else
    pos(part, parts.left + far, parts.top + side - from - long)
    draw.size(part, deep, long)
  end
end

-- Where the bar of charge i of count starts along a tile and how long it is full, the last taking what is left over.
local function chargeSpan(parts, i, count)
  local w = parts.side
  local each = (w - CHARGE_GAP * (count - 1)) // count
  local from = (i - 1) * (each + CHARGE_GAP)
  return from, i == count and w - from or each
end

-- Fills the bar of charge i of charges, a src/track/cooldowns tile's, as far as it is since seconds after the server
-- tick they were read at.
local function fillCharge(parts, charges, i, since)
  local from, full = chargeSpan(parts, i, #charges)
  local done = 1 - (charges[i].remaining - since) / charges[i].length
  along(parts, parts.charges[i].fill, from, math.floor(full * clamp(done, 0, 1)), tilebars.DEPTH, 0)
end

-- Draws a white bar for each charge of a tile's ability one after another along its edge, full for one ready to use
-- and filling for one on its way back, or hides them for nil. Returns their depth, 0 with none.
function tilebars.charges(parts, charges, since)
  parts.charging = nil
  if charges == nil and parts.charges == nil then
    return 0
  end
  if parts.charges == nil then
    buildCharges(parts)
  end
  local count = charges and #charges or 0
  set(parts.chargeStrip, "hidden", count == 0)
  for i, bar in ipairs(parts.charges) do
    set(bar.track, "hidden", i > count)
    set(bar.fill, "hidden", i > count)
  end
  if count == 0 then
    return 0
  end
  along(parts, parts.chargeStrip, 0, parts.side, tilebars.DEPTH, 0)
  for i, charge in ipairs(charges) do
    local from, full = chargeSpan(parts, i, count)
    along(parts, parts.charges[i].track, from, full, tilebars.DEPTH, 0)
    fillCharge(parts, charges, i, since)
    if charge.remaining > 0 then
      parts.charging = charges
    end
  end
  return tilebars.DEPTH
end

-- Draws the bar of a spender's stacks along its tile's edge, in its row colour with whole casts in the next hit
-- highlight's colour and a notch at one cast. Returns the bar's depth, 0 with none.
function tilebars.stacks(parts, stacks, look)
  if stacks == nil then
    if parts.bar ~= nil then
      draw.hideAll(parts.bar, true)
    end
    return 0
  end
  if parts.bar == nil then
    buildBar(parts)
  end
  local w, notch = parts.side, stacks.notch
  local h = stacks.gold > 0 and tilebars.LIT or tilebars.DEPTH
  set(parts.track, "hidden", false)
  set(parts.fill, "hidden", false)
  set(parts.gold, "hidden", stacks.gold == 0)
  set(parts.notchEdge, "hidden", notch == nil)
  set(parts.notch, "hidden", notch == nil)
  along(parts, parts.track, 0, w, h, 0)
  set(parts.fill, "rgb", bardefs.BY_NAME[stacks.key].rgb)
  along(parts, parts.fill, 0, w * stacks.count // stacks.max, h, 0)
  if stacks.gold > 0 then
    set(parts.gold, "rgb", look.highlights.next.rgb)
    along(parts, parts.gold, 0, w * stacks.gold // stacks.max, h, 0)
  end
  if notch ~= nil then
    local at = w * notch // stacks.max - 1
    along(parts, parts.notchEdge, at - 1, 4, h, 0)
    along(parts, parts.notch, at, 2, h, 0)
  end
  return h
end

-- Shows the bar along a tile's edge that empties as its buff runs, share of it full in rgb, or hides it for nil.
function tilebars.drain(parts, share, rgb)
  if parts.drainFill == nil then
    return
  end
  set(parts.drainTrack, "hidden", share == nil)
  set(parts.drainFill, "hidden", share == nil)
  if share ~= nil then
    along(parts, parts.drainTrack, 0, parts.side, tilebars.DRAIN, 0)
    set(parts.drainFill, "rgb", rgb)
    along(parts, parts.drainFill, 1, math.floor((parts.side - 2) * clamp(share, 0, 1)), tilebars.DRAIN - 2, 1)
  end
end

-- Builds the bar tilebars.drain shows, before the time that draws over it.
function tilebars.buildDrain(parts)
  if parts.drainFill == nil then
    buildBorders(parts)
    parts.drainTrack = addPart(parts, rect(parts.layer, COLOURS.border, 0, 0, 0, 0))
    parts.drainFill = addPart(parts, rect(parts.layer, COLOURS.highlight, 0, 0, 0, 0))
  end
end

-- Moves the bars of charges on their way back on to since seconds after the server tick.
function tilebars.step(parts, since)
  for i in ipairs(parts.charging) do
    fillCharge(parts, parts.charging, i, since)
  end
end

return tilebars
