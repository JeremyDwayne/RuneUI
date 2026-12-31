-- The target's nameplate: its name and the health it has left on a bar, with the debuffs tracked on it over, under or
-- beside the bar. It stands in for the game's target panel, where the player has that, while RuneUI hides it. The game
-- draws no health bar over the target while it keeps the panel there. It keeps the panel far over what shows of a large
-- boss, so this comes down to where the target's name would go. Once the player gives the panel a window of its own the
-- game draws one again, and this shows in that window, beside the panel's padlock.
local bossnames = require("src/track/bossnames")
local draw = require("src/ui/draw")
local frames = require("src/track/frames")
local gameframe = require("src/elements/gameframe")
local hudparts = require("src/elements/hudparts")
local icontile = require("src/elements/icontile")
local labels = require("src/settings/labels")
local outerborder = require("src/settings/outerborder")
local textfit = require("src/lib/textfit")
local timerbars = require("src/settings/timerbars")
local tooltip = require("src/ui/tooltip")
local util = require("src/lib/util")
local view = require("src/elements/view")

local targetplate = {}

local set = draw.set

-- The bar's width, the game panel's own, how much taller than its text it is, and the width of "100%" as a share of its
-- text size in the widest HUD font.
targetplate.W = 200
targetplate.TEXT_ROOM = 9
local PERCENT_SHARE = 3.2
-- The space between the bar and the icons.
local ICON_GAP = 3
-- The side in pixels of the padlock at the panel's top left, and the space between it and the bar.
targetplate.LOCK = 16
local LOCK_GAP = 2
-- The way a row of icons runs from the end it starts at, and rows stack away from the bar, as src/lib/grows ids say.
local RUNS = { left = "right", center = "center", right = "left" }
local STACKS = { top = "up", bottom = "down" }
-- The way the icons run from a side of the bar, their rows stacking up, clear of the target under a docked panel.
local BESIDE = { left = "leftup", right = "rightup" }
-- The side of the icons that faces the bar, by the side of the bar they are on.
local FACING = { top = "bottom", bottom = "top", left = "right", right = "left" }
-- The icons draw as those of the Target debuffs row, by the size and labels saved for the nameplate's. A debuff renamed
-- there can have its name turned on there alone, which says nothing of names here.
local ICONS = util.copy(view.BUFF_ROWS.targetDebuffs)
ICONS.name, ICONS.namesAlike = "targetPlate", true

local NONE = {}

-- at, or the nearest to it that keeps length from there within room, which is nil while it does not read.
local function within(at, length, room)
  return math.max(0, room and math.min(at, math.floor(room) - length) or at)
end

