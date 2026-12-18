-- The damage meter: a panel with the fight's name and time, its damage per second or per minute and its total
-- damage, and the abilities cast in it, most cast first. The panel stops clicks reaching the game under it. It
-- keeps the size it is given: abilities past what fits scroll by the wheel and a src/scrollbar, and a grip in its
-- corner, shown with the mouse on the panel, drags it wider and taller by whole rows. A dashed box says when the
-- game's Metrics window is not supplying the damage, and another when its precise values setting is off.
local meter = {}

local draw = require("src/draw")
local fights = require("src/fights")
local hudparts = require("src/hudparts")
local savedappearance = require("src/savedappearance")
local scrollbar = require("src/scrollbar")
local set = draw.set
local pos = draw.pos
local size = draw.size
local on = draw.on
local opaque = draw.opaque
local textConfig = draw.textConfig
local DEFAULT_LOOK = hudparts.DEFAULT_LOOK

local WIDTHS = savedappearance.METER_WIDTH
local ROWS = savedappearance.METER_ROWS
local PAD = 8
local HEADER_H = 18
local TOTALS_H = 28
local TOTALS_Y = PAD + HEADER_H + 2
-- Where the panel's content ends with abilities off, and the abilities' top with them on.
local TOTALS_END = TOTALS_Y + TOTALS_H
local VIEW_Y = TOTALS_END + 7
local WARNING_H = 24
local ROW_H = 20
local ICON = 18
local COUNT_W = 26
local GAP = 6
-- The widths of the time beside the name and of the total beside the rate.
local TIME_W = 110
local TOTAL_W = 100
-- The fights button beside the time.
local BUTTON_W = 24
local BUTTON_H = 20
-- The side of the grip in the panel's corner, and of the area round it that takes its press.
local GRIP = 12
-- The fewest rows the abilities show for a scrollbar to fit beside them.
local BAR_ROWS = 3
-- Pixels the abilities scroll for each unit the wheel reports.
local WHEEL_STEP = 48

local PANEL = 0x111417
local EDGE = 0x5c6570
local TRACK = 0x2a3238
local FILL = 0x3f6fa8
-- The edge of an ability's tile.
local TILE_EDGE = 0x8a94a0
-- The rate of a fight in progress, against white for the last fight's.
local LIVE = 0xffd24a
local WARN = 0xffb347
-- The grip's squares, each { x, y } of a 2 px square, as steps up to its corner.
local GRIP_DOTS = { { 8, 0 }, { 4, 4 }, { 8, 4 }, { 0, 8 }, { 4, 8 }, { 8, 8 } }

meter.OPEN_METRICS = "Open Metrics to measure"
meter.PRECISE_VALUES = "Turn on precise values in Metrics"
meter.TITLE = "Damage meter"
meter.NO_FIGHT = "No fight yet"

local NO_ABILITIES = {}

-- An ability's first two letters, drawn on its tile while it has no icon.
local function initials(name)
  return (name or ""):sub(1, 2)
end

local function clamp(value, limits)
  return math.max(limits.min, math.min(limits.max, value))
end

