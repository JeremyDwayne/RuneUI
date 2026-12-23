-- Restyles the game's window frames, listed by src/data/windowframes. A coloured frame's or background's own sprites
-- take a dark tint, and src/ui/windowtrim draws the colour over them, since a tint of the game's brown can only darken
-- it. A window below 100 opacity fades its background and tab strip.
--
-- Locking or unlocking the interface replaces every frame's sprites and destroys what is drawn on them, so each check
-- looks a sprite up again. A tab switch shows the next window on the same frame, and a window that draws its own frame,
-- such as the escape menu, builds it as it opens. So onFrame reads one restyled sprite and the layer of each of those
-- windows on every rendered frame. A window that opens otherwise is restyled on the next server tick.
--
-- Game for both colours with every window at 100, or restore on shutdown, writes the game's look back.
local interfaces = require("src/game/interfaces")
local style = require("src/settings/style")
local windowframes = require("src/data/windowframes")

local windowskin = {}

-- Dynamic children of a component number fewer than this, so its combined id * KEY + dynamic keys a sprite.
local KEY = 4096
-- A tab's background sprites, selected and not, the only sprites under a window's tabs static that fade.
local TAB_SPRITES = {}
for _, sprite in ipairs({ interfaces.TAB_SELECTED, interfaces.TAB_UNSELECTED }) do
  TAB_SPRITES[sprite] = true
end

