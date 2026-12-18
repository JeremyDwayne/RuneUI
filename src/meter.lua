-- The damage meter: a panel with the fight's name and time, its damage and damage per second, and the abilities
-- cast in it, most cast first. A dashed box says when the game's Metrics window is not supplying the damage, and
-- another when its precise values setting is off.
local meter = {}

local draw = require("src/draw")
local fights = require("src/fights")
local hudparts = require("src/hudparts")
local set = draw.set
local pos = draw.pos
local opaque = draw.opaque
local DEFAULT_LOOK = hudparts.DEFAULT_LOOK

local WIDTH = 272
local PAD = 8
local HEADER_H = 18
local TOTALS_H = 28
local WARNING_H = 24
local ROW_H = 20
local ICON = 18
local COUNT_W = 26
local GAP = 6
-- The damage label's width, with the damage per second right aligned in the rest of the row.
local DAMAGE_W = 110
-- Ability rows drawn, the most a src/fights model ranks.
local ROWS = fights.TOP

local PANEL = 0x111417
local EDGE = 0x5c6570
local TRACK = 0x2a3238
-- The edge of an ability's tile.
local TILE_EDGE = 0x8a94a0
local FILL = 0x3f6fa8
-- The damage of a fight in progress, against white for the last fight's.
local LIVE = 0xffd24a
local WARN = 0xffb347

meter.OPEN_METRICS = "Open Metrics to measure"
meter.PRECISE_VALUES = "Turn on precise values in Metrics"
meter.TITLE = "Damage meter"
meter.NO_FIGHT = "No fight yet"

local function textConfig(font, horizontal, rgb)
  local config = ui.TextDataConfig.new()
  config.font = font
  config.alignHorizontal = horizontal
  config.alignVertical = ui.AlignMode.CENTRE
  config.rgba = opaque(rgb)
  config.isShadowed = true
  return config
end

-- An ability's first two letters, drawn on its tile while it has no icon.
local function initials(name)
  return (name or ""):sub(1, 2)
end

