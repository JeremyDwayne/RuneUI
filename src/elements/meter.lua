-- The damage meter: a panel with the fight's name and time, its damage a second or a minute and its total, and the
-- abilities cast in it, most cast first on bars in their combat style's colour, which scroll past what fits. A grip in
-- its corner, shown with the mouse on the panel, drags it wider and taller by whole rows. A dashed box says when the
-- game's Metrics window is not supplying the damage, and another when its precise values setting is off.
local meter = {}

local draw = require("src/ui/draw")
local fights = require("src/track/fights")
local grab = require("src/ui/grab")
local hudparts = require("src/elements/hudparts")
local meterrows = require("src/elements/meterrows")
local savedappearance = require("src/settings/savedappearance")
local set = draw.set
local pos = draw.pos
local size = draw.size
local on = draw.on
local opaque = draw.opaque
local DEFAULT_LOOK = hudparts.DEFAULT_LOOK

local WIDTHS = savedappearance.METER_WIDTH
local ROWS = savedappearance.METER_ROWS
local PAD = 8
local HEADER_H = 18
local TOTALS_H = 28
local TOTALS_Y = PAD + HEADER_H + 2
local MISSING_Y = TOTALS_Y + 2
-- Where the panel's content ends with abilities off, and the abilities' top with them on.
local TOTALS_END = TOTALS_Y + TOTALS_H
local VIEW_Y = TOTALS_END + 7
local WARNING_H = 24
local ROW_H = meterrows.H
local GAP = 6
-- The widths of the time beside the name and of the total beside the rate.
local TIME_W = 110
local TOTAL_W = 100
-- The fights button beside the time.
local BUTTON_W = 24
local BUTTON_H = 20
-- The side of the grip in the panel's corner, and of the area round it that takes its press.
local GRIP = 12
local EDGE = 0x5c6570
local TRACK = 0x2a3238
-- The edge of the fights button.
local TILE_EDGE = 0x8a94a0
-- The words and dashed edge of a warning.
local WARN = 0xffb347
-- The grip's squares, each { x, y } of a 2 px square, as steps up to its corner.
local GRIP_DOTS = { { 8, 0 }, { 4, 4 }, { 8, 4 }, { 0, 8 }, { 4, 8 }, { 8, 8 } }

-- What stands in for a fight's numbers, by why its src/track/fights model is missing them.
local MISSING = {
  closed = "Open Metrics to measure",
  column = "Add a damage column in Metrics",
  missed = "Metrics was closed for this fight",
}
local PRECISE_VALUES = "Turn on precise values in Metrics"
local TITLE = "Damage meter"
local NO_FIGHT = "No fight yet"

local NO_ABILITIES = {}

-- The colour of each of its texts, by src/settings/labels id, until the player picks one. The rate has the others' once
-- the fight is over.
meter.TEXT_RGB = {
  meterName = draw.COLOURS.text,
  meterTime = draw.COLOURS.text,
  meterRate = draw.COLOURS.gold,
  meterTotal = draw.COLOURS.text,
}

-- The fights button on layer: three lines on a tile, over a clear hit area. onClick runs on a click. Returns
-- { place(x), setOpen(open) }, setOpen edging it in gold while its list is open.
local function fightsButton(layer, onClick)
  local hit = draw.hitArea(draw.rect(layer, draw.COLOURS.hudPanel, 0, PAD - 1, BUTTON_W, BUTTON_H))
  set(hit, "alpha", 0)
  on(hit, "ONCLICK", onClick)
  local face = draw.new(ui.Canvas, layer)
  size(face, BUTTON_W, BUTTON_H)
  local button = {}

  function button.place(x)
    pos(hit, x, PAD - 1)
    pos(face, x, PAD - 1)
  end

  function button.setOpen(open)
    if not draw.stale(face, open) then
      return
    end
    local edged = open and 2 or 1
    face:Clear()
    face:AddRectangle(0, 0, BUTTON_W, BUTTON_H, opaque(open and draw.COLOURS.gold or TILE_EDGE))
    face:AddRectangle(edged, edged, BUTTON_W - 2 * edged, BUTTON_H - 2 * edged, opaque(TRACK))
    for i = 0, 2 do
      face:AddRectangle(6, 5 + 4 * i, BUTTON_W - 12, 2, opaque(draw.COLOURS.text))
    end
  end

  button.setOpen(false)
  return button
