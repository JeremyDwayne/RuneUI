-- Fades the game's action bars to a chosen opacity and restores them. The client resets prayer glows and items' stack
-- counts and sets each window frame opaque between server ticks, so keepFaded reads a few watched components each
-- rendered frame and writes them back, and nothing while no bar is faded. Every change has a restore path: fade with
-- the option off, or restore on shutdown.
local barfade = require("src/game/barfade")
local fader = require("src/game/fader")
local hovers = require("src/game/hovers")
local hovertips = require("src/game/hovertips")
local interfaces = require("src/game/interfaces")

local actionbars = {}

local read = interfaces.read
local write = interfaces.write
local component = interfaces.component
local MAIN_BAR = interfaces.MAIN_BAR
local ACTION_BARS = interfaces.ACTION_BARS
local SLOTS_PER_BAR = interfaces.SLOTS_PER_BAR
local SLOT_STRIDE = interfaces.SLOT_STRIDE
local SLOT_BUTTON = interfaces.SLOT_BUTTON
local SLOT_ICON = interfaces.SLOT_ICON
local WINDOWS = interfaces.WINDOWS
local STAT_BARS = interfaces.STAT_BARS
local MAIN_LOCK = interfaces.MAIN_LOCK
-- The same statics as STAT_BARS, as { [static] = true }.
local IS_STAT_BAR = {}
for _, staticID in ipairs(STAT_BARS) do
  IS_STAT_BAR[staticID] = true
end

