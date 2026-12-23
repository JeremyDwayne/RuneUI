-- The target's nameplate: its name and the health it has left on a bar, with the debuffs tracked on it above. The game
-- draws no health bar over the target while it keeps its target panel there, so this stands in for that panel while
-- RuneUI hides it. Once the player gives the panel a window of its own the game draws a bar again, and this hides.
local bossnames = require("src/track/bossnames")
local draw = require("src/ui/draw")
local hudparts = require("src/elements/hudparts")
local labels = require("src/settings/labels")
local unitframe = require("src/elements/unitframe")
local view = require("src/elements/view")

local targetplate = {}

local set = draw.set

-- The bar's width, the game panel's own, how much taller than its text it is, and the room its percent takes.
targetplate.W = 200
local TEXT_ROOM = 9
local PERCENT_W = 40
local NAME_W = targetplate.W - 2 - PERCENT_W - unitframe.VALUE_GAP
-- The space between the bar and the icons over it, and the most icons shown.
local ICON_GAP = 3
local MAX_ICONS = 10
-- The line round the bar and the darker one outside it, as canvas colours.
local LINE, SHADE = draw.opaque(0xa6a6a6), draw.opaque(0x000000)

-- The Target debuffs row's entry in src/data/aurarows, with its icons gathered over the middle of the bar.
local ROW = { align = "centre" }
for field, value in pairs(view.AURA_STYLES.targetDebuffs) do
  ROW[field] = ROW[field] or value
end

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
  local bar = view.targetFrame(box, PERCENT_W)
  draw.pos(bar.layer, 1, 1)
  local edge = draw.new(ui.Canvas, box)
  local icons = view.auraRow(layer, ROW, NO_TOOLTIP, deps.info, nil, function(sprite)
    return saved.auraIcon(sprite)
  end)
  local p = { layer = layer }
  -- Whether there is a target to show, its name, and what the bar and the icons draw by.
  local live, name = false, nil
  local model = { hidden = true }
  local shape = { show = "icons", iconGrow = "default", iconsPer = MAX_ICONS }
  local look, points, height

  -- name as it fits the bar: whole, else a boss's short name, else cut.
  local function fitted()
    if labels.cut(name, NAME_W, points) == name then
      return name
    end
    return labels.cut(bossnames.short(name), NAME_W, points)
  end

  -- Shows a src/track/frames target model, or hides the nameplate for one that is hidden.
  function p.update(target)
    live = on.targetPlate and hides.targetPanel and not target.hidden
    model.hidden = not live
    if live then
      name = target.name
      model.id, model.fill, model.name, model.valueText = target.id, target.fill, fitted(), target.percent or ""
    else
      set(layer, "hidden", true)
      deps.cover(nil)
    end
    bar.update(model)
  end

  -- Shows src/track/auras models of the target's debuffs as the Target debuffs row draws them, but always as icons in
  -- one line. timers is that row's src/settings/timerbars record, and bars draws each one's time under it.
  function p.debuffs(models, bars, timers)
    shape.background, shape.border = timers.background, timers.border
    icons.update(live and models or NONE, bars, shape)
  end

  -- Takes a src/settings/style look: the target frame's colours, with the labels at their own places on this bar.
  function p.setLook(newLook)
    if newLook == look then
      return
    end
    look = newLook
    local own = {}
    for field, value in pairs(look) do
      own[field] = value
    end
    own.border, own.labels = "none", hudparts.DEFAULT_LOOK.labels
    points = labels.points(own.labels.targetName, own, "body")
    height = points + TEXT_ROOM
    own.frames = { target = { width = targetplate.W - 2, height = height - 2 } }
    bar.setLook(own)
    icons.setLook(look)
    draw.size(box, targetplate.W, height)
    draw.size(edge, targetplate.W, height)
    paintEdge(edge, targetplate.W, height)
  end

  -- Moves the health on by seconds, each logic tick, doing nothing while it is still.
  p.ease = bar.ease

  -- Keeps the nameplate where the game has its panel, on every rendered frame, since the panel follows the target.
  -- Reads nothing with no target.
  function p.follow()
    if not live then
      return
    end
    local x, y = deps.place()
    set(layer, "hidden", x == nil)
    deps.cover(x and name, x, y)
    if x == nil then
      return
    end
    local top = y - height
    draw.pos(box, x - targetplate.W // 2, top)
    local b, o = icons.bounds, icons.origin
    draw.pos(icons.layer, x - b.w // 2 - b.x - o.x, top - ICON_GAP - b.h - b.y - o.y)
  end

  p.setLook(hudparts.DEFAULT_LOOK)
  return p
end

return targetplate