end

-- How tall the panel is with rowCount rows of abilities, or none unless listed, then the top and height of the precise
-- values warning, nil while the values are precise, and the abilities' top and how many fit. The warning takes the
-- first row, so the panel keeps its height, and with no abilities it adds a line under the numbers.
local function under(listed, rowCount, precise)
  if listed then
    local h = VIEW_Y + rowCount * ROW_H + PAD
    if precise then
      return h, nil, nil, VIEW_Y, rowCount
    end
    return h, VIEW_Y, ROW_H, VIEW_Y + ROW_H, rowCount - 1
  elseif precise then
    return TOTALS_END + PAD, nil, nil, nil, 0
  end
  return TOTALS_END + 2 + WARNING_H + PAD, TOTALS_END + 2, WARNING_H, nil, 0
end

-- A meter on root. deps may give resized(width, rows), which saves a size the grip was dragged to and updates the
-- meter with it, moved(), run as a drag of the grip changes the panel's bounds, fights(), run by a click on the
-- fights button, and menuOpen(), whether the game's right click menu is open, which lets go of the grip. inUse is
-- false while the meter is off, which keeps edit mode off it.
function meter.create(root, deps)
  deps = deps or {}
  local layer = draw.new(ui.Layer, root)
  -- The panel's edge takes the wheel and the hover, and stops clicks reaching the game under the panel.
  local edge = draw.hitArea(draw.rect(layer, EDGE, 0, 0, 0, 0))
  local fill = draw.rect(layer, draw.COLOURS.hudPanel, 1, 1, 0, 0)
  local line = draw.rect(layer, EDGE, PAD, TOTALS_END + 3, 0, 1)
  local warnings = draw.new(ui.Canvas, layer)
  local render
  local rows = meterrows.create(layer, function()
    render()
  end)
  local name = draw.text(layer, draw.FONTS.body, ui.AlignMode.TOPLEFT, 0, 0, 0, 0)
  local time = draw.text(layer, draw.FONTS.body, ui.AlignMode.BOTTOMRIGHT, 0, 0, 0, 0)
  local rate = draw.text(layer, draw.FONTS.seconds, ui.AlignMode.TOPLEFT, 0, 0, 0, 0)
  local total = draw.text(layer, draw.FONTS.smallSeconds, ui.AlignMode.BOTTOMRIGHT, 0, 0, 0, 0)
  -- Each header label with its saved setting's id, its text role, and its box in the header and how far in it sits;
  -- see labels.place. The time leaves room for the fights button.
  local heads = {
    { label = name, id = "meterName", role = "body", spot = { h = HEADER_H, padX = 0, padY = 0 } },
    {
      label = time,
      id = "meterTime",
      role = "body",
      spot = { w = TIME_W, h = HEADER_H, padX = BUTTON_W + GAP, padY = 0 },
    },
    { label = rate, id = "meterRate", role = "seconds", spot = { h = TOTALS_H, padX = 0, padY = 0 } },
    {
      label = total,
      id = "meterTotal",
      role = "smallSeconds",
      spot = { w = TOTAL_W, h = TOTALS_H, padX = 0, padY = 0 },
    },
  }
  local button = fightsButton(layer, function()
    if deps.fights ~= nil then
      deps.fights()
    end
  end)
  local grip = draw.new(ui.Canvas, layer)
  size(grip, GRIP, GRIP)
  for _, dot in ipairs(GRIP_DOTS) do
    grip:AddRectangle(dot[1], dot[2], 2, 2, opaque(draw.COLOURS.text))
  end
  set(grip, "hidden", true)
  -- The corner under the grip, which a src/ui/grab drags, and the hold of that.
  local corner = { edge = draw.hitArea(draw.rect(layer, 0, 0, 0, 0, 0)), box = { x = 0, y = 0, w = GRIP, h = GRIP } }
  local hold
  set(corner.edge, "alpha", 0)
  set(layer, "hidden", true)

  local bounds = { x = 0, y = 0, w = 0, h = 0 }
  local element = { layer = layer, bounds = bounds, inUse = false, resize = {}, setListOpen = button.setOpen }
  local look = nil
  local warning = nil
  local settings = nil
  local model = nil
  local precise = true
  -- Whether the meter is put away, as out of combat when it is set to hide then.
  local away = false
  -- A drag of the corner: { w, rows } as it began and { toW, toRows } as it stands.
  local drag = nil

  -- missing is the line in place of the numbers, nil for none.
  local function drawWarnings(w, h, missing, preciseY, preciseH)
    if not draw.stale(warnings, missing, preciseY, w, preciseH, warning) then
      return
    end
    local inner = w - 2 * PAD
    size(warnings, w, h)
    warnings:Clear()
    if missing ~= nil then
      draw.dashedBoxAt(warnings, PAD, MISSING_Y, inner, WARNING_H, 1, opaque(WARN))
      warnings:AddText(PAD, MISSING_Y, inner, WARNING_H, missing, warning)
    end
    if preciseY ~= nil then
      draw.dashedBoxAt(warnings, PAD, preciseY, inner, preciseH, 1, opaque(WARN))
      warnings:AddText(PAD, preciseY, inner, preciseH, PRECISE_VALUES, warning)
    end
  end

  function render()
    local shown = settings ~= nil and settings.meter == true
    set(layer, "hidden", not shown or away)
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
    local unmeasured = fight and not measured

    set(name, "content", fight and model.name ~= "" and model.name or TITLE)
    button.place(w - PAD - BUTTON_W)
    heads[1].spot.w = inner - TIME_W - BUTTON_W - GAP
    heads[3].spot.w = inner - TOTAL_W
    for _, head in ipairs(heads) do
      hudparts.placeLabel(head.label, look.labels[head.id], head.spot, PAD, PAD, inner, TOTALS_END - PAD)
    end
    local clock = ""
    if fight then
      clock = fights.clock(model.ticks)
      if not model.active then
        clock = clock .. ", last fight"
      end
    end
    set(time, "content", clock)
    local shows = look.labels
    set(name, "hidden", not shows.meterName.on)
    set(time, "hidden", not shows.meterTime.on)
    set(rate, "hidden", not measured or not shows.meterRate.on)
    set(total, "hidden", unmeasured or not shows.meterTotal.on)
    if measured then
      local per = settings.meterRate
      set(rate, "content", fights.short(model[per]) .. " " .. per)
      local rgb = model.active and meter.TEXT_RGB.meterRate or draw.COLOURS.text
      set(rate, "rgb", heads[3].style.rgb or rgb)
      set(total, "content", fights.short(model.damage) .. " total")
    elseif not fight then
      set(total, "content", NO_FIGHT)
    end

    local h, preciseY, preciseH, rowsY, fit = under(listed, rowCount, precise)
    local abilities = listed and fight and model.abilities or NO_ABILITIES
    local moved = hudparts.setBounds(element, 0, 0, w, h)
    size(layer, w, h)
    size(edge, w, h)
    size(fill, w - 2, h - 2)
    set(line, "hidden", not listed)
    size(line, inner, 1)
    pos(grip, w - GRIP - 2, h - GRIP - 2)
    corner.box.x, corner.box.y = w - GRIP, h - GRIP
    hold.place(corner)
    drawWarnings(w, h, unmeasured and MISSING[model.missing] or nil, preciseY, preciseH)
    rows.show(w, h, rowsY, abilities, fit)
    return moved
  end

  -- Shows a src/track/fights model, nil before the first fight, by the appearance's meter settings. A fight whose
  -- model has no damage shows a MISSING line in place of the numbers, and isPrecise is whether Metrics shows precise
  -- values. Returns whether the panel's bounds changed.
  function element.update(newSettings, newModel, isPrecise)
    settings = newSettings
    model = newModel
    precise = isPrecise
    return render()
  end

  -- Whether the mouse is on the panel or on its corner, either of which shows the grip.
  local onPanel, onCorner = false, false
  local function showGrip()
    set(grip, "hidden", not (onPanel or onCorner))
  end

  -- Hides the panel while isAway is true, whatever its setting, and leaves inUse alone.
  function element.setAway(isAway)
    if isAway ~= away then
      away = isAway
      set(layer, "hidden", away or not element.inUse)
      -- The client sends no leave to a panel that hides under the mouse.
      onPanel, onCorner = false, false
      showGrip()
    end
  end

  -- A drag of the panel's bottom right corner from where start found it, driven by the grip and by edit mode. by
  -- returns whether the bounds changed, finish saves the size through deps.resized, and cancel puts it back,
  -- returning whether a drag was under way.
  function element.resize.start()
    drag = { w = bounds.w, rows = settings.meterRows, toW = bounds.w, toRows = settings.meterRows }
  end

  function element.resize.by(dx, dy)
    local w = math.floor(clamp(drag.w + dx + 0.5, WIDTHS.min, WIDTHS.max))
    local rowCount = drag.rows
    if settings.meterAbilities then
      rowCount = math.floor(clamp(drag.rows + dy / ROW_H + 0.5, ROWS.min, ROWS.max))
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

  local function moved()
    if deps.moved ~= nil then
      deps.moved()
    end
  end
  hold = grab.over(layer, {
    hover = function(over)
      onCorner = over ~= nil
      showGrip()
    end,
    press = element.resize.start,
    move = function(dx, dy)
      if element.resize.by(dx, dy) then
        moved()
      end
    end,
    release = element.resize.finish,
    cancel = function()
      if element.resize.cancel() then
        moved()
      end
    end,
    lost = deps.menuOpen,
  })
  hold.add(corner)

  on(edge, "ONSCROLLWHEEL", function(_, delta)
    rows.turn(delta)
  end)
  on(edge, "ONMOUSEOVER", function()
    onPanel = true
    showGrip()
  end)
  on(edge, "ONMOUSELEAVE", function()
    onPanel = false
    showGrip()
  end)

  -- Runs every frame to move a held grip or scrollbar thumb, and returns before reading the mouse unless one is held.
  function element.follow()
    rows.follow()
    hold.follow()
  end

  -- Lets go of a held grip or thumb, for Esc. Returns whether the grip was held.
  function element.cancel()
    rows.cancel()
    return hold.cancel()
  end

  -- Frees what the grip and the scrollbar built on root's screen layer.
  function element.destroy()
    rows.destroy()
    hold.destroy()
  end

  -- Takes a src/settings/style look's fonts, returning at once for the look it shows. Returns whether its bounds
  -- changed, as they do for a width or row count set since it last drew.
  function element.setLook(newLook)
    if newLook == look then
      return false
    end
    look = newLook
    local small = id.Font[look.fonts.small]
    for _, head in ipairs(heads) do
      head.style = hudparts.resolve(look.labels[head.id], look, head.role)
      set(head.label, "font", id.Font[head.style.font])
      if head.label ~= rate then
        set(head.label, "rgb", head.style.rgb or meter.TEXT_RGB[head.id])
      end
    end
    warning = draw.textConfig(small, ui.AlignMode.CENTRE, WARN)
    rows.setFont(small)
    return render()
  end

  element.setLook(DEFAULT_LOOK)
  return element
end

return meter
