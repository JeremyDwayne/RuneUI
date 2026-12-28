-- The game's boss bar, which it shows at the top of the screen in a boss fight: read gives what it shows now for
-- RuneUI's boss frame, and hold keeps it out of sight while that frame stands in for it. How full each bar is comes
-- from vars, the boss's colours from its struct, and the phase marks, text, icons and the rest of the colours from the
-- bar's own components.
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
-- For each value that can fill the bar, the param of the boss's struct with its colour and what the game takes for a
-- boss without one. override is the var that stands in for it while it is not -1.
local COLOURS = {
  health = { param = "ACTIVITY_PROGRESS_BAR_COLOUR", rgb = GREEN },
  secondary = {
    param = "ACTIVITY_PROGRESS_BAR_SECONDARY_COLOUR",
    rgb = 0x383030,
    override = "ACTIVITY_PROGRESS_BAR_ACTIVE_SECONDARY_PROGRESS_BAR_COLOUR_OVERRIDE",
  },
  shield = { param = "ACTIVITY_PROGRESS_BAR_SHIELD_COLOUR", rgb = 0x37ffff },
}
-- How much of black the picture the game tints for a health bar mixes into the tint.
local SHADE = 0.4
-- Phase marks are read to half a percent, about a pixel of the game's bar.
local MARK_STEPS = 200
-- Seconds after a server tick with a boss in which the client is followed on every frame, two ticks to leave no gap.
local FOLLOW_SECONDS = 1.2

-- The struct of the boss whose bar is up, or nil while none is.
local function activeStruct()
  local struct = adapter.playerVar("ACTIVITY_PROGRESS_BAR_ACTIVE_STRUCT")
  return struct ~= nil and struct ~= -1 and struct or nil
end

-- Whether the boss now fought has a second one beside it.
local isPair = interfaces.guarded(function()
  local struct = var.VarPlayer.ACTIVITY_PROGRESS_BAR_ACTIVE_STRUCT.value
  return struct:HasParam(config.Param.ACTIVITY_PROGRESS_BAR_SECOND_HEALTHBAR)
end)

-- The colour the boss now fought has for param, a param's name, or nil.
local ownColour = interfaces.guarded(function(param)
  local struct = var.VarPlayer.ACTIVITY_PROGRESS_BAR_ACTIVE_STRUCT.value
  local colour = config.Param[param]
  return struct:HasParam(colour) and struct:GetParamValue(colour) or nil
end)

-- Whether the bar's second health bar is in use, with the health on it and its most. Its vars keep what they had into
-- fights without one.
local function hasSecond()
  local value = adapter.playerVar("ACTIVITY_PROGRESS_BAR_EXTENSION_SECOND_HEALTH_BAR_PROGRESS")
  local max = adapter.playerVar("ACTIVITY_PROGRESS_BAR_EXTENSION_SECOND_HEALTH_BAR_MAX_PROGRESS")
  return isPair() and value ~= nil and value ~= -1 and max ~= nil and max ~= -1, value, max
end

-- The static of interface interfaceID while the game shows it, or nil.
local function shown(interfaceID, staticID)
  local c = component(interfaceID, staticID)
  return c ~= nil and read(c, "visibleGlobal") == true and c or nil
end

-- The text of a label the game shows, on one line and without tags, or nil.
local function textOf(interfaceID, staticID)
  local c = staticID and shown(interfaceID, staticID)
  local text = c and read(c, "content")
  text = type(text) == "string" and util.plain(text:gsub("<br>", " ")):gsub("%s+", " "):match("^ ?(.-) ?$") or ""
  return text ~= "" and text or nil
end

-- rgb as dark as the game draws a health bar tinted with it.
local function shade(rgb)
  return style.mix(rgb, 0x000000, SHADE)
end

-- The colour a component shows, as dark as the game draws it where shaded, or nil while it is not shown.
local function colourOf(interfaceID, staticID, shaded)
  local c = shown(interfaceID, staticID)
  local rgb = c and read(c, "rgb")
  return rgb and (shaded and shade(rgb) or rgb)
end

-- The colour the bar takes while name, a COLOURS key, fills it. The bar itself does not say: for the seconds it fades
-- in, the game paints it in the health's colour on every frame, whatever fills it.
local function fillColour(name)
  local colour = COLOURS[name]
  local rgb = colour.override and adapter.playerVar(colour.override)
  if rgb == nil or rgb == -1 then
    rgb = ownColour(colour.param) or colour.rgb
  end
  return shade(math.tointeger(rgb))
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

-- What part, a src/game/bossparts health bar or nil, shows beside its fill, as { name, missing, marks }: missing is the
-- colour behind the fill, nil for the game's black.
local function healthBar(part)
  if part == nil then
    return { marks = {} }
  end
  return {
    name = textOf(part.id, part.name),
    missing = colourOf(part.id, part.underlay, true),
    marks = marksOf(part),
  }
