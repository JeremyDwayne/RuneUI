-- Restyles the game's window frames, listed by src/windowframes: every sprite under each open window's frame
-- background, border and tab strip in interfaces.WINDOWS takes the appearance's frame or background colour. A
-- window below 100 opacity, its own or else the appearance's windowOpacity, draws its background and tab strip
-- sprites at that share of their own alpha and its tabs' backgrounds no lower than half, as the game's own chat
-- transparency does; the tabs' icons and the border stay solid. An alpha the game writes over a faded sprite,
-- such as for that setting, becomes the sprite's own. Locking or unlocking the interface replaces every frame's
-- sprites with new ones in the game's look, and a handle kept from before goes on reading the old values, so
-- every check looks a sprite up again. onFrame reads one restyled sprite and the window layer of each open
-- window with tabs each rendered frame, and restyles every open frame once the sprite reads otherwise or one of
-- those windows hides: a tab switch shows the next window on that same frame, with some of its sprites new. A
-- window that opens otherwise is restyled on the next server tick.
-- Game for both colours with every window at 100, or restore on shutdown, writes the game's look back.
local interfaces = require("src/interfaces")
local style = require("src/style")
local windowframes = require("src/windowframes")

local windowskin = {}

-- Dynamic children of a frame static number fewer than this, so static * KEY + dynamic keys a sprite.
local KEY = 4096
-- A tab's background sprites, selected and not, the only sprites under a window's tabs static that fade.
local TAB_SPRITES = {}
for _, sprite in ipairs({ interfaces.TAB_SELECTED, interfaces.TAB_UNSELECTED }) do
  TAB_SPRITES[sprite] = true
end

local read = interfaces.read
local write = interfaces.write
local component = interfaces.component
local WINDOWS = interfaces.WINDOWS
local NO_TINT = style.NO_TINT
-- How far an alpha may read from the one written: the client holds an alpha in a byte.
local EPSILON = 0.005

-- Settings that leave every window in the game's look, and no window with an opacity of its own.
local GAME_LOOK = { windowFrameColour = "game", windowBackgroundColour = "game" }
local NO_OPACITIES = {}
-- The tints wanted on frames and on backgrounds, NO_TINT for the game's own colours, every window's opacity in
-- percent, each window's own by name, and whether any window is below 100.
local frameTint, backgroundTint = NO_TINT, NO_TINT
local globalOpacity = 100
local opacities = {}
local fading = false
-- Frames restyled since load, by name, so a change repaints closed ones too.
local painted = {}
-- Each faded sprite's own alpha, and the alpha RuneUI last wrote on it, by static * KEY + dynamic.
local originals = {}
local written = {}
-- Each open frame's probe by name: { static, category, dynamic, rgb, alpha }, a sprite whose look says whether the
-- frame is still restyled, or false for a frame left in the game's look. nil until the frame is painted, and
-- while the client has built no sprite under it, so the next tick tries again.
local probes = {}
-- The probe of the first open frame that has one, which onFrame reads; nil while nothing is restyled.
local watch = nil
-- The open frames with tabs as paintOpen last found them, the first tabbedCount of them, whose windows onFrame
-- reads. Reused, so a tick allocates nothing.
local tabbed = {}
local tabbedCount = 0

-- What paintChild writes to one static's sprites: its rgb, nil to leave the game's, and for a static that fades
-- the static, the sprites that fade, nil for every one, and the share of each one's own alpha to draw at, nil to
-- put each original back. Reused, so painting allocates nothing per sprite.
local target = {}

-- Writes target's look to child when it is a sprite, which reads a number spriteID, -1 while a lock blanks it.
local function paintChild(_, child, _, dynamic)
  local sprite = read(child, "spriteID")
  if type(sprite) ~= "number" then
    return
  end
  if target.rgb ~= nil and read(child, "rgb") ~= target.rgb then
    write(child, "rgb", target.rgb)
  end
  if not target.fades or math.type(dynamic) ~= "integer" then
    return
  end
  -- Only the listed sprites fade, but a restore puts back every one faded, whatever sprite it shows now.
  local key = target.static * KEY + dynamic
  if target.sprites and not target.sprites[sprite] and (target.alpha ~= nil or originals[key] == nil) then
    return
  end
  local alpha = read(child, "alpha")
  local original, mine = originals[key], written[key]
  -- A sprite faded for the first time, or one the game wrote its own alpha on since, holds its own alpha now.
  if original == nil or (mine ~= nil and alpha ~= nil and math.abs(alpha - mine) > EPSILON) then
    original = alpha or 1
  end
  local want = original
  if target.alpha == nil then
    originals[key], written[key] = nil, nil
  else
    want = original * target.alpha
    originals[key], written[key] = original, want
  end
  if alpha == nil or math.abs(alpha - want) > EPSILON then
    write(child, "alpha", want)
  end
end

-- The first sprite child of staticID as a probe expecting rgb, and when faded the alpha it reads as just
-- painted, or nil while staticID has no sprite.
local function probeOf(staticID, rgb, faded)
  local found = nil
  interfaces.eachChild(component(WINDOWS, staticID), "", function(_, child, category, dynamic)
    if found == nil and type(read(child, "spriteID")) == "number" then
      local alpha = faded and read(child, "alpha") or nil
      found = { static = staticID, category = category, dynamic = dynamic, rgb = rgb, alpha = alpha }
    end
  end)
  return found
end

-- The opacity in percent frame draws its background at, or nil for the game's own.
local function opacityOf(frame)
  local percent = not frame.held and (opacities[frame.name] or globalOpacity)
  return percent and percent < 100 and percent or nil
end