-- The rendered frames after each server tick in which keepFaded checks every prayer glow.
local KEEP_FRAMES = 2
-- Server ticks a bar stays shown after a press on one of its slots, so a drag to another bar finishes before it fades:
-- the client gives no sign of a drag ending. A click also has the client take a mouse moving on the bar as gone.
local HOLD_TICKS = 3
-- The icon field that says when an item's stack count shows.
local COUNT_MODE = "associatedObjectQuantityMode"
-- Each bar's root key and its prayer glows as { static, key }, built once so the handlers allocate nothing, and the
-- statics that take its hover: the root, each slot's button and the main bar's lock, which reach past the layers
-- whose hover reaches the root.
for _, bar in ipairs(ACTION_BARS) do
  bar.rootKey = bar.id .. ":0"
  bar.glows = {}
  bar.hoverStatics = { 0 }
  for slot = 0, SLOTS_PER_BAR - 1 do
    local base = bar.first + slot * SLOT_STRIDE
    bar.glows[slot + 1] = { base, bar.id .. ":" .. base }
    bar.hoverStatics[slot + 2] = base + SLOT_BUTTON
  end
  if bar.id == MAIN_BAR then
    table.move(MAIN_LOCK, 1, #MAIN_LOCK, #bar.hoverStatics + 1, bar.hoverStatics)
  end
end

-- Each action bar RuneUI fades, by number, a src/game/fader record with more of its own:
-- - away is whether its root went missing since it last faded whole.
-- - items lists the icons that hold an item, counts each one's count mode, and noCount the hidden mode as it reads.
-- - hovered holds the hover statics the mouse is over, spot where it rests, and hold the ticks left of a press.
local fades = {}
-- The appearance the bars draw by, rendered frames since the last server tick, whether the window resized since the
-- last frame, and the plugin layer while its resize hook is on.
local fadeLook = nil
local fadeFrames = KEEP_FRAMES
local resized = false
local resizeLayer = nil

-- Appearance settings that fade no bar, for while the player can move them.
local UNFADED = {}

-- The part a static of bar is, as src/game/barfade names them.
local function barPart(bar, staticID)
  local offset = staticID - bar.first + 2
  if offset >= 0 and offset < SLOTS_PER_BAR * SLOT_STRIDE then
    return barfade.SLOT_PARTS[offset % SLOT_STRIDE - 2] or "other"
  end
  return "other"
end

-- Lists bar's icons that hold an item, for hideCounts.
local function findItems(bar, fade)
  local found = 0
  for slot = 0, SLOTS_PER_BAR - 1 do
    local staticID = bar.first + slot * SLOT_STRIDE + SLOT_ICON
    local item = read(component(bar.id, staticID), "associatedObjectID")
    if item ~= nil and item ~= -1 then
      found = found + 1
      fade.items[found] = staticID
    end
  end
  for i = found + 1, #fade.items do
    fade.items[i] = nil
  end
end

-- Hides the stack count of each item on bar, which the client draws at full whatever its icon's alpha, again whenever
-- the client shows it.
local function hideCounts(bar, fade)
  for _, staticID in ipairs(fade.items) do
    local icon = component(bar.id, staticID)
    local mode = read(icon, COUNT_MODE)
    if mode ~= nil and mode ~= fade.noCount then
      fade.counts[staticID] = fade.counts[staticID] or mode
      write(icon, COUNT_MODE, ui.ObjectQuantityDisplayMode.NEVER)
      fade.noCount = read(icon, COUNT_MODE)
    end
  end
end

-- Gives each stack count hidden on bar back as the client drew it, keeping the record of an icon that is not found.
local function showCounts(bar, fade)
  for staticID, mode in pairs(fade.counts) do
    local icon = component(bar.id, staticID)
    if icon ~= nil then
      write(icon, COUNT_MODE, mode)
      fade.counts[staticID] = nil
    end
  end
end

-- Fades a static of bar as its part and, under one of no slot part, its dynamic children. watched and check are as
-- fader.static takes them, and check is always set for the parts the client resets.
local function fadeStatic(fade, bar, staticID, check, watched)
  local part = barPart(bar, staticID)
  if part == "other" then
    fader.static(fade, bar.id, staticID, check, watched)
    return
  end
  local c = component(bar.id, staticID)
  if c ~= nil then
    local hides, scale = barfade.state(part, fade.level)
    fader.component(fade, bar.id .. ":" .. staticID, c, hides, scale, check or barfade.RESET[part])
  end
end

-- The background, border and settings button statics of the window in 1477 holding bar, those fade last had while the
-- bar does not say, or nil.
local function windowStatics(bar, fade)
  local content = read(component(bar.id, 0), "parentStatic")
  local contentID = content and read(content, "interfaceID") == WINDOWS and read(content, "staticID")
  return contentID and { contentID - 2, contentID - 1, contentID + 1 } or fade.window
end

-- Fades every component of bar at its fade's level, then the background, border and settings button of the window
-- holding it. Watches the first child of the window's background and of each of the main bar's stat bars, as the client
-- builds a stat bar again on its own when it is clicked. A part of the bar that is not found is skipped.
local function fadeBar(bar, fade, check)
  fade.watch = {}
  fade.away = fade.away or component(bar.id, 0) == nil
  for staticID = 0, bar.last do
    fadeStatic(fade, bar, staticID, check, bar.id == MAIN_BAR and IS_STAT_BAR[staticID] and 1 or nil)
  end
  fade.window = windowStatics(bar, fade)
  fader.window(fade, check, true)
  if fade.level < 100 then
    hideCounts(bar, fade)
  else
    showCounts(bar, fade)
  end
end

-- Whether the client rebuilt bar since RuneUI faded it, which shows root, its root, again.
local function rebuilt(bar, fade, root)
  local written = fade.written[bar.rootKey]
  return written ~= nil and not interfaces.sameAlpha(read(root, "alpha") or 1, written)
end

-- Fades the window frame of bar number i again, and the main bar's stat bars, from the alpha the client gave each
-- component it changed. Does nothing for a bar that shows in full.
local function refadeShells(i, fade)
  local bar = ACTION_BARS[i]
  if fade.level == 100 then
    return
  end
  if bar.id == MAIN_BAR then
    for _, staticID in ipairs(STAT_BARS) do
      fader.static(fade, MAIN_BAR, staticID, true)
    end
  end
  fade.window = windowStatics(bar, fade)
  fader.window(fade, true)
end

-- Whether the mouse is over any faded bar.
local function anyHovered()
  for _, fade in pairs(fades) do
    if next(fade.hovered) ~= nil then
      return true
    end
  end
  return false
end

-- Tells src/game/hovertips which bars the mouse is over while nothing of them draws.
local function noteHovers()
  for i, bar in ipairs(ACTION_BARS) do
    local fade = fades[i]
    hovertips.over(bar.rootKey, fade ~= nil and fade.level == 0 and next(fade.hovered) ~= nil)
  end
end

-- Records the mouse entering or leaving static of bar number i, and moves each faded bar to the level it draws at
-- once the mouse is over any of bar i's hover statics or none. A leave during the bar's hold is left for the tick the
-- hold ends on, and one with the mouse at rest for the first tick after it moves.
local function hover(i, staticID, over)
  local bar = fades[i]
  if bar == nil or (not over and (bar.hold > 0 or hovers.resting(bar.spot))) then
    return
  end
  local was = next(bar.hovered) ~= nil
  bar.hovered[staticID] = over or nil
  if (next(bar.hovered) ~= nil) == was then
    return
  end
  local any = anyHovered()
  for j, fade in pairs(fades) do
    local level = barfade.level(fadeLook, j, next(fade.hovered) ~= nil, any)
    if level ~= fade.level then
      fade.level = level
      fadeBar(ACTION_BARS[j], fade)
    end
  end
  noteHovers()
end

-- Subscribes or unsubscribes the mouse over, leave and press hooks on bar number i's hover statics. A press starts
-- the bar's hold, but not on a bar at 0%, which shows nothing to drag and hides the game's tooltips while held.
local function hoverHooks(i, on)
  local bar, fade = ACTION_BARS[i], fades[i]
  fade.hovered, fade.spot, fade.hold = {}, {}, 0
  for _, staticID in ipairs(bar.hoverStatics) do
    local c = component(bar.id, staticID)
    fade.hovered[staticID] = hovers.follow(c, on and function(over)
      hover(i, staticID, over)
    end)
    hovers.hook(c, "ONCLICK", on and function()
      hovers.pressed(fade.spot)
      fade.hold = fade.level > 0 and HOLD_TICKS or 0
    end)
  end
end

-- Keeps the plugin layer's resize hook on while any bar is faded.
local function resizeHook()
  if next(fades) ~= nil and resizeLayer == nil then
    resizeLayer = component(interfaces.PLUGIN_LAYER)
    hovers.hook(resizeLayer, "ONRESIZE", function()
      resized = true
    end)
  elseif next(fades) == nil and resizeLayer ~= nil then
    hovers.hook(resizeLayer, "ONRESIZE")
    resizeLayer = nil
  end
end

-- Runs each server tick, fading each open action bar to its barOpacity while its fadeBar is on and putting back every
-- component of the rest, or of every bar while unlocked, so the player sees the bars they can move. A bar the player
-- has not opened is skipped. One the client rebuilt fades again from the alphas the client gave it. While the root of
-- a faded bar is not found, what is found of the bar and its window still goes to each new level, and the bar keeps
-- its record until its root is back, when it is put right or faded whole.
function actionbars.fade(appearance, unlocked)
  fadeLook = unlocked and UNFADED or appearance
  fadeFrames = 0
  for i, fade in pairs(fades) do
    if fade.hold > 0 then
      fade.hold = fade.hold - 1
    else
      hovers.dropLeft(ACTION_BARS[i].id, fade.hovered, fade.spot)
    end
  end
  local any = anyHovered()
  for i, bar in ipairs(ACTION_BARS) do
    local wanted = barfade.level(fadeLook, i, false) < 100
    local fade = fades[i]
    local root = (wanted or fade ~= nil) and component(bar.id, 0) or nil
    local again = root ~= nil and (fade == nil or fade.away or rebuilt(bar, fade, root))
    if again then
      fade = fade or fader.new()
      fades[i] = fade
      fade.items, fade.counts, fade.away = fade.items or {}, fade.counts or {}, false
      hoverHooks(i, true)
    end
    if root ~= nil then
      findItems(bar, fade)
    elseif fade ~= nil then
      fade.away = true
    end
    if fade ~= nil then
      local level = barfade.level(fadeLook, i, next(fade.hovered) ~= nil, any)
      if fade.level ~= level or again then
        fade.level = level
        fadeBar(bar, fade, again)
      end
      if root ~= nil and not wanted then
        hoverHooks(i, false)
        fades[i] = nil
      end
    end
  end
  noteHovers()
  resizeHook()
end

-- Runs draw(frame), which changes a window frame from src/data/windowframes, and returns what it does, through
-- fader.redraw for the window of a faded bar.
function actionbars.redraw(draw, frame)
  for _, fade in pairs(fades) do
    if fader.has(fade, frame) then
      return fader.redraw(fade, draw, frame)
    end
  end
  return draw(frame)
end

-- Runs on every rendered frame, with no reads while no bar fades. The client sets parts of a faded bar back between
-- server ticks, so this reads the few watched and fades them again: the window frame and stat bars, the count on each
-- item, and for a few frames after each server tick the glow of an active prayer. While the mouse is on a bar it also
-- reads where, to tell a leave the client sends for a still mouse from a real one.
function actionbars.keepFaded()
  for i, fade in pairs(fades) do
    hovers.track(ACTION_BARS[i].id, fade.hovered, fade.spot)
    if fade.level < 100 then
      hideCounts(ACTION_BARS[i], fade)
      if fader.changed(fade) then
        refadeShells(i, fade)
      end
    end
  end
  if resized then
    resized = false
    if fades[1] ~= nil then
      refadeShells(1, fades[1])
    end
  end
  if fadeFrames == KEEP_FRAMES then
    return
  end
  fadeFrames = fadeFrames + 1
  for i, fade in pairs(fades) do
    local bar = ACTION_BARS[i]
    if fade.level > 0 and fade.level < 100 then
      for _, part in ipairs(bar.glows) do
        local c = component(bar.id, part[1])
        if c ~= nil then
          local hides, scale = barfade.state("prayer", fade.level)
          fader.component(fade, part[2], c, hides, scale, true)
        end
      end
    end
  end
end

-- Puts every action bar back as the client drew it and drops RuneUI's hooks, on shutdown.
function actionbars.restore()
  for i, fade in pairs(fades) do
    fade.level = 100
    fadeBar(ACTION_BARS[i], fade)
    hoverHooks(i, false)
  end
  fades = {}
  noteHovers()
  resizeHook()
end

return actionbars