-- update(on, model, precise) draws a src/fights model, nil before the first fight, while the meter is on, with
-- precise whether Metrics shows precise values, and hides the panel while it is off. A fight with no damage in its
-- model shows OPEN_METRICS in place of the numbers. Returns whether the panel's height changed. inUse is false
-- while the meter is off, which keeps edit mode off it.
function meter.create(root)
  local layer = draw.new(ui.Layer, root)
  local panel = draw.new(ui.Canvas, layer)
  local warnings = draw.new(ui.Canvas, layer)
  local rows = draw.new(ui.Canvas, layer)
  local icons = {}
  for i = 1, ROWS do
    icons[i] = draw.new(ui.Sprite, layer)
    draw.size(icons[i], ICON - 2, ICON - 2)
    set(icons[i], "hidden", true)
  end
  local inner = WIDTH - 2 * PAD
  local name = draw.text(layer, draw.FONTS.body, ui.AlignMode.TOPLEFT, PAD, PAD, inner - 110, HEADER_H)
  local time = draw.text(layer, draw.FONTS.body, ui.AlignMode.BOTTOMRIGHT, WIDTH - PAD - 110, PAD, 110, HEADER_H)
  local totalsY = PAD + HEADER_H + 2
  local damage = draw.text(layer, draw.FONTS.seconds, ui.AlignMode.TOPLEFT, PAD, totalsY, DAMAGE_W, TOTALS_H)
  local dps = draw.text(
    layer,
    draw.FONTS.smallSeconds,
    ui.AlignMode.BOTTOMRIGHT,
    PAD + DAMAGE_W,
    totalsY,
    inner - DAMAGE_W,
    TOTALS_H
  )
  draw.size(layer, WIDTH, 0)
  draw.size(panel, WIDTH, 0)
  draw.size(warnings, WIDTH, 0)
  draw.size(rows, WIDTH, 0)
  set(layer, "hidden", true)

  local bounds = { x = 0, y = 0, w = WIDTH, h = 0 }
  local element = { layer = layer, bounds = bounds, inUse = false }
  local look = nil
  local configs = nil
  -- What the canvases show: the panel's height and separator, each warning's place, and each row's ability and
  -- casts. A canvas is redrawn only when one of these changes.
  local panelH = nil
  local panelLine = nil
  local openAt = nil
  local preciseAt = nil
  local rowsAt = nil
  local shownKeys = {}
  local shownCasts = {}
  local last = { on = false, model = nil, precise = true }

  local function drawPanel(height, line)
    if height == panelH and line == panelLine then
      return
    end
    panelH = height
    panelLine = line
    draw.size(layer, WIDTH, height)
    draw.size(panel, WIDTH, height)
    panel:Clear()
    panel:AddRectangle(0, 0, WIDTH, height, opaque(EDGE))
    panel:AddRectangle(1, 1, WIDTH - 2, height - 2, opaque(PANEL))
    if line ~= nil then
      panel:AddRectangle(PAD, line, inner, 1, opaque(EDGE))
    end
  end

  local function drawWarnings(height, open, precise)
    if open == openAt and precise == preciseAt then
      return
    end
    openAt = open
    preciseAt = precise
    draw.size(warnings, WIDTH, height)
    warnings:Clear()
    if open ~= nil then
      draw.dashedBoxAt(warnings, PAD, open, inner, WARNING_H, 1, opaque(WARN))
      warnings:AddText(PAD, open, inner, WARNING_H, meter.OPEN_METRICS, configs.warning)
    end
    if precise ~= nil then
      draw.dashedBoxAt(warnings, PAD, precise, inner, WARNING_H, 1, opaque(WARN))
      warnings:AddText(PAD, precise, inner, WARNING_H, meter.PRECISE_VALUES, configs.warning)
    end
  end

  local function drawRows(height, y, abilities)
    local count = abilities and #abilities or 0
    local same = y == rowsAt
    for i = 1, ROWS do
      local ability = abilities and abilities[i]
      if shownKeys[i] ~= (ability and ability.key) or shownCasts[i] ~= (ability and ability.casts) then
        same = false
      end
    end
    if same then
      return
    end
    rowsAt = y
    draw.size(rows, WIDTH, height)
    rows:Clear()
    local barX = PAD + ICON + GAP
    local barW = inner - ICON - 2 * GAP - COUNT_W
    local top = count > 0 and abilities[1].casts or 1
    for i = 1, ROWS do
      local ability = abilities and abilities[i]
      shownKeys[i] = ability and ability.key
      shownCasts[i] = ability and ability.casts
      set(icons[i], "hidden", ability == nil or ability.icon == nil)
      if ability ~= nil then
        local rowY = y + (i - 1) * ROW_H
        rows:AddRectangle(PAD, rowY + 1, ICON, ICON, opaque(TILE_EDGE))
        rows:AddRectangle(PAD + 1, rowY + 2, ICON - 2, ICON - 2, opaque(TRACK))
        if ability.icon ~= nil then
          draw.icon(icons[i], ability.icon)
          pos(icons[i], PAD + 1, rowY + 2)
        else
          rows:AddText(PAD, rowY + 1, ICON, ICON, initials(ability.name), configs.initials)
        end
        rows:AddRectangle(barX, rowY + 1, barW, ICON, opaque(TRACK))
        rows:AddRectangle(barX, rowY + 1, math.max(1, math.floor(barW * ability.casts / top + 0.5)), ICON, opaque(FILL))
        rows:AddText(barX + GAP, rowY + 1, barW - GAP, ICON, ability.name or ability.key, configs.name)
        rows:AddText(WIDTH - PAD - COUNT_W, rowY + 1, COUNT_W, ICON, tostring(ability.casts), configs.count)
      end
    end
  end

  local function render()
    local model = last.model
    set(layer, "hidden", not last.on)
    element.inUse = last.on
    if not last.on then
      return false
    end
    local fight = model ~= nil
    local measured = fight and model.damage ~= nil
    local open = fight and not measured
    set(name, "content", fight and model.name ~= "" and model.name or meter.TITLE)
    local clock = ""
    if fight then
      clock = fights.clock(model.ticks)
      if not model.active then
        clock = clock .. ", last fight"
      end
    end
    set(time, "content", clock)
    set(damage, "hidden", not measured)
    set(dps, "hidden", open)
    if measured then
      set(damage, "content", fights.short(model.damage))
      set(damage, "rgb", model.active and LIVE or draw.COLOURS.text)
      set(dps, "content", fights.short(model.dps) .. " dps")
    elseif not fight then
      set(dps, "content", meter.NO_FIGHT)
    end

    local y = totalsY + TOTALS_H
    local preciseY = nil
    if not last.precise then
      preciseY = y + 2
      y = preciseY + WARNING_H
    end
    local abilities = fight and model.abilities or nil
    local count = abilities and #abilities or 0
    local line = nil
    local rowsY = nil
    if count > 0 then
      line = y + 3
      rowsY = y + 7
      y = rowsY + count * ROW_H
    end
    local height = y + PAD
    local moved = bounds.h ~= height
    bounds.h = height
    drawPanel(height, line)
    drawWarnings(height, open and totalsY + 2 or nil, preciseY)
    drawRows(height, rowsY, abilities)
    return moved
  end

  function element.update(on, model, precise)
    last.on = on
    last.model = model
    last.precise = precise
    return render()
  end

  -- Takes a src/style look's fonts, returning at once for the look it shows. The panel's size does not follow the
  -- look, so its bounds never change here.
  function element.setLook(newLook)
    if newLook == look then
      return false
    end
    look = newLook
    local body = id.Font[look.fonts.body]
    local small = id.Font[look.fonts.small]
    set(name, "font", body)
    set(time, "font", body)
    set(damage, "font", id.Font[look.fonts.seconds])
    set(dps, "font", id.Font[look.fonts.smallSeconds])
    configs = {
      warning = textConfig(small, ui.AlignMode.CENTRE, WARN),
      initials = textConfig(small, ui.AlignMode.CENTRE, draw.COLOURS.text),
      name = textConfig(small, ui.AlignMode.TOPLEFT, draw.COLOURS.text),
      count = textConfig(small, ui.AlignMode.BOTTOMRIGHT, draw.COLOURS.text),
    }
    -- The canvases hold the old fonts, so each is drawn again.
    openAt, preciseAt, rowsAt = false, false, false
    render()
    return false
  end

  element.setLook(DEFAULT_LOOK)
  return element
end

return meter
