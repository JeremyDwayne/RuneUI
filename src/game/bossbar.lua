-- The game's boss bar, which it shows at the top of the screen in a boss fight: read gives what it shows now for
-- RuneUI's boss frame, and hold keeps it out of sight while that frame stands in for it. How full each bar is comes
-- from vars, and the colours, phase marks, text and icons from the bar's own components.
local adapter = require("src/game/adapter")
local bossparts = require("src/game/bossparts")
local buffbars = require("src/game/buffbars")
local interfaces = require("src/game/interfaces")
local style = require("src/settings/style")
local transparency = require("src/game/transparency")
local util = require("src/lib/util")

local bossbar = {}

local read = interfaces.read
local component = interfaces.component

-- The colour of a health bar the game gives none.
local GREEN = 0x11ff00
-- How much of black the picture the game tints for a health bar mixes into the tint.
local SHADE = 0.4
-- Phase marks are read to half a percent, about a pixel of the game's bar.
local MARK_STEPS = 200
-- Seconds after a server tick with a boss in which the client is followed on every frame. It outlasts a tick, and the
-- 0.3 s the game takes to fade the bar out.
local FOLLOW_SECONDS = 1.2

-- The struct of the boss whose bar is up, or nil while none is.
local function activeStruct()
  local struct = adapter.playerVar("ACTIVITY_PROGRESS_BAR_ACTIVE_STRUCT")
  return struct ~= nil and struct ~= -1 and struct or nil
end

-- Whether the bar's second health bar is in use, for a second boss in the same fight.
local function hasSecond()
  local value = adapter.playerVar("ACTIVITY_PROGRESS_BAR_EXTENSION_SECOND_HEALTH_BAR_PROGRESS")
  local max = adapter.playerVar("ACTIVITY_PROGRESS_BAR_EXTENSION_SECOND_HEALTH_BAR_MAX_PROGRESS")
  return value ~= nil and value ~= -1 and max ~= nil and max ~= -1, value, max
end

-- Whether the game leaves the name off the bar of the boss now fought, as it does for two bosses who share one.
local hidesName = interfaces.guarded(function()
  local struct = var.VarPlayer.ACTIVITY_PROGRESS_BAR_ACTIVE_STRUCT.value
  return struct:HasParam(config.Param.ACTIVITY_PROGRESS_BAR_HIDE_NAME)
end)

-- The static of interface interfaceID while the game shows it, or nil.
local function shown(interfaceID, staticID)
  local c = component(interfaceID, staticID)
  return c ~= nil and read(c, "visibleGlobal") == true and c or nil
end

-- The text of a label the game shows, on one line and without tags, or nil.
local function textOf(interfaceID, staticID)
  local c = staticID and shown(interfaceID, staticID)
  local text = c and read(c, "content")
  text = type(text) == "string" and util.plain(text:gsub("<br>", " ")):match("^%s*(.-)%s*$") or ""
  return text ~= "" and text or nil
end

-- The colour a component shows, as dark as the game draws it where shaded, or nil while it is not shown.
local function colourOf(interfaceID, staticID, shaded)
  local c = shown(interfaceID, staticID)
  local rgb = c and read(c, "rgb")
  return rgb and (shaded and style.mix(rgb, 0x000000, SHADE) or rgb)
end

