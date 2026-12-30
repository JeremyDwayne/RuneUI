-- The damage meter's abilities: a row each with its icon, its name and its casts on a bar in its combat style's colour,
-- as long as its share of the most casts, and a scrollbar past what fits.
local cooldowns = require("src/track/cooldowns")
local draw = require("src/ui/draw")
local paint = require("src/ui/paint")
local savedappearance = require("src/settings/savedappearance")
local scrollbar = require("src/ui/scrollbar")
local style = require("src/settings/style")
local tileicon = require("src/settings/tileicon")

local meterrows = {}

local set = draw.set
local pos = draw.pos
local size = draw.size
local opaque = draw.opaque
local textConfig = draw.textConfig

local MOST = savedappearance.METER_ROWS.max
local ROW_H = 20
meterrows.H = ROW_H
-- The space inside the meter's edges and between its parts, and the colours of an empty bar and of a tile's edge, which
-- src/elements/meter draws with too.
meterrows.PAD, meterrows.GAP = 8, 6
meterrows.TRACK, meterrows.TILE_EDGE = 0x2a3238, 0x8a94a0
local PAD, GAP, TRACK, TILE_EDGE = meterrows.PAD, meterrows.GAP, meterrows.TRACK, meterrows.TILE_EDGE
local ICON = 18
local COUNT_W = 26
-- The fewest rows that fit a scrollbar beside them.
local BAR_ROWS = 3
-- The bar of an ability of no combat style, such as a defensive one.
local FILL = 0x5c6670

-- An ability's first two letters, drawn on its tile while it has no icon.
local function initials(name)
  return (name or ""):sub(1, 2)
end

-- The rows on layer. redraw() runs as they scroll, for the caller to show them again.
function meterrows.create(layer, redraw)
  local canvas = draw.new(ui.Canvas, layer)
  local icons = {}
  for i = 1, MOST do
    icons[i] = draw.new(ui.Sprite, layer)
    set(icons[i], "hidden", true)
  end
  local rows = {}
  local configs = nil
  -- How far the abilities are scrolled and the scrollbar with its layer, how many rows it spans,
  -- whether it shows, and the scroll and content height it was last set to.
  local scroll = 0
  local bar, barLayer, barRows = nil, nil, nil
  local barShown = false
  local barScroll, barContent = nil, nil
  -- The abilities the rows were last painted for.
  local shownKeys = {}
  local shownCasts = {}

  -- Draws fit abilities from the one after first at y, nil for none, clear of the scrollbar while it shows.
  local function paintRows(w, h, y, abilities, first, fit)
    local right = barShown and scrollbar.WIDTH + 2 or 0
    local top = abilities[1] and abilities[1].casts or 1
    local stale = draw.stale(canvas, y, first, w, right, top, configs)
    for i = 1, MOST do
      local ability = i <= fit and abilities[first + i] or nil
      if shownKeys[i] ~= (ability and ability.key) or shownCasts[i] ~= (ability and ability.casts) then
        stale = true
      end
    end
    if not stale then
      return
    end
    size(canvas, w, h)
    canvas:Clear()
    local edge = draw.px(canvas, 1)
    local barX = PAD + ICON + GAP
    local barW = w - PAD - right - barX
    -- The count sits in the bar's right end, and the name in the rest.
    local countX = barX + barW - GAP - COUNT_W
    for i = 1, MOST do
      local ability = i <= fit and abilities[first + i] or nil
      shownKeys[i] = ability and ability.key
      shownCasts[i] = ability and ability.casts
      set(icons[i], "hidden", ability == nil or ability.icon == nil)
      if ability ~= nil then
        local rowY = y + (i - 1) * ROW_H
        local back = ability.icon and tileicon.BACKGROUND or TRACK
        paint.box(canvas, PAD, rowY + 1, ICON, ICON, opaque(TILE_EDGE), opaque(back))
        if ability.icon ~= nil then
          draw.icon(icons[i], ability.icon)
          pos(icons[i], PAD + edge, rowY + 1 + edge)
          size(icons[i], ICON - 2 * edge, ICON - 2 * edge)
        else
          paint.text(canvas, PAD, rowY + 1, ICON, ICON, initials(ability.name), configs.initials)
        end
        paint.rect(canvas, barX, rowY + 1, barW, ICON, opaque(TRACK))
        local rgb = style.STYLE_COLOURS[cooldowns.styleOf(ability.key)] or FILL
        paint.rect(canvas, barX, rowY + 1, math.max(1, barW * ability.casts // top), ICON, opaque(rgb))
        paint.text(canvas, barX + GAP, rowY + 1, countX - barX - GAP, ICON, ability.name or ability.key, configs.name)
        paint.text(canvas, countX, rowY + 1, COUNT_W, ICON, tostring(ability.casts), configs.count)
      end
    end
  end

  local function scrollTo(y)
    if y ~= scroll then
      scroll = y
      redraw()
    end
  end

  -- Destroys the scrollbar, with what it holds on root's screen layer.
  function rows.destroy()
    if bar ~= nil then
      bar.destroy()
      draw.destroy(barLayer)
      bar, barLayer, barRows = nil, nil, nil
      barScroll, barContent = nil, nil
    end
  end

  -- Shows a scrollbar fit rows tall at x, y while shown is true, building one for a new height, and returns the
  -- scroll kept within content of abilities. The scrollbar is set only for a new scroll or height, since each
  -- set puts its thumb's grab away from under the cursor.
  local function showBar(shown, x, y, fit, content)
    local limit = math.max(0, content - fit * ROW_H)
    if not shown then
      if barLayer ~= nil and barShown then
        bar.cancel()
        set(barLayer, "hidden", true)
      end
      barShown = false
      return clamp(scroll, 0, limit)
    end
    if barRows ~= fit then
      rows.destroy()
      barLayer = draw.new(ui.Layer, layer)
      size(barLayer, scrollbar.WIDTH, fit * ROW_H)
      bar = scrollbar.create(barLayer, 0, 0, fit * ROW_H, scrollTo, ROW_H)
      bar.grip(barLayer, 0, 0)
      barRows = fit
    end
    barShown = true
    pos(barLayer, x, y)
    set(barLayer, "hidden", false)
    if scroll ~= barScroll or content ~= barContent then
      barScroll = bar.set(scroll, content)
      barContent = content
    end
    return barScroll
  end

  -- Shows as many of abilities as fit rows hold, from y down on a w by h panel.
  function rows.show(w, h, y, abilities, fit)
    local scrolls = #abilities > fit and fit >= BAR_ROWS
    scroll = showBar(scrolls, w - PAD - scrollbar.WIDTH, y or 0, fit, #abilities * ROW_H)
    paintRows(w, h, y, abilities, scroll // ROW_H, fit)
  end

  -- Draws the rows' text in font from the next show.
  function rows.setFont(font)
    configs = {
      initials = textConfig(font, ui.AlignMode.CENTRE, draw.COLOURS.text),
      name = textConfig(font, ui.AlignMode.TOPLEFT, draw.COLOURS.text),
      count = textConfig(font, ui.AlignMode.BOTTOMRIGHT, draw.COLOURS.text),
    }
  end

  -- Scrolls by units, as src/ui/scrollbar's wheel gives them.
  function rows.turn(units)
    scrollTo(scrollbar.moved(scroll, units, ROW_H))
  end

  return rows
end

return meterrows