-- A meter on root. deps, optional: { resized = function(width, rows) saving a size the grip was dragged to, after
-- which the owner updates the meter with it, moved = function run as a drag of the grip changes the panel's
-- bounds, fights = function run by a click on the fights button }. Returns a src/view element with:
-- update(settings, model, precise): settings is the appearance, read for meter, meterRate, meterAbilities,
-- meterWidth and meterRows, model a src/fights model, nil before the first fight, and precise whether Metrics
-- shows precise values. A fight with no damage in its model shows OPEN_METRICS in place of the numbers. Returns
-- whether the panel's bounds changed. inUse is false while the meter is off, which keeps edit mode off it.
-- resize: { start(), by(dx, dy), finish(), cancel() }, a drag of the panel's bottom right corner from where
-- start found it: by returns whether the bounds changed, finish saves through deps.resized and cancel puts the
-- size back, returning whether a drag was under way. The grip and edit mode both drive it.
-- setListOpen(open) edges the fights button in gold while its list is open.
-- follow() runs every frame to move a held grip or scrollbar thumb, and returns before reading the mouse unless
-- one is held. cancel() ends either, for Esc, and returns whether the grip was held. destroy() frees what the
-- grip and the scrollbar built on root's screen layer.
function meter.create(root, deps)
  deps = deps or {}
  local layer = draw.new(ui.Layer, root)
  -- The panel's edge takes the wheel and the hover, and stops clicks reaching the game under the panel.
  local edge = draw.hitArea(draw.rect(layer, EDGE, 0, 0, 0, 0))
  local fill = draw.rect(layer, PANEL, 1, 1, 0, 0)
  local line = draw.rect(layer, EDGE, PAD, TOTALS_END + 3, 0, 1)
  local warnings = draw.new(ui.Canvas, layer)
  local rows = draw.new(ui.Canvas, layer)
  local icons = {}
  for i = 1, ROWS.max do
    icons[i] = draw.new(ui.Sprite, layer)
    size(icons[i], ICON - 2, ICON - 2)
    set(icons[i], "hidden", true)
  end
  local name = draw.text(layer, draw.FONTS.body, ui.AlignMode.TOPLEFT, PAD, PAD, 0, HEADER_H)
  local time = draw.text(layer, draw.FONTS.body, ui.AlignMode.BOTTOMRIGHT, 0, PAD, TIME_W, HEADER_H)
  local rate = draw.text(layer, draw.FONTS.seconds, ui.AlignMode.TOPLEFT, PAD, TOTALS_Y, 0, TOTALS_H)
  local total = draw.text(layer, draw.FONTS.smallSeconds, ui.AlignMode.BOTTOMRIGHT, 0, TOTALS_Y, TOTAL_W, TOTALS_H)
  -- The fights button: three lines on a tile, over a clear hit area.
  local buttonHit = draw.hitArea(draw.rect(layer, PANEL, 0, PAD - 1, BUTTON_W, BUTTON_H))
  set(buttonHit, "alpha", 0)
  local button = draw.new(ui.Canvas, layer)
  size(button, BUTTON_W, BUTTON_H)
  local listOpen = nil
  local grip = draw.new(ui.Canvas, layer)
  size(grip, GRIP, GRIP)
  for _, dot in ipairs(GRIP_DOTS) do
    grip:AddRectangle(dot[1], dot[2], 2, 2, opaque(draw.COLOURS.text))
  end
  set(grip, "hidden", true)
  -- The corner shows the grip under the mouse and puts far over itself. far sits on the screen layer, where a
  -- press holds with the cursor anywhere, and takes the grip's press.
  local corner = draw.hitArea(draw.rect(layer, PANEL, 0, 0, GRIP, GRIP))
  set(corner, "alpha", 0)
  local screen = draw.screen(layer)
  local far = draw.hitArea(draw.rect(screen, PANEL, 0, 0, GRIP, GRIP))
  set(far, "alpha", 0)
  set(far, "hidden", true)
  set(layer, "hidden", true)

  local bounds = { x = 0, y = 0, w = 0, h = 0 }
  local element = { layer = layer, bounds = bounds, inUse = false, resize = {} }
  local look = nil
  local configs = nil
  local settings = nil
  local model = nil
  local precise = true
  -- A drag of the corner: { w, rows } as it began and { toW, toRows } as it stands.
  local drag = nil
  -- The grip's press: the cursor's { x, y } as it began.
  local held = nil
  -- How far the abilities are scrolled, in pixels, and the scrollbar with its layer, how many rows it spans,
  -- whether it shows, and the scroll and content height it was last set to.
  local scroll = 0
  local bar, barLayer, barRows = nil, nil, nil
  local barShown = false
  local barScroll, barContent = nil, nil
  -- What the canvases show. A canvas is redrawn only when one of these changes.
  local openAt, preciseAt, warnW, warnH = nil, nil, nil, nil
  local rowsAt, rowsFirst, rowsW, rowsRight, rowsTop = nil, nil, nil, nil, nil
  local shownKeys = {}
  local shownCasts = {}
  local render

  local function drawWarnings(w, h, open, preciseY, preciseH)
    if open == openAt and preciseY == preciseAt and w == warnW and preciseH == warnH then
      return
    end
    openAt, preciseAt, warnW, warnH = open, preciseY, w, preciseH
    local inner = w - 2 * PAD
    size(warnings, w, h)
    warnings:Clear()
    if open ~= nil then
      draw.dashedBoxAt(warnings, PAD, open, inner, WARNING_H, 1, opaque(WARN))
      warnings:AddText(PAD, open, inner, WARNING_H, meter.OPEN_METRICS, configs.warning)
    end
    if preciseY ~= nil then
      draw.dashedBoxAt(warnings, PAD, preciseY, inner, preciseH, 1, opaque(WARN))
      warnings:AddText(PAD, preciseY, inner, preciseH, meter.PRECISE_VALUES, configs.warning)
    end
  end

  -- Draws fit abilities from the one after first at y, nil for none, leaving right px clear for the scrollbar.
  local function drawRows(w, h, y, abilities, first, fit, right)
    local top = abilities[1] and abilities[1].casts or 1
    local same = y == rowsAt and first == rowsFirst and w == rowsW and right == rowsRight and top == rowsTop
    for i = 1, ROWS.max do
      local ability = i <= fit and abilities[first + i] or nil
      if shownKeys[i] ~= (ability and ability.key) or shownCasts[i] ~= (ability and ability.casts) then
        same = false
      end
    end
    if same then
      return
    end
    rowsAt, rowsFirst, rowsW, rowsRight, rowsTop = y, first, w, right, top
    size(rows, w, h)
    rows:Clear()
    local barX = PAD + ICON + GAP
    local barW = w - 2 * PAD - right - ICON - 2 * GAP - COUNT_W
    for i = 1, ROWS.max do
      local ability = i <= fit and abilities[first + i] or nil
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
        rows:AddText(barX + barW + GAP, rowY + 1, COUNT_W, ICON, tostring(ability.casts), configs.count)
      end
    end
  end

  function element.setListOpen(open)
    if open == listOpen then
      return
    end
    listOpen = open
    local edged = open and 2 or 1
    button:Clear()
    button:AddRectangle(0, 0, BUTTON_W, BUTTON_H, opaque(open and LIVE or TILE_EDGE))
    button:AddRectangle(edged, edged, BUTTON_W - 2 * edged, BUTTON_H - 2 * edged, opaque(TRACK))
    for i = 0, 2 do
      button:AddRectangle(6, 5 + 4 * i, BUTTON_W - 12, 2, opaque(draw.COLOURS.text))
    end
  end
  element.setListOpen(false)
  on(buttonHit, "ONCLICK", function()
    if deps.fights ~= nil then
      deps.fights()
    end
  end)

  local function scrollTo(y)
    if y ~= scroll then
      scroll = y
      render()
    end
  end

  local function dropBar()
    if bar ~= nil then
      bar.destroy()
      barLayer:Destroy()
      bar, barLayer, barRows = nil, nil, nil
      barScroll, barContent = nil, nil
    end
  end

  -- Shows a scrollbar fit rows tall at x, y while shown is true, building one for a new height, and returns the
  -- scroll kept within content px of abilities. The scrollbar is set only for a new scroll or height, since each
  -- set puts its thumb's grab away from under the cursor.
  local function showBar(shown, x, y, fit, content)
    local limit = math.max(0, content - fit * ROW_H)
    if not shown then
      if barLayer ~= nil and barShown then
        bar.cancel()
        set(barLayer, "hidden", true)
      end
      barShown = false
      return math.max(0, math.min(limit, scroll))
    end
    if barRows ~= fit then
      dropBar()
      barLayer = draw.new(ui.Layer, layer)
      size(barLayer, scrollbar.WIDTH, fit * ROW_H)
      bar = scrollbar.create(barLayer, 0, 0, fit * ROW_H, scrollTo)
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

  function render()
    local shown = settings ~= nil and settings.meter == true
    set(layer, "hidden", not shown)
    element.inUse = shown
    if not shown then
      return false
    end
    local w = drag and drag.toW or settings.meterWidth
    local rowCount = drag and drag.toRows or settings.meterRows
    local listed = settings.meterAbilities
    local inner = w - 2 * PAD
    local fight = model ~= nil
    local measured = fight and model.damage ~= nil
    local open = fight and not measured

    set(name, "content", fight and model.name ~= "" and model.name or meter.TITLE)
    local buttonX = w - PAD - BUTTON_W
    pos(buttonHit, buttonX, PAD - 1)
    pos(button, buttonX, PAD - 1)
    size(name, inner - TIME_W - BUTTON_W - GAP, HEADER_H)
    pos(time, buttonX - GAP - TIME_W, PAD)
    local clock = ""
    if fight then
      clock = fights.clock(model.ticks)
      if not model.active then
        clock = clock .. ", last fight"
      end
    end
    set(time, "content", clock)
    size(rate, inner - TOTAL_W, TOTALS_H)
    pos(total, w - PAD - TOTAL_W, TOTALS_Y)
    set(rate, "hidden", not measured)
    set(total, "hidden", open)
    if measured then
      local per = settings.meterRate
      set(rate, "content", fights.short(model[per]) .. " " .. per)
      set(rate, "rgb", model.active and LIVE or draw.COLOURS.text)
      set(total, "content", fights.short(model.damage) .. " total")
    elseif not fight then
      set(total, "content", meter.NO_FIGHT)
    end

    -- With abilities off the precise values warning adds a line under the numbers. With them on it takes the
    -- first row, so the panel keeps its height.
    local h = TOTALS_END + PAD
    local preciseY, preciseH = nil, WARNING_H
    local rowsY = nil
    local fit = 0
    if listed then
      h = VIEW_Y + rowCount * ROW_H + PAD
      fit = rowCount
      rowsY = VIEW_Y
      if not precise then
        preciseY, preciseH = VIEW_Y, ROW_H
        fit = fit - 1
        rowsY = VIEW_Y + ROW_H
      end
    elseif not precise then
      preciseY = TOTALS_END + 2
      h = preciseY + WARNING_H + PAD
    end
    local abilities = listed and fight and model.abilities or NO_ABILITIES
    local scrolls = #abilities > fit and fit >= BAR_ROWS
    scroll = showBar(scrolls, w - PAD - scrollbar.WIDTH, rowsY or 0, fit, #abilities * ROW_H)
    local first = math.floor(scroll / ROW_H + 0.5)

    local moved = bounds.w ~= w or bounds.h ~= h
    bounds.w, bounds.h = w, h
    size(layer, w, h)
    size(edge, w, h)
    size(fill, w - 2, h - 2)
    set(line, "hidden", not listed)
    size(line, inner, 1)
    pos(grip, w - GRIP - 2, h - GRIP - 2)
    pos(corner, w - GRIP, h - GRIP)
    drawWarnings(w, h, open and TOTALS_Y + 2 or nil, preciseY, preciseH)
    drawRows(w, h, rowsY, abilities, first, fit, scrolls and scrollbar.WIDTH + 2 or 0)
    return moved
  end

  function element.update(newSettings, newModel, isPrecise)
    settings = newSettings
    model = newModel
    precise = isPrecise
    return render()
  end

  function element.resize.start()
    drag = { w = bounds.w, rows = settings.meterRows, toW = bounds.w, toRows = settings.meterRows }
  end

  function element.resize.by(dx, dy)
    local w = clamp(math.floor(drag.w + dx + 0.5), WIDTHS)
    local rowCount = drag.rows
    if settings.meterAbilities then
      rowCount = clamp(drag.rows + math.floor(dy / ROW_H + 0.5), ROWS)
    end
    if w == drag.toW and rowCount == drag.toRows then
      return false
    end
    drag.toW, drag.toRows = w, rowCount
    return render()
  end

  function element.resize.finish()
    local d = drag
    if d == nil then
      return
    end
    drag = nil
    if (d.toW ~= d.w or d.toRows ~= d.rows) and deps.resized ~= nil then
      deps.resized(d.toW, d.toRows)
    end
    render()
  end

  function element.resize.cancel()
    if drag == nil then
      return false
    end
    drag = nil
    render()
    return true
  end

  -- Ends a press on far and puts it away until the corner is next hovered.
  local function hideFar()
    held = nil
    size(far, GRIP, GRIP)
    set(far, "hidden", true)
  end

  on(edge, "ONSCROLLWHEEL", function(_, delta)
    scrollTo(scroll + math.floor(delta * WHEEL_STEP + 0.5))
  end)
  on(edge, "ONMOUSEOVER", function()
    set(grip, "hidden", false)
  end)
  on(edge, "ONMOUSELEAVE", function()
    if held == nil then
      set(grip, "hidden", true)
    end
  end)
  on(corner, "ONMOUSEOVER", function()
    local at = corner.xyGlobal
    if held ~= nil or at == nil then
      return
    end
    set(grip, "hidden", false)
    pos(far, at.x, at.y)
    set(far, "hidden", false)
    -- A window raised since far was built sits over it, so each show raises it again.
    far:MoveToFront()
  end)
  on(far, "ONMOUSELEAVE", function()
    if held == nil then
      hideFar()
      set(grip, "hidden", true)
    end
  end)
  on(far, "ONCLICK", function(_, cx)
    draw.pressAt(far, cx)
    local mx, my = draw.cursor()
    if mx == nil then
      return
    end
    held = { x = mx, y = my }
    element.resize.start()
    pos(far, 0, 0)
    size(far, tonumber(screen.width) or 0, tonumber(screen.height) or 0)
  end)
  on(far, "ONRELEASE", function()
    if held ~= nil then
      hideFar()
      element.resize.finish()
    end
  end)

  function element.follow()
    if bar ~= nil then
      bar.follow()
    end
    if held == nil then
      return
    end
    local mx, my = draw.cursor()
    if mx == nil or (mx == held.lastX and my == held.lastY) then
      return
    end
    held.lastX, held.lastY = mx, my
    if element.resize.by(mx - held.x, my - held.y) and deps.moved ~= nil then
      deps.moved()
    end
  end

  function element.cancel()
    if bar ~= nil then
      bar.cancel()
    end
    if held == nil then
      return false
    end
    hideFar()
    if element.resize.cancel() and deps.moved ~= nil then
      deps.moved()
    end
    return true
  end

  function element.destroy()
    dropBar()
    far:Destroy()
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
    set(rate, "font", id.Font[look.fonts.seconds])
    set(total, "font", id.Font[look.fonts.smallSeconds])
    configs = {
      warning = textConfig(small, ui.AlignMode.CENTRE, WARN),
      initials = textConfig(small, ui.AlignMode.CENTRE, draw.COLOURS.text),
      name = textConfig(small, ui.AlignMode.TOPLEFT, draw.COLOURS.text),
      count = textConfig(small, ui.AlignMode.BOTTOMRIGHT, draw.COLOURS.text),
    }
    -- The canvases hold the old fonts, so each is drawn again.
    warnW, rowsW = nil, nil
    render()
    return false
  end

  element.setLook(DEFAULT_LOOK)
  return element
end

return meter