-- Paints the sprites of staticID, one of frame's statics, in rgb, fading those in sprites, or all when nil, to
-- share.
local function paintStatic(staticID, rgb, fades, sprites, share)
  local c = component(WINDOWS, staticID)
  if c ~= nil then
    target.rgb, target.static, target.fades, target.sprites, target.alpha = rgb, staticID, fades, sprites, share
    interfaces.eachChild(c, "", paintChild)
  end
end

-- Restyles every sprite of frame and returns its probe: a background sprite while the background is tinted or
-- faded, a border sprite while only the frame is tinted, and false for a frame left in the game's look, since a
-- part in the game's look reads the same before and after a lock.
local function paint(frame)
  local percent = opacityOf(frame)
  local alpha = percent and percent / 100
  paintStatic(frame.background, backgroundTint, true, nil, alpha)
  paintStatic(frame.border, frameTint, false)
  if frame.tabs ~= nil then
    paintStatic(frame.tabs, frameTint, true, nil, alpha)
    -- The game's own curve: a tab fades half again as fast as the background, and no lower than half.
    paintStatic(frame.tabs + 1, nil, true, TAB_SPRITES, percent and math.max(50, (3 * percent - 100) / 2) / 100)
  end
  painted[frame.name] = frame
  if backgroundTint ~= NO_TINT or alpha ~= nil then
    return probeOf(frame.background, backgroundTint, alpha ~= nil)
  end
  return frameTint ~= NO_TINT and probeOf(frame.border, frameTint)
end

-- Whether probe's sprite, looked up again, reads another look than it expects.
local function stale(probe)
  local c = component(WINDOWS, probe.static, probe.category, probe.dynamic)
  if c == nil or read(c, "rgb") ~= probe.rgb then
    return true
  end
  if probe.alpha == nil then
    return false
  end
  local alpha = read(c, "alpha")
  return alpha ~= nil and math.abs(alpha - probe.alpha) > EPSILON
end

-- Paints every open frame not painted since it opened, or whose probe reads otherwise, watches the first
-- probe and lists the open frames with tabs. Reads each frame's window layer, about 90 lookups.
local function paintOpen()
  watch = nil
  tabbedCount = 0
  for _, frame in ipairs(windowframes) do
    if read(component(WINDOWS, frame.window), "visibleGlobal") == true then
      local probe = probes[frame.name]
      if probe == nil or (probe and stale(probe)) then
        probe = paint(frame)
        probes[frame.name] = probe
      end
      watch = watch or probe or nil
      if frame.tabs ~= nil then
        tabbedCount = tabbedCount + 1
        tabbed[tabbedCount] = frame
      end
    else
      probes[frame.name] = nil
    end
  end
end

-- Whether an open window with tabs has hidden since paintOpen listed it.
local function tabHidden()
  for i = 1, tabbedCount do
    if read(component(WINDOWS, tabbed[i].window), "visibleGlobal") ~= true then
      return true
    end
  end
  return false
end

-- Whether saved, { [name] = percent }, differs from the windows' own opacities in use.
local function opacitiesChanged(saved)
  for name, percent in pairs(saved) do
    if opacities[name] ~= percent then
      return true
    end
  end
  for name in pairs(opacities) do
    if saved[name] == nil then
      return true
    end
  end
  return false
end

-- Runs each server tick with the appearance settings and the windows given their own opacity, { [name] =
-- percent }. With restyleWindows false every window takes the game's look. A change repaints every frame
-- restyled so far; with nothing to restyle nothing more is read until a setting changes.
function windowskin.apply(appearance, saved)
  if appearance.restyleWindows == false then
    appearance, saved = GAME_LOOK, NO_OPACITIES
  end
  saved = saved or {}
  local defaults = style.DEFAULT_COLOURS
  local frame = style.colourRgb(appearance.windowFrameColour, defaults.windowFrameColour)
  local background = style.colourRgb(appearance.windowBackgroundColour, defaults.windowBackgroundColour)
  local global = appearance.windowOpacity or 100
  if frame ~= frameTint or background ~= backgroundTint or global ~= globalOpacity or opacitiesChanged(saved) then
    frameTint, backgroundTint, globalOpacity = frame, background, global
    opacities = {}
    fading = global < 100
    for name, percent in pairs(saved) do
      opacities[name] = percent
      fading = fading or percent < 100
    end
    for _, f in pairs(painted) do
      paint(f)
    end
    probes = {}
    watch = nil
    tabbedCount = 0
    if frameTint == NO_TINT and backgroundTint == NO_TINT and not fading then
      painted = {}
    end
  end
  if frameTint == NO_TINT and backgroundTint == NO_TINT and not fading then
    return
  end
  paintOpen()
end

-- Runs on every rendered frame: one lookup and two reads for the probe while a frame is restyled, one of each per
-- open window with tabs while anything is, and nothing otherwise. Locking the interface replaces every frame's
-- sprites at once, so one probe reading otherwise repaints every open frame.
function windowskin.onFrame()
  if (watch ~= nil and stale(watch)) or tabHidden() then
    paintOpen()
  end
end

-- The frames the Windows page lists, every one whose alpha RuneUI does not hold elsewhere, in src/windowframes
-- order: { open, closed }, split by whether each window is open now. Reads each window's layer, so it runs only
-- as the page asks.
function windowskin.windows()
  local split = { open = {}, closed = {} }
  for _, frame in ipairs(windowframes) do
    if not frame.held then
      local list = read(component(WINDOWS, frame.window), "visibleGlobal") == true and split.open or split.closed
      list[#list + 1] = frame
    end
  end
  return split
end

-- Writes the game's look back to every frame restyled, on shutdown.
function windowskin.restore()
  windowskin.apply(GAME_LOOK, NO_OPACITIES)
end

return windowskin
