-- Restyles the game's window frames, listed by src/data/windowframes. A coloured frame's or background's own sprites
-- take a dark tint, and src/ui/windowtrim draws the colour over them, since a tint of the game's brown can only darken
-- it. A window below 100 opacity fades its background and tab strip.
--
-- In any look but the game's, a bar brighter than the frame's lines marks the open tab of windows that share a frame,
-- since the game marks it by covering the line under it, which a faded tab does only in part. A window on its own has a
-- tab too, which the game does not show, and gets no bar. The bar is built on the window, never on its tabs: the game
-- counts what is there to tell its tabs apart, so one more part stops them switching.
--
-- Locking or unlocking the interface replaces every frame's sprites and destroys what is drawn on them, so each check
-- looks a sprite up again. A tab switch shows the next window on the same frame, and a window that draws its own frame,
-- such as the escape menu, builds it as it opens. So onFrame reads one restyled sprite and the layer of each of those
-- windows on every rendered frame. A window that opens otherwise is restyled on the next server tick, as is one whose
-- tabs the game builds anew, such as when another is docked with it.
--
-- Each window looks as all of them do unless it has a style of its own, from src/settings/savedwindows. Game for both
-- colours of every window with all at 100, or restore on shutdown, writes the game's look back.
local actionbars = require("src/game/actionbars")
local colour = require("src/lib/colour")
local gameribbon = require("src/game/gameribbon")
local interfaces = require("src/game/interfaces")
local style = require("src/settings/style")
local windowframes = require("src/data/windowframes")
local windowsprites = require("src/game/windowsprites")

local windowskin = {}