-- The nameplate on root, hidden until there is a target. deps: { saved = src/settings/settings, on and hides = the
-- src/data/modules tables main.lua refills, info(sprite, kind) naming an icon, place = src/game/adapter's targetPlace,
-- standIn = src/hud/nameplates' standIn }.
function targetplate.create(root, deps)
  local saved, on, hides = deps.saved, deps.on, deps.hides
  local layer = draw.span(root)
  set(layer, "hidden", true)
  local outerFrame = gameframe.create(draw.new(ui.Layer, layer))
  local bar = view.targetFrame(layer)
  -- They show no tooltip, as the cursor is on the target through a fight and Shift is part of many keybinds.
  local icons = view.buffRow(layer, ICONS, tooltip.NONE, deps.info, nil, function(sprite)
    return saved.buffIcon(sprite)
  end)
  local p = { layer = layer }
  -- live is whether this shows, and name the target's name while this shows it or names show over heads. cover is how
  -- those leave it out, as src/hud/nameplates' standIn takes it: only near the game's own panel while that shows, and
  -- not at all while neither does. model is what the bar draws by, and shape the src/settings/timerbars record that the
  -- icons do.
  local live, name, cover = false, nil, nil
  local model = { hidden = true }
  local shape = nil
  -- look is a src/settings/style look's plates.
  local look, points, height
  -- Where the icons go, as the look's target.debuffs says, and how far from the bar, clear of a border and of texts
  -- outside them.
  local spot
  local gap = ICON_GAP
  -- How far the outer border goes past the bar, 0 without one, and where the bar is.
  local reach, at = 0, { x = 0, y = 0, anchorX = 0, anchorY = 0 }
  -- The game window's size, in units.
  local windowW, windowH

  -- name as the bar shows it: a boss by its short name while the look asks, as src/hud/nameplates does, or where its
  -- own does not fit nameW, and cut where that does not either.
  local function fitted(nameW)
    if not look.shortNames and textfit.cut(name, nameW, points) == name then
      return name
    end
    return textfit.cut(bossnames.short(name), nameW, points)
  end

  -- Shows a src/track/frames target model, or hides the nameplate for one that is hidden.
  function p.update(target)
    live = on.targetPlate and hides.targetPanel and not target.hidden
    name = (live or on.enemyNames and not target.hidden) and target.name or nil
    cover = not live and (hides.targetPanel and "none" or "near") or nil
    model.hidden = not live
    if live then
      model.id, model.fill = target.id, target.fill
      local format = look.target.health
      model.valueText = frames.lifepointsText(format, target.lifepoints, target.percent, target.max)
      model.name = fitted(bar.makeRoom(target.id, model.valueText))
      windowW, windowH = draw.window(layer)
    else
      set(layer, "hidden", true)
      if name == nil then
        deps.standIn(nil)
      end
    end
    bar.update(model)
  end

  -- Shows src/track/bufftimes models of the target's debuffs as icons.
  function p.debuffs(models)
    icons.update(live and models or NONE, shape)
    local border = icontile.reach(layer, timerbars.tile(shape, "border", true), icons.width(), true)
    gap = ICON_GAP + border + icons.past(FACING[spot.side])
  end

  -- Takes a src/settings/style look, whose settings for the nameplate stand in for the target frame's, with the labels
  -- at their own places on this bar.
  function p.setLook(newLook)
    if newLook.plates == look then
      return
    end
    look = newLook.plates
    local text = look.target
    spot = text.debuffs
    shape = util.copy(spot.icons)
    shape.iconGrow = BESIDE[spot.side] or RUNS[spot.align] .. STACKS[spot.side]
    local own = util.copy(newLook)
    own.fonts, own.family, own.step = text.fonts, text.family, text.step
    own.outline, own.shadow, own.labels = text.outline, text.shadow, hudparts.DEFAULT_LOOK.labels
    points = labels.points(own.labels.targetName, own, "body")
    height = points + targetplate.TEXT_ROOM
    local percentW = math.ceil(points * PERCENT_SHARE)
    local frame = { width = targetplate.W, height = height, value = percentW, border = text.border }
    frame.texture, frame.textureStrength = text.texture, text.textureStrength
    own.frames, own.outers = { target = frame }, { target = {} }
    own.target, own.health = newLook.targetPlate, { target = newLook.health.targetPlate }
    bar.setLook(own)
    local outer = newLook.outers.targetPlate.outer
    reach = outer and outerborder.reach(outer).side or 0
    set(outerFrame.layer, "hidden", outer == nil)
    if outer ~= nil then
      outerFrame.fit({ x = 0, y = 0, w = targetplate.W, h = height }, outer)
    end
    icons.setLook(newLook)
  end

  -- Moves the health and a debuff's flash on by seconds, each logic tick, since seconds after the server tick, doing
  -- nothing while both are still.
  function p.step(since, seconds)
    bar.ease(seconds)
    icons.step(since, seconds)
  end

  -- Puts the icons where the look says round a bar whose top left is at left, top, and its outer border. Those beside
  -- it start at its end, or past lead before its left one, with their first row level with it.
  local function placeIcons(left, top, lead)
    local b, o, clear = icons.bounds, icons.origin, reach + gap
    local x, y = left + targetplate.W // 2 - b.w // 2, top + height + clear
    if BESIDE[spot.side] then
      x = spot.side == "left" and left - lead - clear - b.w or left + targetplate.W + clear
      y = top + (height + icons.lineH) // 2 - b.h
    elseif spot.align ~= "center" then
      x = spot.align == "left" and left or left + targetplate.W - b.w
    end
    if spot.side == "top" then
      y = top - clear - b.h
    end
    draw.pos(icons.layer, x - b.x - o.x, y - b.y - o.y)
  end

  -- Keeps the nameplate where the game has its panel, or where the target's name goes if that is lower, on every
  -- rendered frame, since both follow the target, and that name out of the names over heads while either is over the
  -- target. It hides while the target is dying. Reads nothing while there is no target to place it or find a name by.
  function p.follow()
    if name == nil then
      return
    end
    local x, y, w, h, docked = deps.place()
    local middle, foot, headX, headY, dying
    if docked then
      middle, foot = x + w / 2, math.floor(y + h + 0.5)
      headX, headY, dying = deps.standIn(name, middle, foot, cover)
    else
      deps.standIn(nil)
    end
    local away = x == nil or not live or dying ~= nil
    set(layer, "hidden", away)
    if away then
      return
    end
    -- The game's places are in pixels, as the bar's are here until it is put there.
    local across, down = draw.pixels(layer, targetplate.W), draw.pixels(layer, height)
    local lead = targetplate.LOCK + LOCK_GAP + draw.pixels(layer, reach)
    local left, top = math.floor(x) + lead, math.floor(y) + (targetplate.LOCK - down) // 2
    if docked then
      if headY ~= nil and headY > foot then
        middle, foot = headX, headY
      end
      left, top = math.floor(middle - across / 2 + 0.5), foot - down
    end
    left, top = draw.px(layer, left), draw.px(layer, top)
    if docked then
      left, top = within(left, targetplate.W, windowW), within(top, height, windowH)
    end
    draw.pos(bar.layer, left, top)
    if reach > 0 then
      at.x, at.y = left, top
      outerFrame.place(at)
    end
    placeIcons(left, top, docked and 0 or draw.px(layer, targetplate.LOCK + LOCK_GAP))
  end

  p.setLook(hudparts.DEFAULT_LOOK)
  return p
end

return targetplate