end

-- The text of the first of boxes, a bossparts list, that shows one, or nil.
local function boxText(boxes)
  for _, box in ipairs(boxes) do
    local text = textOf(box.id, box.text)
    if text then
      return text
    end
  end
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

-- The name of the second boss, or nil when the first bar names both, where the game leaves the second's out of sight.
local function secondName()
  local name = textOf(bossparts.SECOND.id, bossparts.SECOND.name)
  local first = bossparts.MAIN and textOf(bossparts.MAIN.id, bossparts.MAIN.name)
  return name ~= first and name or nil
end

-- The icons on the icon bar in the order the game shows them. A new one takes any free slot, which the game then moves
-- to where it belongs.
local function slotsNow()
  local icons = bossparts.ICON_BAR and adapter.barReads(bossparts.ICON_BAR) or {}
  for _, icon in ipairs(icons) do
    local x, y = adapter.box(component(bossparts.ICON_BAR.id, icon.slot))
    icon.x, icon.y = x or 0, y or 0
  end
  table.sort(icons, function(a, b)
    if a.y ~= b.y then
      return a.y < b.y
    elseif a.x ~= b.x then
      return a.x < b.x
    end
    return a.slot < b.slot
  end)
  return icons
end

local function iconsNow()
  local icons = slotsNow()
  for _, icon in ipairs(bossparts.ICONS) do
    local c = shown(icon.id, icon.icon)
    local sprite = c and adapter.iconOf(c)
    if sprite and sprite ~= -1 then
      icons[#icons + 1] = { sprite = sprite, label = textOf(icon.id, icon.text) }
    end
  end
  return icons
end

-- What the game's boss bar shows, as src/track/bossmodel takes it, or nil while it is not up:
-- - struct, the boss's, and whether the game leaves the number off its bar, as hidesNumber
-- - health, secondary and shield, each { value, max, colour }, one of which fills the bar
-- - main, and second for a second boss or nil, each { name, missing, marks }, second with value, max and colour too
-- - phase and enrage, the texts beside the bar or nil, and bars under it, each { text, value, max, colour }
-- - icons, each { sprite, label }, sprite being minus an item's id for an item, nil unless filled is true
function bossbar.read(filled)
  local struct = activeStruct()
  if struct == nil then
    return nil
  end
  local function filling(name, value, max)
    return {
      value = adapter.playerVar("ACTIVITY_PROGRESS_BAR_ACTIVE_" .. value) or 0,
      max = adapter.playerVar("ACTIVITY_PROGRESS_BAR_ACTIVE_" .. max) or 0,
      colour = fillColour(name),
    }
  end
  local both, value, max = hasSecond()
  local second = both and bossparts.SECOND and healthBar(bossparts.SECOND) or nil
  if second then
    second.name, second.value, second.max = secondName(), value, max
    second.colour = colourOf(bossparts.SECOND.id, bossparts.SECOND.fill, true) or shade(GREEN)
  end
  return {
    struct = struct,
    hidesNumber = (adapter.playerVar("ACTIVITY_PROGRESS_BAR_HIDE_PROGRESS") or 0) ~= 0,
    health = filling("health", "PROGRESS", "MAX_PROGRESS"),
    secondary = filling("secondary", "SECONDARY_PROGRESS", "SECONDARY_MAX_PROGRESS"),
    shield = filling("shield", "SHIELD", "MAX_SHIELD"),
    main = healthBar(bossparts.MAIN),
    second = second,
    phase = boxText(bossparts.PHASE),
    enrage = boxText(bossparts.ENRAGE),
    bars = barsNow(),
    icons = filled and iconsNow() or nil,
  }
end

-- Holds a health bar's interface, part, transparent. The game takes seconds to fade some of it in, so what those read
-- when RuneUI took over may be anywhere between: they go back to where the fade ends, in sight if shows(staticID).
local function holdHealth(part, shows)
  return transparency.hold({
    id = part.id,
    last = part.last,
    watched = { { part.root } },
    fades = part.faded,
    tips = { 0, part.last },
    rests = function(staticID)
      if util.indexOf(part.faded, staticID) then
        return shows(staticID) and 1 or 0
      end
      return staticID == part.trail and 0 or nil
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
    -- The game fades this one in with the first, and with no second boss hides the layer it is on.
    bars[#bars + 1] = holdHealth(bossparts.SECOND, function(staticID)
      local nameless = util.indexOf(bossparts.SECOND.plate, staticID) and hasSecond() and secondName() == nil
      return activeStruct() ~= nil and not nameless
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
    if icons then
      icons.watch()
    end
  end

  return b
end

return bossbar