-- The windows that draw their own frame.
local OWN = {}
for _, frame in ipairs(windowframes) do
  if frame.of ~= nil then
    OWN[#OWN + 1] = frame
  end
end

local read = interfaces.read
local component = interfaces.combined
-- The tints a sprite takes in place of a coloured window's: none, and a faded background, which looks the same but
-- reads otherwise once the game puts a new sprite in its place.
local NO_TINT = 0xffffff
local FADED = 0xfffffe
local TINTS = style.WINDOW_TINTS
-- Settings that leave every window in the game's look, and no window with a style of its own.
local GAME_LOOK = { windowFrameColour = "game", windowBackgroundColour = "game", windowOpacity = 100 }
local NO_STYLES = {}
-- src/ui/windowtrim, which main.lua hands over as src/ui sits above this folder.
local trim = nil
-- How windows are wanted: line, the rgb of the lines round them, wash, the rgb over their background, alpha, that
-- one's, and opacity, the background's in percent. Each rgb is nil for the game's own look. sharedLook is every
-- window's, but for those with a style of their own, whose looks ownLooks has by name.
local sharedLook = { opacity = 100 }
local ownLooks = {}
-- Whether every window is in the game's look, so there is nothing to keep restyled.
local idle = true
-- Frames restyled since every window was last in the game's look, by name, so closed ones are put back too.
local painted = {}
-- What trim drew on each of those frames by name, as { border, tabs, mark, background }, each nil while there is none,
-- with marks, whether the tab that shows is to have its bar, the mark. That one's shapes also have what tabMoved looks
-- up.
local drawn = {}
-- Whether each window is held transparent, by its frame's name, which leaves that frame undrawn and its alpha alone.
local heldNow = {}
-- Each open frame's probe by name, a src/game/windowsprites one whose look says whether the frame is still restyled, or
-- false for one whose sprites are in the game's look. nil until the frame is painted, and while the client has built no
-- sprite under it, so the next check tries again.
local probes = {}
-- The probe of the first open frame that has one, which onFrame reads; nil while nothing is restyled.
local watch = nil
-- The open frames with tabs as paintOpen last found them, the first tabbedCount of them, whose windows onFrame
-- reads. Reused, so a tick allocates nothing.
local tabbed = {}
local tabbedCount = 0

-- Runs change(frame) with its window as if RuneUI faded nothing of it, and returns what it does.
local function redraw(change, frame)
  local fades = frame.name == "BUTTONS_WINDOW" and gameribbon or actionbars
  return fades.redraw(change, frame)
end

local function lookOf(frame)
  return ownLooks[frame.name] or sharedLook
end

-- Whether look is the game's own.
local function isGames(look)
  return look.line == nil and look.wash == nil and look.opacity == 100
end

-- The opacity in percent frame draws its background at, or nil for the game's own.
local function opacityOf(frame)
  local percent = lookOf(frame).opacity
  return not frame.held and not heldNow[frame.name] and percent < 100 and percent or nil
end

-- The ids child, one of a static's dynamic children, is looked up by.
local function idsOf(child)
  return { category = read(child, "categoryID"), dynamic = read(child, "dynamicID") }
end

-- Whether frame's window shares its frame with another, so that its tabs show.
local function isShared(frame)
  return (interfaces.tabCount(component(frame.tabRow)) or 0) > 1
end

-- The background of the tab that shows in frame's window, or nil while the window is on its own.
local function openTab(frame)
  return isShared(frame) and windowsprites.find(frame.tabRow, interfaces.TAB_SELECTED, frame.held) or nil
end

local function whole(n)
  return math.floor(n + 0.5)
end

-- The left and top of c on the screen, each nil when it does not read.
local function placeOf(c)
  local at = read(c, "xyGlobal")
  return read(at, "x"), read(at, "y")
end

-- Where tab, one of frame's, is on its window, in whole units: x, y, width and height, or nil while it is out of
-- sight. A window too narrow for its tabs scrolls them, and only the part of tab between their ends counts.
local function tabBox(frame, tab)
  local row = component(frame.tabRow)
  local left, top = placeOf(component(frame.window))
  local x, y = placeOf(tab)
  local start = placeOf(row)
  local width, height, reach = read(tab, "width"), read(tab, "height"), read(row, "width")
  if left and top and x and y and start and width and height and reach then
    local from, to = math.max(x, start), math.min(x + width, start + reach)
    if to - from > trim.TAB_SIDES then
      return whole(from - left), whole(y - top), whole(to - from), height
    end
  end
end

-- The colour of the bar in shapes, frame's mark, looked up again, so nil or another once the game has destroyed it.
local function barReads(frame, shapes)
  return read(component(frame.window, shapes.bar.category, shapes.bar.dynamic), "rgb")
end

-- Whether frame has to draw the bar under its tab again. Docking a window with it, closing one of its tabs or scrolling
-- them moves the tabs, and leaves the sprites its probe reads as they were.
local function tabMoved(frame)
  local parts = drawn[frame.name]
  if parts == nil or not parts.marks then
    return false
  end
  local shapes = parts.mark
  if shapes == nil then
    return tabBox(frame, openTab(frame)) ~= nil
  end
  local tab = component(frame.tabRow, shapes.tab.category, shapes.tab.dynamic)
  local x, y, width = tabBox(frame, tab)
  return not isShared(frame)
    or not interfaces.TAB_SELECTED[read(tab, "spriteID")]
    or x ~= shapes.x
    or y ~= shapes.y
    or width ~= shapes.width
    or barReads(frame, shapes) ~= shapes.reads
end

-- What draws the colour on each part of a frame, along the edges the game's own sprites show there, and nothing on a
-- part without them, as the minimap's while it is a circle.
local BUILD = {
  border = function(c, frame)
    local line = windowsprites.find(frame.border, interfaces.FRAME_LINES, frame.held)
    if line ~= nil or windowsprites.find(frame.border, interfaces.FRAME_SIDES, frame.held) ~= nil then
      return trim.border(c, read(line, "y") or 0)
    end
  end,
  tabs = function(c, frame)
    local line = read(windowsprites.find(frame.tabs, interfaces.FRAME_TAB_BARS, frame.held), "y")
    return line and trim.tabs(c, line)
  end,
  mark = function(c, frame)
    local tab = openTab(frame)
    local x, y, width, height = tabBox(frame, tab)
    if x ~= nil then
      local shapes = trim.tab(c, { x = x, y = y, width = width, height = height })
      shapes.tab, shapes.x, shapes.y, shapes.width, shapes.bar = idsOf(tab), x, y, width, idsOf(shapes[1].c)
      return shapes
    end
  end,
  background = function(c, frame)
    local content = windowsprites.find(frame.background, interfaces.FRAME_CONTENTS, frame.held)
    return content and trim.background(c, interfaces.layoutOf(content))
  end,
}

-- Draws rgb at alpha on part of frame, or nothing when rgb is nil. What is drawn there already takes the colour, unless
-- anew is true, which draws it again along the edges as they are now. The mark goes on the window itself.
local function drawPart(frame, part, rgb, alpha, anew)
  local parts = drawn[frame.name]
  local shapes = parts[part]
  if shapes ~= nil and (anew or rgb == nil) then
    trim.drop(shapes)
    shapes = nil
  end
  if rgb ~= nil and shapes == nil then
    local c = component(frame[part] or frame.window)
    shapes = c and BUILD[part](c, frame) or nil
  end
  if shapes ~= nil then
    trim.paint(shapes, rgb, alpha)
  end
  parts[part] = shapes
end

-- Draws the colours on every part of frame, its background's at its opacity. anew is as drawPart takes it.
local function drawFrame(frame, anew)
  local bare = heldNow[frame.name] == true
  local look = lookOf(frame)
  local line, wash = not bare and look.line or nil, not bare and not frame.covered and look.wash or nil
  local parts = drawn[frame.name] or {}
  drawn[frame.name] = parts
  drawPart(frame, "border", line, 1, anew)
  if frame.tabs ~= nil then
    drawPart(frame, "tabs", line, 1, anew)
    parts.marks = not bare and not isGames(look)
    drawPart(frame, "mark", parts.marks and colour.brighter(line or style.GAME_WINDOW.frame) or nil, 1, anew)
    if parts.mark ~= nil then
      parts.mark.reads = barReads(frame, parts.mark)
    end
  end
  drawPart(frame, "background", wash, wash and look.alpha * (opacityOf(frame) or 100) / 100, anew)
end

-- Restyles every sprite of frame, draws the colours over them and returns its probe: a background sprite while the
-- background is coloured or faded, a border sprite while only the frame is coloured or the background has no sprite
-- yet, and false for one whose sprites are left in the game's look, which read the same before and after a lock. The
-- probe of a window RuneUI can fade leaves out its alpha, which changes as it does. Runs through redraw, as drawFrame
-- does.
local function paint(frame)
  local look, percent = lookOf(frame), opacityOf(frame)
  local alpha = percent and percent / 100
  local frameTint = look.line and TINTS.frame or NO_TINT
  local coloured = look.wash ~= nil and not frame.covered
  local backgroundTint = coloured and TINTS.background or alpha and FADED or NO_TINT
  windowsprites.paint({ id = frame.background, rgb = backgroundTint, fades = true, alpha = alpha })
  windowsprites.paint({ id = frame.border, rgb = frameTint })
  if frame.tabs ~= nil then
    windowsprites.paint({ id = frame.tabs, rgb = frameTint, fades = true, alpha = alpha })
    -- Of the tabs, only the backgrounds fade. The game's own curve: half again as fast as the window's background, and
    -- no lower than half.
    local tabAlpha = percent and math.max(50, (3 * percent - 100) / 2) / 100
    windowsprites.paint({ id = frame.tabRow, fades = true, sprites = interfaces.TAB_SPRITES, alpha = tabAlpha })
  end
  drawFrame(frame, true)
  painted[frame.name] = frame
  local behind = coloured or alpha ~= nil
  local probe = behind and windowsprites.probe(frame.background, backgroundTint, alpha ~= nil and not frame.fades)
  if probe or look.line == nil then
    return probe
  end
  probe = windowsprites.probe(frame.border, frameTint)
  if probe ~= nil and behind then
    probe.awaits = frame.background
  end
  return probe
end

-- Whether frame's window is open, painting it if it was not since it opened, or if its probe or its tabs read
-- otherwise.
local function refresh(frame)
  local window = component(frame.window)
  if read(window, "visibleGlobal") ~= true then
    return false
  end
  local probe = probes[frame.name]
  if probe == nil or (probe and windowsprites.stale(probe)) or tabMoved(frame) then
    if not interfaces.isOpen(window) then
      return false
    end
    probes[frame.name] = redraw(paint, frame)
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

-- Has look hold what appearance and own, one window's style or nil, come to, and returns whether a colour it draws
-- changed, and whether the game's own sprites have to change with it.
local function restyle(look, appearance, equippedStyle, own)
  local line, wash, alpha, opacity = style.windowLook(appearance, equippedStyle, own)
  local recolour = line ~= look.line or wash ~= look.wash or alpha ~= look.alpha
  local repaint = (line == nil) ~= (look.line == nil) or (wash == nil) ~= (look.wash == nil) or opacity ~= look.opacity
  look.line, look.wash, look.alpha, look.opacity = line, wash, alpha, opacity
  return recolour, repaint
end

-- Restyles sharedLook and the look of each window in styles, { [name] = own }, and returns what restyle does for them
-- all.
local function restyleAll(appearance, equippedStyle, styles)
  local recolour, repaint = restyle(sharedLook, appearance, equippedStyle)
  for name, own in pairs(styles) do
    ownLooks[name] = ownLooks[name] or {}
    local colours, sprites = restyle(ownLooks[name], appearance, equippedStyle, own)
    recolour, repaint = recolour or colours, repaint or sprites
  end
  for name in pairs(ownLooks) do
    if styles[name] == nil then
      ownLooks[name], repaint = nil, true
    end
  end
  return recolour, repaint
end

local function allGames()
  for _, look in pairs(ownLooks) do
    if not isGames(look) then
      return false
    end
  end
  return isGames(sharedLook)
end

-- Notes held, as apply takes it, and paints each restyled window for which that changed, also one out of sight, so a
-- window is at its own alphas before its hold starts.
local function noteHeld(held)
  for name, on in pairs(held) do
    if on ~= (heldNow[name] == true) then
      heldNow[name] = on
      probes[name] = painted[name] and redraw(paint, painted[name])
    end
  end
end

-- Runs each server tick with the appearance settings, the windows with a style of their own, { [name] = own } as
-- src/settings/savedwindows gives them, the worn weapon's combat style, and held, { [name] = on }, whether each window
-- RuneUI can hold transparent is now, or nil for no change. With restyleWindows false every window takes the game's
-- look. A new colour is drawn on every frame restyled so far, open or closed, and any other change repaints the open
-- frames, and a closed one as it opens; with nothing to restyle nothing more is read until a setting changes.
function windowskin.apply(appearance, styles, equippedStyle, held)
  if appearance.restyleWindows == false then
    appearance, styles = GAME_LOOK, NO_STYLES
  end
  local recolour, repaint = restyleAll(appearance, equippedStyle, styles or NO_STYLES)
  noteHeld(held or NO_STYLES)
  if repaint then
    probes, watch, tabbedCount = {}, nil, 0
    idle = allGames()
    if idle then
      for _, frame in pairs(painted) do
        redraw(paint, frame)
      end
      painted, drawn = {}, {}
    end
  elseif recolour then
    for _, frame in pairs(painted) do
      redraw(drawFrame, frame)
    end
  end
  if not idle then
    paintOpen()
  end
end

-- Runs on every rendered frame: one lookup and two reads for the probe while a frame is restyled, one of each per
-- open window with tabs and per window that draws its own frame while anything is, with that one's probe while it is
-- open and a few reads more once the game has closed it, and nothing otherwise. Locking the interface replaces every
-- frame's sprites at once, so one probe reading otherwise repaints every open frame.
function windowskin.onFrame()
  if idle then
    return
  end
  if (watch ~= nil and windowsprites.stale(watch)) or tabHidden() then
    paintOpen()
  else
    for _, frame in ipairs(OWN) do
      refresh(frame)
    end
  end
end

-- The frames the Window skins page lists, every one whose alpha RuneUI does not hold elsewhere, in
-- src/data/windowframes order: { open, closed }, split by whether each window is open now. Reads each window's layer,
-- so it runs only as the page asks.
function windowskin.windows()
  local split = { open = {}, closed = {} }
  for _, frame in ipairs(windowframes) do
    if not frame.held then
      local window = component(frame.window)
      local open = read(window, "visibleGlobal") == true and interfaces.isOpen(window)
      local list = open and split.open or split.closed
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
  windowskin.apply(GAME_LOOK, NO_STYLES)
end

return windowskin