-- Where the phase marks on part, a src/game/bossparts health bar, sit, as shares of the bar.
local function marksOf(part)
  local marks = {}
  local left, _, width = adapter.box(component(part.id, part.markLayer))
  for staticID = part.marks[1], left and part.marks[2] or -1 do
    local x, _, w = adapter.box(component(part.id, staticID))
    local share = x and (x + (w - 1) / 2 - left) / width
    if share and share > 0 and share < 1 then
      marks[#marks + 1] = math.floor(share * MARK_STEPS + 0.5) / MARK_STEPS
    end
  end
  return marks
end

-- What part, a src/game/bossparts health bar or nil, shows beside how full it is, as { name, colour, missing, marks }:
-- missing is the colour behind the fill, nil for the game's black.
local function healthBar(part)
  if part == nil then
    return { colour = style.mix(GREEN, 0x000000, SHADE), marks = {} }
  end
  return {
    name = textOf(part.id, part.name),
    colour = colourOf(part.id, part.fill, true) or style.mix(GREEN, 0x000000, SHADE),
    missing = colourOf(part.id, part.underlay, true),
    marks = marksOf(part),
  }
end

local function linesNow()
  local lines = {}
  for _, line in ipairs(bossparts.LINES) do
    lines[#lines + 1] = textOf(line.id, line.text)
  end
  return lines
end

local function barsNow()
  local bars = {}
  for _, bar in ipairs(bossparts.BARS) do
    if shown(bar.id, bar.root) then
      local value, max = bar.value and adapter.playerVar(bar.value), bar.max and adapter.playerVar(bar.max)
      if bar.fill then
        local fill = component(bar.id, bar.fill)
        value, max = fill and read(fill, "width"), bar.whole
      end
      if value and max and max > 0 then
        bars[#bars + 1] = {
          text = textOf(bar.id, bar.text),
          value = value,
          max = max,
          colour = bar.rgb or colourOf(bar.id, bar.tint, bar.shaded) or GREEN,
        }
      end
    end
  end
  return bars
end

local function iconsNow()
  local icons = bossparts.ICON_BAR and adapter.barReads(bossparts.ICON_BAR) or {}
  for _, icon in ipairs(bossparts.ICONS) do
    local c = shown(icon.id, icon.icon)
    local sprite = c and adapter.iconOf(c)
    if sprite and sprite ~= -1 then
      icons[#icons + 1] = { sprite = sprite, label = textOf(icon.id, icon.text) }
    end
  end
  return icons
end

-- What the game's boss bar shows, as src/track/bossbar takes it, or nil while it is not up:
-- - struct, the boss's, and whether the game leaves the number off its bar, as hidesNumber
-- - health, secondary and shield, each { value, max }, one of which fills the bar
-- - main, and second for a second boss or nil, each { name, colour, missing, marks }, second with value and max too
-- - lines, the texts beside the bar, bars under it, each { text, value, max, colour }, and icons, each
--   { sprite, label } with minus an item's id for one that shows an item
function bossbar.read()
  local struct = activeStruct()
  if struct == nil then
    return nil
  end
  local function pair(value, max)
    return {
      value = adapter.playerVar("ACTIVITY_PROGRESS_BAR_ACTIVE_" .. value) or 0,
      max = adapter.playerVar("ACTIVITY_PROGRESS_BAR_ACTIVE_" .. max) or 0,
    }
  end
  local main = healthBar(bossparts.MAIN)
  if hidesName() then
    main.name = nil
  end
  local both, value, max = hasSecond()
  local second = both and healthBar(bossparts.SECOND) or nil
  if second then
    second.value, second.max = value, max
  end
  return {
    struct = struct,
    hidesNumber = (adapter.playerVar("ACTIVITY_PROGRESS_BAR_HIDE_PROGRESS") or 0) ~= 0,
    health = pair("PROGRESS", "MAX_PROGRESS"),
    secondary = pair("SECONDARY_PROGRESS", "SECONDARY_MAX_PROGRESS"),
    shield = pair("SHIELD", "MAX_SHIELD"),
    main = main,
    second = second,
    lines = linesNow(),
    bars = barsNow(),
    icons = iconsNow(),
  }
end

-- Holds a health bar's interface, part, transparent. The game fades some of it in as inUse becomes true and out after,
-- so what those read when RuneUI took over may be anywhere between: they go back to where the fade ends.
local function holdHealth(part, inUse)
  local faded = {}
  for _, staticID in ipairs(part.faded) do
    faded[staticID] = true
  end
  return transparency.hold({
    id = part.id,
    last = part.last,
    watched = part.watched,
    tips = { 0, part.last },
    rests = function(staticID)
      if staticID == part.trail then
        return 0
      end
      return faded[staticID] and (inUse() and 1 or 0) or nil
    end,
  })
end

-- Holds the whole boss bar out of sight, still updating, with the overlays a few bosses add to it. Returns
-- { hide(hidden), keep(seconds), watch() } as src/game/buffbars does. The game shows the bar again as each boss
-- appears, so keep reads it on every frame of a boss fight, and nothing the rest of the time.
function bossbar.hold()
  local bars, overlays = {}, {}
  if bossparts.MAIN then
    bars[#bars + 1] = holdHealth(bossparts.MAIN, function()
      return activeStruct() ~= nil
    end)
  end
  if bossparts.SECOND then
    bars[#bars + 1] = holdHealth(bossparts.SECOND, function()
      return activeStruct() ~= nil and (hasSecond())
    end)
  end
  for _, overlay in ipairs(bossparts.OVERLAYS) do
    overlays[#overlays + 1] =
      transparency.hold({ id = overlay.id, last = overlay.last, watched = { { overlay.root } } })
  end
  local icons = bossparts.ICON_BAR and buffbars.hold(bossparts.ICON_BAR)
  -- Seconds left to follow the client for.
  local following = 0

  local b = {}

  function b.hide(hidden)
    for _, list in ipairs({ bars, overlays }) do
      for _, held in ipairs(list) do
        held.hide(hidden)
      end
    end
    if icons then
      icons.hide(hidden)
    end
    if hidden and activeStruct() then
      following = FOLLOW_SECONDS
    end
  end

  function b.keep(seconds)
    if following <= 0 then
      return
    end
    following = following - seconds
    for _, held in ipairs(bars) do
      held.keep()
    end
    if icons then
      icons.keep(seconds)
    end
  end

  function b.watch()
    if icons and following > 0 then
      icons.watch()
    end
  end

  return b
end

return bossbar
