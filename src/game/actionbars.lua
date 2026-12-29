-- Fades the game's action bars to a chosen opacity and restores them. The client resets prayer glows and items' stack
-- counts and sets each window frame opaque between server ticks, so keepFaded reads a few watched components each
-- rendered frame and writes them back, and nothing while no bar is faded. Every change has a restore path: fade with
-- the option off, or restore on shutdown.
local barfade = require("src/game/barfade")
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
local SLOT_FRAME = interfaces.SLOT_FRAME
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

-- Each action bar RuneUI fades, by number, its components keyed "interface:static" or
-- "interface:static:category:dynamic":
-- - level is its opacity, away whether its interface could not be read last tick, and window its window's statics.
-- - base holds each component's alpha as the client last set it, written the alpha RuneUI wrote, and hidden whether
--   each one RuneUI hid was hidden before.
-- - watch lists the components read each frame, as { interface, static, category, dynamic, key }.
-- - items lists the icons that hold an item, counts each one's count mode, and noCount the hidden mode as it reads.
-- - hovered holds the hover statics the mouse is over, spot where it rests, and hold the ticks left of a press.
local fades = {}
-- The bars checked for the fade of an earlier run, by number.
local checked = {}
-- The appearance actionbars.fade last ran with, rendered frames since the last server tick, whether the window resized
-- since the last frame, and the plugin layer while its resize hook is on.
local fadeLook = nil
local fadeFrames = KEEP_FRAMES
local resized = false
local resizeLayer = nil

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

-- Gives each stack count hidden on bar back as the client drew it.
local function showCounts(bar, fade)
  for staticID, mode in pairs(fade.counts) do
    write(component(bar.id, staticID), COUNT_MODE, mode)
    fade.counts[staticID] = nil
  end
end

-- Gives c the hidden state and alpha of part at the fade's level, writing only what changed. A component the client
-- hid stays hidden. check is set after the client rebuilt part of the bar: a component it showed or set since is
-- hidden again or fades from that alpha, and the rest keep the alpha first read, so a bar never fades from its own
-- fade.
local function fadeComponent(fade, key, c, part, check)
  local hidden, scale = barfade.state(part, fade.level)
  if hidden then
    if fade.hidden[key] == nil then
      fade.hidden[key] = read(c, "hidden") == true
      if not fade.hidden[key] then
        write(c, "hidden", true)
      end
    elseif check and not fade.hidden[key] and read(c, "hidden") ~= true then
      write(c, "hidden", true)
    end
  elseif fade.hidden[key] ~= nil then
    if not fade.hidden[key] then
      write(c, "hidden", false)
    end
    fade.hidden[key] = nil
  end
  local written = fade.written[key]
  local reset = false
  if written == nil then
    if scale == 1 then
      return
    end
    fade.base[key] = read(c, "alpha") or 1
  elseif check then
    local current = read(c, "alpha")
    if current ~= nil and not interfaces.sameAlpha(current, written) then
      fade.base[key] = current
      reset = true
    end
  end
  local alpha = fade.base[key] * scale
  if reset or written ~= alpha then
    write(c, "alpha", alpha)
    fade.written[key] = alpha
  end
  if scale == 1 then
    fade.base[key] = nil
    fade.written[key] = nil
  end
end

