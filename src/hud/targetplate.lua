-- The target's nameplate: its name and the health it has left on a bar, with the debuffs tracked on it over or under
-- the bar. The game draws no health bar over the target while it keeps its target panel there, so this stands in for
-- that panel while RuneUI hides it. Once the player gives the panel a window of its own the game draws a bar again, and
-- this hides.
local bossnames = require("src/track/bossnames")
local draw = require("src/ui/draw")
local frames = require("src/track/frames")
local hudparts = require("src/elements/hudparts")
local icontile = require("src/elements/icontile")
local labels = require("src/settings/labels")
local timerbars = require("src/settings/timerbars")
local view = require("src/elements/view")

local targetplate = {}

local set = draw.set

-- The bar's width, the game panel's own, how much taller than its text it is, and the width of "100%" as a share of its
-- text size in the widest HUD font.
targetplate.W = 200
local TEXT_ROOM = 9
local PERCENT_SHARE = 3.2
-- The space between the bar and the icons.
local ICON_GAP = 3
-- The way a row of icons runs from the end it starts at, and rows stack away from the bar, as src/lib/grows ids say.
local RUNS = { left = "right", center = "center", right = "left" }
local STACKS = { top = "up", bottom = "down" }
-- The line round the bar and the darker one outside it, as canvas colours.
local LINE, SHADE = draw.opaque(0xa6a6a6), draw.opaque(0x000000)

-- The icons show no tooltip, as the cursor is on the target through a fight and Shift is part of many keybinds.
local function nothing() end
local NO_HOVER = { add = nothing, clear = nothing }
local NO_TOOLTIP = {
  hide = nothing,
  hover = function()
    return NO_HOVER
  end,
}
local NONE = {}

-- Draws the light line on canvas round a w by h box, with its corners cut, inside the dark one.
local function paintEdge(canvas, w, h)
  canvas:Clear()
  for inset, rgba in ipairs({ SHADE, LINE }) do
    local at, corner = inset - 1, inset == 1 and 2 or 1
    local from = at + 2
    canvas:AddRectangle(from, at, w - 2 * from, 1, rgba)
    canvas:AddRectangle(from, h - 1 - at, w - 2 * from, 1, rgba)
    canvas:AddRectangle(at, from, 1, h - 2 * from, rgba)
    canvas:AddRectangle(w - 1 - at, from, 1, h - 2 * from, rgba)
    for _, x in ipairs({ at + 1, w - 1 - at - corner }) do
      for _, y in ipairs({ at + 1, h - 1 - at - corner }) do
        canvas:AddRectangle(x, y, corner, corner, rgba)
      end
    end
  end
end

-- The nameplate on root, hidden until there is a target. deps: { saved = src/settings/settings, on and hides = the
-- src/data/modules tables main.lua refills, info(sprite) naming an icon, place = src/game/adapter's targetPlace,
-- cover = src/hud/nameplates' cover }.
function targetplate.create(root, deps)
  local saved, on, hides = deps.saved, deps.on, deps.hides
  local layer = draw.span(root)
  set(layer, "hidden", true)
  local box = draw.new(ui.Layer, layer)
  local bar = view.targetFrame(box)
  draw.pos(bar.layer, 1, 1)
  local edge = draw.new(ui.Canvas, box)
  local icons = view.auraRow(layer, view.AURA_STYLES.targetDebuffs, NO_TOOLTIP, deps.info, nil, function(sprite)
    return saved.auraIcon(sprite)
  end)
  local p = { layer = layer }
  -- Whether there is a target to show, the name of a target that this or the game's own panel names, and what the bar
  -- and the icons draw by.
  local live, name = false, nil
  local model = { hidden = true }
  local shape = { show = "icons" }
  local look, points, height
  -- Where the icons go, as a look's plates.debuffs says, and how far from the bar, clear of a border outside them.
  local spot
  local gap = ICON_GAP

  -- name as the bar shows it: a boss by its short name while the look asks, as src/hud/nameplates does, or where its
  -- own does not fit nameW, and cut where that does not either.
  local function fitted(nameW)
    if not look.plates.shortNames and labels.cut(name, nameW, points) == name then
      return name
    end
    return labels.cut(bossnames.short(name), nameW, points)
  end

  -- Shows a src/track/frames target model, or hides the nameplate for one that is hidden.
  function p.update(target)
    live = on.targetPlate and hides.targetPanel and not target.hidden
    name = (live or not (hides.targetPanel or target.hidden)) and target.name or nil
    model.hidden = not live
    if live then
      model.id, model.fill = target.id, target.fill
      model.valueText = frames.lifepointsText(look.plates.health, target.lifepoints, target.percent, target.max)
      model.name = fitted(bar.fit(target.id, model.valueText))
    else
      set(layer, "hidden", true)
      if name == nil then
        deps.cover(nil)
      end
    end
    bar.update(model)
  end

  -- Shows src/track/auras models of the target's debuffs as the Target debuffs row draws them, but always as icons
  -- where the look puts them. timers is that row's src/settings/timerbars record, and bars draws each one's time under
  -- it.
  function p.debuffs(models, bars, timers)
    shape.background, shape.border = timers.background, timers.border
    gap = ICON_GAP + icontile.reach(timerbars.tile(timers, "border"), look.auras.targetDebuffs.size)
    icons.update(live and models or NONE, bars, shape)
  end

  -- Takes a src/settings/style look: the target frame's colours, with the labels at their own places on this bar.
  function p.setLook(newLook)
    if newLook == look then
      return
    end
    look = newLook
    spot = look.plates.debuffs
    shape.iconGrow, shape.iconsPer = RUNS[spot.align] .. STACKS[spot.side], spot.per
    local own = {}
    for field, value in pairs(look) do
      own[field] = value
    end
    own.border, own.labels = "none", hudparts.DEFAULT_LOOK.labels
    points = labels.points(own.labels.targetName, own, "body")
    height = points + TEXT_ROOM
    local percentW = math.ceil(points * PERCENT_SHARE)
    own.frames = { target = { width = targetplate.W - 2, height = height - 2, value = percentW } }
    bar.setLook(own)
    icons.setLook(look)
    draw.size(box, targetplate.W, height)
    draw.size(edge, targetplate.W, height)
    paintEdge(edge, targetplate.W, height)
  end

  -- Moves the health on by seconds, each logic tick, doing nothing while it is still.
  p.ease = bar.ease

  -- Keeps the nameplate where the game has its panel, on every rendered frame, since the panel follows the target, and
  -- the target's name out of the names over heads. Reads nothing while neither shows.
  function p.follow()
    if name == nil then
      return
    end
    local x, y = deps.place()
    deps.cover(x and name, x, y)
    set(layer, "hidden", x == nil or not live)
    if x == nil or not live then
      return
    end
    local left, top = x - targetplate.W // 2, y - height
    draw.pos(box, left, top)
    local b, o = icons.bounds, icons.origin
    local iconsX, iconsY = x - b.w // 2, y + gap
    if spot.align ~= "center" then
      iconsX = spot.align == "left" and left or left + targetplate.W - b.w
    end
    if spot.side == "top" then
      iconsY = top - gap - b.h
    end
    draw.pos(icons.layer, iconsX - b.x - o.x, iconsY - b.y - o.y)
  end

  p.setLook(hudparts.DEFAULT_LOOK)
  return p
end

return targetplate