-- The windows that draw their own frame.
local OWN = {}
for _, frame in ipairs(windowframes) do
  if frame.of ~= nil then
    OWN[#OWN + 1] = frame
  end
end

local read = interfaces.read
local write = interfaces.write
-- The tints a sprite takes: none, a faded background, which looks the same but reads otherwise once the game puts a new
-- sprite in its place, a coloured window's frame and a coloured window's background.
local NO_TINT = 0xffffff
local FADED = 0xfffffe
local DARK_FRAME = 0x606060
local DARK_BACKGROUND = 0x808080
-- How far an alpha may read from the one written: the client holds an alpha in a byte.
local EPSILON = 0.005

-- Settings that leave every window in the game's look, and no window with an opacity of its own.
local GAME_LOOK = { windowFrameColour = "game", windowBackgroundColour = "game" }
local NO_OPACITIES = {}
-- src/ui/windowtrim, which main.lua hands over as src/ui sits above this folder.
local trim = nil
-- The rgb of the lines wanted round every window, the rgb wanted over its background and that one's alpha. Each rgb is
-- nil for the game's own look.
local lineRgb, washRgb, washAlpha = nil, nil, nil
-- Every window's opacity in percent, each window's own by name, and whether any window is below 100.
local globalOpacity = 100
local opacities = {}
local fading = false
-- Whether every window is in the game's look, so there is nothing to keep restyled.
local idle = true
-- Frames restyled since every window was last in the game's look, by name, so closed ones are put back too.
local painted = {}
-- What trim drew on each of those frames by name, as { border, tabs, background }, each nil while there is none.
local drawn = {}
-- Whether the group window is held transparent, which leaves its frame undrawn, and the keys of what trim drew on the
-- action bars' windows since the last call from src/game/gameui, or nil.
local groupHeld = false
local drewOnBars = nil
-- Each faded sprite's own alpha, and the alpha RuneUI last wrote on it, by its component's combined id * KEY + dynamic.
local originals = {}
local written = {}
-- Each open frame's probe by name: { id, category, dynamic, rgb, alpha, awaits }, a sprite whose look says whether the
-- frame is still restyled, and the part still without one, or false for a frame left in the game's look. nil until the
-- frame is painted, and while the client has built no sprite under it, so the next check tries again.
local probes = {}
-- The probe of the first open frame that has one, which onFrame reads; nil while nothing is restyled.
local watch = nil
-- The open frames with tabs as paintOpen last found them, the first tabbedCount of them, whose windows onFrame
-- reads. Reused, so a tick allocates nothing.
local tabbed = {}
local tabbedCount = 0

-- The component of combined id part, or its dynamic child, or nil while its interface is unloaded.
local function component(part, category, dynamic)
  return interfaces.component(part >> 16, part & 0xFFFF, category, dynamic)
end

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
  local key = target.id * KEY + dynamic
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

-- The first sprite child of combinedID as a probe expecting rgb, and when faded the alpha it reads as just
-- painted, or nil while combinedID has no sprite.
local function probeOf(combinedID, rgb, faded)
  local found = nil
  interfaces.eachChild(component(combinedID), "", function(_, child, category, dynamic)
    if found == nil and type(read(child, "spriteID")) == "number" then
      local alpha = faded and read(child, "alpha") or nil
      found = { id = combinedID, category = category, dynamic = dynamic, rgb = rgb, alpha = alpha }
    end
  end)
  return found
end

-- The opacity in percent frame draws its background at, or nil for the game's own.
local function opacityOf(frame)
  local percent = not frame.held and (opacities[frame.name] or globalOpacity)
  return percent and percent < 100 and percent or nil
end

-- Paints the sprites of combinedID, one of frame's statics, in rgb, fading those in sprites, or all when nil, to
-- share.
local function paintStatic(combinedID, rgb, fades, sprites, share)
  local c = component(combinedID)
  if c ~= nil then
    target.rgb, target.id, target.fades, target.sprites, target.alpha = rgb, combinedID, fades, sprites, share
    interfaces.eachChild(c, "", paintChild)
  end
end

-- Whether child, a sprite of one of frame's statics whose own alpha is given, is on screen. A window the game shows
-- without its frame, such as Metrics in light mode, can keep the frame's sprites. A held frame's alpha is RuneUI's.
local function shows(frame, child, alpha)
  local layout = interfaces.layoutOf(child)
  local flat = layout ~= nil
    and (layout.width == 0 and layout.widthParentPc == 0 or layout.height == 0 and layout.heightParentPc == 0)
  return not flat and read(child, "visible") ~= false and (frame.held or alpha > EPSILON)
end

-- The first sprite child of combinedID, one of frame's statics, that shows one of sprites, { [sprite] = true }, or nil.
local function spriteOf(frame, combinedID, sprites)
  local found = nil
  interfaces.eachChild(component(combinedID), "", function(_, child, _, dynamic)
    if found == nil and sprites[read(child, "spriteID")] then
      local own = math.type(dynamic) == "integer" and originals[combinedID * KEY + dynamic]
      found = shows(frame, child, own or read(child, "alpha") or 1) and child or nil
    end
  end)
  return found
end

-- What draws the colour on each part of a frame, along the edges the game's own sprites show there, and nothing on a
-- part without them, as the minimap's while it is a circle.
local BUILD = {
  border = function(c, frame)
    local line = spriteOf(frame, frame.border, interfaces.FRAME_LINES)
    if line ~= nil or spriteOf(frame, frame.border, interfaces.FRAME_SIDES) ~= nil then
      return trim.border(c, read(line, "y") or 0)
    end
  end,
  tabs = function(c, frame)
    local line = read(spriteOf(frame, frame.tabs, interfaces.FRAME_TAB_BARS), "y")
    return line and trim.tabs(c, line)
  end,
  background = function(c, frame)
    local content = spriteOf(frame, frame.background, interfaces.FRAME_CONTENTS)
    return content and trim.background(c, interfaces.layoutOf(content))
  end,
}

-- Adds the keys of shapes, on the static combinedID of an action bar's window, to drewOnBars.
local function noteDrawn(shapes, combinedID)
  drewOnBars = drewOnBars or {}
  for _, shape in ipairs(shapes) do
    local category, dynamic = read(shape.c, "categoryID"), read(shape.c, "dynamicID")
    drewOnBars[#drewOnBars + 1] =
      table.concat({ combinedID >> 16, combinedID & 0xFFFF, tostring(category), tostring(dynamic) }, ":")
  end
end

-- Draws rgb at alpha on part of frame, or nothing when rgb is nil. What is drawn there already takes the colour, unless
-- anew is true, which draws it again along the edges as they are now.
local function drawPart(frame, part, rgb, alpha, anew)
  local combinedID, parts = frame[part], drawn[frame.name]
  local shapes = parts[part]
  if shapes ~= nil and (anew or rgb == nil) then
    trim.drop(shapes)
    shapes = nil
  end
  if rgb ~= nil and shapes == nil then
    local c = component(combinedID)
    shapes = c and BUILD[part](c, frame) or nil
  end
  if shapes ~= nil then
    if frame.held and shapes.alpha ~= alpha then
      noteDrawn(shapes, combinedID)
    end
    trim.paint(shapes, rgb, alpha)
  end
  parts[part] = shapes
end

-- Draws the colours on every part of frame, its background's at its opacity. anew is as drawPart takes it.
local function drawFrame(frame, anew)
  local bare = groupHeld and frame.window & 0xFFFF == interfaces.GROUP_FRAME.window
  local line, wash = not bare and lineRgb or nil, not bare and not frame.covered and washRgb or nil
  drawn[frame.name] = drawn[frame.name] or {}
  drawPart(frame, "border", line, 1, anew)
  if frame.tabs ~= nil then
    drawPart(frame, "tabs", line, 1, anew)
  end
  drawPart(frame, "background", wash, wash and washAlpha * (opacityOf(frame) or 100) / 100, anew)
end

-- Restyles every sprite of frame, draws the colours over them and returns its probe: a background sprite while the
-- background is coloured or faded, a border sprite while only the frame is coloured or the background has no sprite
-- yet, and false for a frame left in the game's look, which reads the same before and after a lock.
local function paint(frame)
  local percent = opacityOf(frame)
  local alpha = percent and percent / 100
  local frameTint = lineRgb and DARK_FRAME or NO_TINT
  local coloured = washRgb ~= nil and not frame.covered
  local backgroundTint = coloured and DARK_BACKGROUND or alpha and FADED or NO_TINT
  paintStatic(frame.background, backgroundTint, true, nil, alpha)
  paintStatic(frame.border, frameTint, false)
  if frame.tabs ~= nil then
    paintStatic(frame.tabs, frameTint, true, nil, alpha)
    -- The game's own curve: a tab fades half again as fast as the background, and no lower than half.
    paintStatic(frame.tabs + 1, nil, true, TAB_SPRITES, percent and math.max(50, (3 * percent - 100) / 2) / 100)
  end
  drawFrame(frame, true)
  painted[frame.name] = frame
  local behind = coloured or alpha ~= nil
  local probe = behind and probeOf(frame.background, backgroundTint, alpha ~= nil)
  if probe or lineRgb == nil then
    return probe
  end
  probe = probeOf(frame.border, frameTint)
  if probe ~= nil and behind then
    probe.awaits = frame.background
  end
  return probe
end

-- Whether probe's sprite, looked up again, reads another look than it expects, or the part it awaits has a sprite now.
local function stale(probe)
  local c = component(probe.id, probe.category, probe.dynamic)
  if c == nil or read(c, "rgb") ~= probe.rgb or (probe.awaits ~= nil and probeOf(probe.awaits) ~= nil) then
    return true
  end
  if probe.alpha == nil then
    return false
  end
  local alpha = read(c, "alpha")
  return alpha ~= nil and math.abs(alpha - probe.alpha) > EPSILON
end

-- Whether frame's window is open, painting it if it was not since it opened, or if its probe reads otherwise.
local function refresh(frame)
  if read(component(frame.window), "visibleGlobal") ~= true then
    return false
  end
  local probe = probes[frame.name]
  if probe == nil or (probe and stale(probe)) then
    probes[frame.name] = paint(frame)
  end
  return true
end

-- Paints every open frame that needs it, watches the first probe and lists the open frames with tabs. Reads each
-- frame's window layer, about 90 lookups.
local function paintOpen()
  watch = nil
  tabbedCount = 0
  for _, frame in ipairs(windowframes) do
    if refresh(frame) then
      watch = watch or probes[frame.name] or nil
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
    if read(component(tabbed[i].window), "visibleGlobal") ~= true then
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

-- The keys of what trim drew on the action bars' windows since the last call, or nil.
local function takeDrewOnBars()
  local drew = drewOnBars
  drewOnBars = nil
  return drew
end

-- Runs each server tick with the appearance settings, the windows given their own opacity, { [name] = percent }, the
-- worn weapon's combat style, and whether the group window is held transparent. With restyleWindows false every window
-- takes the game's look. A new colour is drawn on every frame restyled so far, open or closed, and any other change
-- repaints the open frames, and a closed one as it opens; with nothing to restyle nothing more is read until a setting
-- changes. Returns the keys of what it drew on action bars' windows, as "interface:static:category:dynamic", whose
-- fade then has to reach them, or nil.
function windowskin.apply(appearance, saved, equippedStyle, held)
  held = held == true
  if appearance.restyleWindows == false then
    appearance, saved = GAME_LOOK, NO_OPACITIES
  end
  saved = saved or {}
  local line, wash, alpha = style.windowLook(appearance, equippedStyle)
  local global = appearance.windowOpacity or 100
  local parts = (line == nil) ~= (lineRgb == nil) or (wash == nil) ~= (washRgb == nil)
  local recolour = line ~= lineRgb or wash ~= washRgb or alpha ~= washAlpha or held ~= groupHeld
  lineRgb, washRgb, washAlpha, groupHeld = line, wash, alpha, held
  if parts or global ~= globalOpacity or opacitiesChanged(saved) then
    globalOpacity = global
    opacities = {}
    fading = global < 100
    for name, percent in pairs(saved) do
      opacities[name] = percent
      fading = fading or percent < 100
    end
    probes, watch, tabbedCount = {}, nil, 0
    idle = lineRgb == nil and washRgb == nil and not fading
    if idle then
      for _, frame in pairs(painted) do
        paint(frame)
      end
      painted, drawn = {}, {}
    end
  elseif recolour then
    for _, frame in pairs(painted) do
      drawFrame(frame)
    end
  end
  if not idle then
    paintOpen()
  end
  return takeDrewOnBars()
end

-- Runs on every rendered frame: one lookup and two reads for the probe while a frame is restyled, one of each per open
-- window with tabs and per window that draws its own frame while anything is, with that one's probe while it is open,
-- and nothing otherwise. Locking the interface replaces every frame's sprites at once, so one probe reading otherwise
-- repaints every open frame. Returns what apply does.
function windowskin.onFrame()
  if idle then
    return nil
  end
  if (watch ~= nil and stale(watch)) or tabHidden() then
    paintOpen()
  else
    for _, frame in ipairs(OWN) do
      refresh(frame)
    end
  end
  return takeDrewOnBars()
end

-- The frames the Windows page lists, every one whose alpha RuneUI does not hold elsewhere, in src/data/windowframes
-- order: { open, closed }, split by whether each window is open now. Reads each window's layer, so it runs only
-- as the page asks.
function windowskin.windows()
  local split = { open = {}, closed = {} }
  for _, frame in ipairs(windowframes) do
    if not frame.held then
      local list = read(component(frame.window), "visibleGlobal") == true and split.open or split.closed
      list[#list + 1] = frame
    end
  end
  return split
end

-- Takes src/ui/windowtrim, once at load.
function windowskin.drawWith(windowtrim)
  trim = windowtrim
end

-- Writes the game's look back to every frame restyled, on shutdown.
function windowskin.restore()
  windowskin.apply(GAME_LOOK, NO_OPACITIES)
end

return windowskin