-- Fades a static of interfaceID as part and, under one of no slot part, its dynamic children. watched has keepFaded
-- watch the first of those. check passes to fadeComponent, and is always set for the parts the client resets.
local function fadeStatic(fade, interfaceID, staticID, part, check, watched)
  local c = component(interfaceID, staticID)
  if c == nil then
    return
  end
  local key = interfaceID .. ":" .. staticID
  fadeComponent(fade, key, c, part, check or barfade.RESET[part])
  if part ~= "other" then
    return
  end
  interfaces.eachChild(c, key, function(childKey, child, category, dynamic)
    fadeComponent(fade, childKey, child, part, check)
    if watched then
      fade.watch[#fade.watch + 1] = { interfaceID, staticID, category, dynamic, childKey }
      watched = false
    end
  end)
end

-- The background, border and settings button statics of the window in 1477 holding the bar whose root is root,
-- or nil.
local function windowStatics(root)
  local content = read(root, "parentStatic")
  local contentID = content and read(content, "interfaceID") == WINDOWS and read(content, "staticID")
  return contentID and { contentID - 2, contentID - 1, contentID + 1 }
end

-- Fades every component of bar at its fade's level, then the background, border and settings button of the window
-- holding it. Watches the first child of the window's background and of each of the main bar's stat bars, as the client
-- builds a stat bar again on its own when it is clicked.
local function fadeBar(bar, fade, root, check)
  fade.watch = {}
  for staticID = 0, bar.last do
    local watched = bar.id == MAIN_BAR and IS_STAT_BAR[staticID]
    fadeStatic(fade, bar.id, staticID, barPart(bar, staticID), check, watched)
  end
  fade.window = windowStatics(root) or fade.window
  for i, staticID in ipairs(fade.window or {}) do
    fadeStatic(fade, WINDOWS, staticID, "other", check, i == 1)
  end
  if fade.level < 100 then
    hideCounts(bar, fade)
  else
    showCounts(bar, fade)
  end
end

-- The alpha an earlier run of RuneUI left the parts of bar at, or nil when none did. It had every slot's frame hidden,
-- which the client does to no bar.
local function leftAlpha(bar)
  local lowest = 1
  for slot = 0, SLOTS_PER_BAR - 1 do
    local base = bar.first + slot * SLOT_STRIDE
    if read(component(bar.id, base + SLOT_FRAME), "hidden") ~= true then
      return nil
    end
    lowest = math.min(lowest, read(component(bar.id, base + SLOT_ICON), "alpha") or 1)
  end
  return lowest < 1 and lowest or nil
end

-- Shows bar, whose root is root, as the client draws it if an earlier run of RuneUI left it faded, before anything
-- reads that as the client's look. A bar the client has unloaded as RuneUI stops cannot be put back then, and comes
-- back faded, with new children. The highlight stays hidden, as the client may have hidden it.
local function showLeft(bar, root)
  local left = leftAlpha(bar)
  if left == nil then
    return
  end
  local function show(c)
    if interfaces.sameAlpha(read(c, "alpha") or 1, left) then
      write(c, "alpha", 1)
    end
  end
  for staticID = 0, bar.last do
    local c, part = component(bar.id, staticID), barPart(bar, staticID)
    if not barfade.state(part, left * 100) then
      show(c)
    elseif part ~= "highlight" then
      write(c, "hidden", false)
    end
  end
  for _, staticID in ipairs(windowStatics(root) or {}) do
    show(component(WINDOWS, staticID))
  end
  for slot = 0, SLOTS_PER_BAR - 1 do
    local icon = component(bar.id, bar.first + slot * SLOT_STRIDE + SLOT_ICON)
    local mode = read(icon, COUNT_MODE)
    write(icon, COUNT_MODE, ui.ObjectQuantityDisplayMode.NEVER)
    write(icon, COUNT_MODE, mode == read(icon, COUNT_MODE) and ui.ObjectQuantityDisplayMode.MULTIPLE or mode)
  end
end

-- Whether the client rebuilt bar since RuneUI faded it, which shows its root again.
local function rebuilt(bar, fade, root)
  local written = fade.written[bar.rootKey]
  return written ~= nil and not interfaces.sameAlpha(read(root, "alpha") or 1, written)
end

-- Whether the client set the alpha of a component the fade watches since RuneUI wrote it, as locking or
-- unlocking the interface does to the window frame.
local function shellsChanged(fade)
  for _, w in ipairs(fade.watch) do
    local written = fade.written[w[5]]
    local alpha = written and read(component(w[1], w[2], w[3], w[4]), "alpha")
    if alpha and not interfaces.sameAlpha(alpha, written) then
      return true
    end
  end
  return false
end

-- Fades the window frame of bar number i again, and the main bar's stat bars, from the alpha the client gave each
-- component it changed. Does nothing for a bar that is closed or shows in full.
local function refadeShells(i, fade)
  local bar = ACTION_BARS[i]
  local root = fade.level < 100 and component(bar.id, 0)
  if not root then
    return
  end
  if bar.id == MAIN_BAR then
    for _, staticID in ipairs(STAT_BARS) do
      fadeStatic(fade, MAIN_BAR, staticID, "other", true)
    end
  end
  for _, staticID in ipairs(windowStatics(root) or {}) do
    fadeStatic(fade, WINDOWS, staticID, "other", true)
  end
end

-- Puts the window holding a faded bar back at the alphas the fade started from, but for those the client set since, and
-- forgets them.
local function unfadeWindow(fade)
  local function putBack(key, c)
    local written = fade.written[key]
    if written ~= nil and interfaces.sameAlpha(read(c, "alpha") or written, written) then
      write(c, "alpha", fade.base[key])
    end
  end
  for _, staticID in ipairs(fade.window) do
    local c, key = component(WINDOWS, staticID), WINDOWS .. ":" .. staticID
    putBack(key, c)
    interfaces.eachChild(c, key, putBack)
  end
  for key in pairs(fade.written) do
    if key:find(WINDOWS .. ":", 1, true) == 1 then
      fade.base[key], fade.written[key] = nil, nil
    end
  end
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
      local root = component(ACTION_BARS[j].id, 0)
      if root ~= nil then
        fadeBar(ACTION_BARS[j], fade, root)
      end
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
-- has not opened is skipped, and one that cannot be read this tick keeps its record until it can. One the client
-- rebuilt fades again from the alphas the client gave it. The fade an earlier run left comes off every open bar, faded
-- or not, on the first tick with a main bar, and off a bar opened later before it fades.
function actionbars.fade(appearance, unlocked)
  fadeLook = appearance
  fadeFrames = 0
  for i, fade in pairs(fades) do
    if fade.hold > 0 then
      fade.hold = fade.hold - 1
    else
      hovers.dropLeft(ACTION_BARS[i].id, fade.hovered, fade.spot)
    end
  end
  local any = anyHovered()
  local first = not checked[1]
  for i, bar in ipairs(ACTION_BARS) do
    local wanted = not unlocked and barfade.level(appearance, i, false) < 100
    local fade = fades[i]
    local root = (wanted or fade ~= nil or first) and component(bar.id, 0) or nil
    if root ~= nil and not checked[i] then
      checked[i] = true
      showLeft(bar, root)
    end
    if root == nil then
      if fade ~= nil then
        fade.away = true
      end
    elseif wanted or fade ~= nil then
      local again = fade ~= nil and (fade.away or rebuilt(bar, fade, root))
      if fade == nil or again then
        fade = fade or { level = 100, base = {}, written = {}, hidden = {}, watch = {}, items = {}, counts = {} }
        fades[i] = fade
        hoverHooks(i, true)
      end
      findItems(bar, fade)
      local level = wanted and barfade.level(appearance, i, next(fade.hovered) ~= nil, any) or 100
      if fade.level ~= level or again then
        fade.level = level
        fade.away = nil
        fadeBar(bar, fade, root, again)
      end
      if not wanted then
        hoverHooks(i, false)
        fades[i] = nil
      end
    end
  end
  noteHovers()
  resizeHook()
end

-- Runs draw(frame), which changes a window frame from src/data/windowframes, and returns what it does. The window of a
-- faded bar is at the alphas of an unfaded one meanwhile, and fades again from those draw leaves.
function actionbars.redraw(draw, frame)
  for i, fade in pairs(fades) do
    if fade.window ~= nil and WINDOWS << 16 | fade.window[1] == frame.background then
      unfadeWindow(fade)
      local result = draw(frame)
      refadeShells(i, fade)
      return result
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
      if shellsChanged(fade) then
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
          fadeComponent(fade, part[2], c, "prayer", true)
        end
      end
    end
  end
end

-- Puts every action bar back as the client drew it and drops RuneUI's hooks, on shutdown.
function actionbars.restore()
  for i, fade in pairs(fades) do
    fade.level = 100
    fadeBar(ACTION_BARS[i], fade, component(ACTION_BARS[i].id, 0))
    hoverHooks(i, false)
  end
  fades = {}
  noteHovers()
  resizeHook()
end

return actionbars
