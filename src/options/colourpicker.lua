-- The colour popup a colour row opens: a chip per named colour, the shades to pick one by eye, a hex field, the colour
-- the setting had as it opened, an opacity field and the recent custom colours. A colour that can change with health
-- has a src/options/healthstrip over them, whose chosen mark's colour it picks, and one with rows behind it, as a
-- border has for its size, has them under them. A press in the shades picks there and keeps picking as the cursor moves
-- until release, which saves.
local colour = require("src/lib/colour")
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local form = require("src/ui/form")
local grid = require("src/options/grid")
local grab = require("src/ui/grab")
local healthstrip = require("src/options/healthstrip")
local panel = require("src/ui/panel")
local savedappearance = require("src/settings/savedappearance")
local shades = require("src/options/shades")
local style = require("src/settings/style")

local colourpicker = {}

local set = draw.set
local rect = draw.rect
local FONTS = draw.FONTS
local COLOURS = draw.WINDOW

-- The space round its parts and between them.
local PAD = panel.PAD
-- How much of the control it opens beside shows when the popup has to go over its end: its colour.
local SEEN = 40
local CHIP_COLUMNS = 3
local CHIP_H = 24
-- A chip's swatch, and how far in from its edge that and its label start, which leaves the longest label room.
local CHIP_SWATCH, SWATCH_IN, LABEL_IN = 10, 4, 16
local FIELD_H = 22
local SMALL = 16
local LABEL_H = 14
-- The width of the opacity's field, and of the Before and Now swatches.
local PERCENT_W, HELD_W = 42, 24

local INNER_W = grid.COLUMN_W
colourpicker.W = INNER_W + 2 * PAD
-- What the shades leave for the fields beside them.
local SIDE_W = INNER_W - shades.W - shades.HUE_W - 2 * PAD

-- The popup's height h for count chips and its parts' boxes, from its top left: chips in rows of CHIP_COLUMNS, the
-- shades with the hex field, Before and Now beside them, the opacity strip and field, and the Recent row's label and
-- swatches, all under a healthstrip healthH tall, 0 with none, and over the setting's own rows, footH tall. foot is
-- where those start.
local function layout(count, healthH, footH)
  local first = PAD + healthH
  local chipW = (INNER_W + PAD) // CHIP_COLUMNS - PAD
  local chips = {}
  for i = 1, count do
    local column = (i - 1) % CHIP_COLUMNS
    local line = (i - 1) // CHIP_COLUMNS
    chips[i] = { x = PAD + column * (chipW + PAD), y = first + line * (CHIP_H + PAD), w = chipW, h = CHIP_H }
  end
  local rows = (count + CHIP_COLUMNS - 1) // CHIP_COLUMNS
  local top = first + rows * CHIP_H + (rows - 1) * PAD + PAD
  local hueX = PAD + shades.W + PAD
  local sideX = hueX + shades.HUE_W + PAD
  local fadeY = top + shades.H + PAD
  local recentY = fadeY + FIELD_H + PAD
  local footY = recentY + SMALL + PAD
  return {
    h = footY + footH + (footH > 0 and PAD or 0),
    foot = footY,
    chips = chips,
    square = { x = PAD, y = top, w = shades.W, h = shades.H },
    hue = { x = hueX, y = top, w = shades.HUE_W, h = shades.H },
    hexLabel = { x = sideX, y = top, w = SIDE_W, h = LABEL_H },
    hex = { x = sideX, y = top + LABEL_H + 2, w = SIDE_W, h = FIELD_H },
    before = { x = sideX, y = top + LABEL_H + FIELD_H + PAD + 2, w = SIDE_W, h = SMALL },
    now = { x = sideX, y = top + LABEL_H + FIELD_H + 2 * PAD + SMALL + 2, w = SIDE_W, h = SMALL },
    opacity = {
      x = PAD,
      y = fadeY + (FIELD_H - shades.OPACITY_H) // 2,
      w = shades.W + PAD + shades.HUE_W,
      h = shades.OPACITY_H,
    },
    opacityLabel = { x = sideX, y = fadeY, w = SIDE_W - PERCENT_W, h = FIELD_H },
    percent = { x = sideX + SIDE_W - PERCENT_W, y = fadeY, w = PERCENT_W, h = FIELD_H },
    recentLabel = { x = PAD, y = recentY, w = 50, h = SMALL },
    recent = { x = PAD + 50, y = recentY, size = SMALL, gap = 4 },
  }
end

-- The layout of the popup for setting, byHealth while its colour changes with health, with x and y its top left on a
-- page pageW by pageH. opener is the box { x, y, w, h } of the control that opens it.
--
-- It opens under the opener, with its parts in line with the row that is in. With no room there it opens beside it, to
-- the right, or to the left when the right would leave less than SEEN of the opener showing. A colour that can change
-- with health always has it beside, at the height the taller of its two layouts needs, so that it stays put as Colour
-- by health is ticked.
local function placedLayout(setting, byHealth, foot, opener, pageW, pageH)
  local count, health = #setting.choices, setting.health
  local healthH = health and (byHealth and healthstrip.ON_H or healthstrip.OFF_H) or 0
  local box = layout(count, healthH, form.height(foot))
  local below, openerRight = opener.y + opener.h, opener.x + opener.w
  if health == nil and below + panel.TITLE_H + box.h <= pageH then
    box.x = clamp(openerRight + PAD, colourpicker.W, pageW) - colourpicker.W
    box.y = below
    return box
  end
  local right, left = math.min(openerRight, pageW - colourpicker.W), math.max(0, opener.x - colourpicker.W)
  box.x = right >= opener.x + SEEN and right or left
  local tallest = panel.TITLE_H + (health and layout(count, healthstrip.ON_H, 0).h or box.h)
  box.y = clamp(opener.y, 0, math.max(0, pageH - tallest))
  return box
end

-- Draws rgb on canvas as a w by h swatch at x, y with a dark edge.
local function addSwatch(canvas, x, y, w, h, rgb)
  canvas:AddRectangle(x, y, w, h, draw.opaque(COLOURS.border))
  draw.addSwatch(canvas, x + 1, y + 1, w - 2, h - 2, rgb)
end

-- Draws a chip for each of choices on canvas in boxes, its colour from rgbOf, with a ring round the one whose id is
-- chosen.
local function addChips(canvas, boxes, choices, chosen, rgbOf)
  canvas:Clear()
  for i, choice in ipairs(choices) do
    local b = boxes[i]
    local on = choice.id == chosen
    canvas:AddRectangle(b.x, b.y, b.w, b.h, draw.opaque(on and COLOURS.ring or COLOURS.border))
    canvas:AddRectangle(b.x + 1, b.y + 1, b.w - 2, b.h - 2, draw.opaque(on and COLOURS.buttonHover or COLOURS.button))
    addSwatch(canvas, b.x + SWATCH_IN, b.y + (b.h - CHIP_SWATCH) // 2, CHIP_SWATCH, CHIP_SWATCH, rgbOf(choice.id))
    local x, w = b.x + LABEL_IN, b.w - LABEL_IN - 1
    draw.addEdgedText(canvas, x, b.y, w, b.h, choice.label, FONTS.small, 0xffffff, COLOURS.border)
  end
end

-- Draws the Before and Now swatches and the recent colours on canvas, in the boxes of layout.
local function addSwatches(canvas, box, before, now, recent)
  canvas:Clear()
  addSwatch(canvas, box.before.x, box.before.y, HELD_W, SMALL, before)
  addSwatch(canvas, box.now.x, box.now.y, HELD_W, SMALL, now)
  for i, rgb in ipairs(recent) do
    addSwatch(canvas, box.recent.x + (i - 1) * (SMALL + box.recent.gap), box.recent.y, SMALL, SMALL, rgb)
  end
end

-- rgb at the opacity of last, the colour it takes the place of, or solid over one that does not show at all.
local function replacing(last, rgb)
  local opacity = colour.opacity(last)
  return colour.with(rgb, opacity > 0 and opacity or 100)
end

-- value, which shows as rgb, at opacity, percent. One that follows the combat style still does, and any other named
-- colour becomes the colour it shows.
local function atOpacity(value, rgb, opacity)
  if opacity == colour.opacity(rgb) then
    return value
  end
  return colour.with(colour.split(value) == colour.STYLE and colour.STYLE or rgb, opacity)
end

-- The names of the popup's parts, on parent in box, its layout.
local function addLabels(parent, box)
  local function label(b, x, content)
    local t = draw.windowText(parent, FONTS.small, ui.AlignMode.TOPLEFT, b.x + x, b.y, b.w - x, b.h)
    set(t, "content", content)
  end
  label(box.hexLabel, 0, "Hex")
  label(box.before, HELD_W + PAD, "Before")
  label(box.now, HELD_W + PAD, "Now")
  label(box.opacityLabel, 0, "Opacity")
  label(box.recentLabel, 0, "Recent")
end

-- A transparent hit area over b, { x, y, w, h } on parent.
local function clearArea(parent, b)
  local area = draw.hitArea(rect(parent, COLOURS.border, b.x, b.y, b.w, b.h))
  set(area, "alpha", 0)
  return area
end

-- Whether setting's colour changes with health.
local function onHealth(setting)
  local value = setting.health and setting.health.get()
  return value and value.on or false
end

-- The rows under the rest of the popup, always the same ones for a setting.
local function footOf(setting)
  return form.live(setting.gear and setting.gear() or {})
end

-- Builds the popup for setting, as colourpicker.create takes one, opened from opener, a box. page: { layer, w, h,
-- saved, shade, the src/options/shades it uses, panel, the src/ui/panel it opens }. Returns { redraw(), follow(),
-- cancel(), destroy(), stale() }, stale saying whether the colour began or stopped changing with health since, which
-- lays it out anew.
local function build(page, setting, opener)
  local byHealth = onHealth(setting)
  local foot = footOf(setting)
  local box = placedLayout(setting, byHealth, foot, opener, page.w, page.h)
  local shade, saved = page.shade, page.saved
  local view = {}
  -- What a pick changes: the setting, or the healthstrip's chosen mark while the colour changes with health.
  local target = setting
  -- The value picked as the popup opened or another mark was chosen, which Before shows.
  local before
  -- The value from before a press in the shades, while it is held.
  local from
  -- What the chips and the swatches last drew, and the hex field last showed, so that a redraw leaves the field alone
  -- while it is typed in.
  local chipsDrawn, swatchesDrawn, hexShown

  -- The popup's own layer, and one over the whole page for the areas that hold a press.
  local layer, layerX, layerY = page.panel.open(setting.label, colourpicker.W, box.h, { x = box.x, y = box.y })
  local over = draw.new(ui.Layer, page.layer)
  draw.size(over, page.w, page.h)

  -- Saves value in place of last, unless it is the same, and keeps a new custom colour among the recent ones.
  local function commit(value, last)
    if value ~= last then
      if type(value) == "number" and colour.plain(value) ~= colour.plain(target.rgbOf(last)) then
        saved.addRecentColour(colour.plain(value))
      end
      target.set(value)
    end
  end

  -- Saves rgb at the opacity shown.
  local function commitColour(rgb)
    local last = target.get()
    commit(replacing(target.rgbOf(last), rgb), last)
  end

  -- The value picked, at opacity, percent.
  local function fadedTo(opacity)
    local value = target.get()
    return atOpacity(value, target.rgbOf(value), opacity)
  end

  local function clickArea(b, onClick)
    draw.on(clearArea(layer, b), "ONCLICK", onClick)
  end

  -- A press on b, a box of the popup, which goes on with the cursor anywhere on the page, for src/ui/grab's handlers.
  local holds = {}
  local function hold(b, handlers)
    holds[#holds + 1] = grab.hold(clearArea(over, b), handlers)
    holds[#holds].rest(layerX + b.x, layerY + b.y, b.w, b.h)
  end

  -- A canvas over the popup's top h.
  local function canvasDown(h)
    local canvas = draw.new(ui.Canvas, layer)
    draw.size(canvas, colourpicker.W, h)
    return canvas
  end

  local chips = canvasDown(box.square.y)
  for i, choice in ipairs(setting.choices) do
    clickArea(box.chips[i], function()
      commit(choice.id, target.get())
    end)
  end
  shade.build(layer, box)

  -- Starts over from the value picked, as the popup opens or another mark is chosen.
  local function restart()
    before = target.get()
    view.redraw()
  end

  local strip
  if setting.health ~= nil then
    strip = healthstrip.create(layer, PAD, PAD, setting, byHealth, hold, restart)
    target = strip.mark or setting
  end
  local footRows = form.create(layer, PAD, box.foot, INNER_W, foot)

  addLabels(layer, box)
  local hex = controls.inputField(layer, box.hex.x, box.hex.y, box.hex.w, box.hex.h, 7)
  -- A typed colour saves on Enter. The field may report after the popup has closed.
  controls.onEdit(hex, function(_, reason, contents)
    local rgb = style.parseHex(contents)
    if layer ~= nil and reason == ui.InputFieldActionResult.SUBMIT and rgb ~= nil then
      commitColour(rgb)
    end
  end)
  local part = box.percent
  local percent = controls.numberField(layer, part.x, part.y, part.w, part.h, 0, 100, function(n)
    commit(fadedTo(n), target.get())
  end, 1)
  local swatches = canvasDown(box.h)
  clickArea(box.before, function()
    commit(before, target.get())
  end)
  local recent = box.recent
  for i = 1, savedappearance.RECENT_COLOURS do
    local x = recent.x + (i - 1) * (recent.size + recent.gap)
    clickArea({ x = x, y = recent.y, w = recent.size, h = recent.size }, function()
      local rgb = saved.recentColours()[i]
      if rgb ~= nil then
        commitColour(rgb)
      end
    end)
  end

  -- Draws the chips with a ring round chosen, an id or nil.
  local function drawChips(chosen)
    local key = tostring(chosen)
    for _, choice in ipairs(setting.choices) do
      key = key .. ":" .. target.rgbOf(choice.id)
    end
    if key ~= chipsDrawn then
      chipsDrawn = key
      addChips(chips, box.chips, setting.choices, chosen, target.rgbOf)
    end
  end

  -- Draws the Before and Now swatches and the recent colours.
  local function drawSwatches(rgb)
    local colours, old = saved.recentColours(), target.rgbOf(before)
    local key = rgb .. ":" .. old .. ":" .. table.concat(colours, ":")
    if key ~= swatchesDrawn then
      swatchesDrawn = key
      addSwatches(swatches, box, old, rgb, colours)
    end
  end

  -- Shows rgb in the shades, the fields and the swatches.
  local function mark(rgb)
    shade.show(rgb, from ~= nil)
    local plain = colour.plain(rgb)
    if plain ~= hexShown then
      hexShown = plain
      set(hex, "content", style.formatHex(plain))
    end
    percent.show(colour.opacity(rgb))
    drawSwatches(rgb)
  end

  -- Shows what a press at x, y on strips, "square", "hue" or "opacity", picks, on the HUD and, through the page's
  -- redraw, in the popup, unsaved.
  local function pickAt(strips, x, y)
    local last = target.get()
    local rgb = target.rgbOf(last)
    local value = strips == "opacity" and fadedTo(shade.opacityAt(x))
      or replacing(rgb, shade.pick(x, y, rgb, strips == "hue"))
    if value ~= last then
      target.set(value, true)
    end
    -- The page redraws the popup only for a new colour, and a hue picked for a grey keeps the one it had.
    mark(target.rgbOf(value))
  end

  for _, strips in ipairs({ "square", "hue", "opacity" }) do
    local startX, startY
    hold(box[strips], {
      press = function(x, y)
        from, startX, startY = target.get(), x, y
        pickAt(strips, x, y)
      end,
      move = function(dx, dy)
        pickAt(strips, startX + dx, startY + dy)
      end,
      release = function()
        local last = from
        from = nil
        commit(target.get(), last)
      end,
      cancel = function()
        local value = from
        from = nil
        target.set(value, true)
      end,
    })
  end

  function view.stale()
    return byHealth ~= onHealth(setting)
  end

  function view.redraw()
    if view.stale() then
      return
    end
    if strip ~= nil then
      strip.show()
    end
    footRows.show(footOf(setting))
    local value = target.get()
    drawChips(type(value) == "string" and colour.split(value) or nil)
    mark(target.rgbOf(value))
  end

  function view.follow()
    for _, area in ipairs(holds) do
      area.follow()
    end
  end

  function view.cancel()
    local held = false
    for _, area in ipairs(holds) do
      held = area.cancel() or held
    end
    return held
  end

  -- Frees what the popup holds outside its own layer, and has its fields save nothing more.
  function view.destroy()
    percent.close()
    footRows.close()
    if strip ~= nil then
      strip.close()
    end
    over:Destroy()
    layer = nil
  end

  restart()
  return view
end

-- A popup on layer, which spans a page pageW by pageH. saved is src/settings/settings, for the recent custom colours,
-- and toggled runs as it opens or closes, for the box it opened from to be drawn again. A colour setting is { label,
-- choices, get(), rgbOf(value), set(value, unsaved), health, gear }: choices lists { id, label }, get gives its value,
-- an id or a src/lib/colour number, rgbOf the colour a value stands for, set saves a value, or with unsaved only shows
-- it on the HUD, health is src/ui/swatch blend's, for a colour that can change with health, and gear() gives the
-- src/options/rows rows under the rest.
function colourpicker.create(layer, pageW, pageH, saved, toggled)
  local p = {}
  -- The src/ui/form cell whose row is the setting picked, the box it opened from, and what build returned.
  local cell, opener, view = nil, nil, nil
  local page = { layer = layer, w = pageW, h = pageH, saved = saved, shade = shades.create() }
  page.panel = panel.create(layer, function()
    view.destroy()
    view = nil
    toggled()
  end)
  p.isOpen = page.panel.isOpen

  -- Ends a held press, putting back the colour from before it. Returns whether there was one.
  function p.cancel()
    return view ~= nil and view.cancel()
  end

  function p.close()
    p.cancel()
    page.panel.close()
  end

  -- Whether the popup is open for other, a form cell.
  function p.shows(other)
    return view ~= nil and cell == other
  end

  -- Opens the popup for the setting that is the row of opened, from the box { x, y, w, h } on layer.
  function p.open(opened, box)
    p.close()
    cell, opener = opened, box
    view = build(page, cell.row, opener)
    toggled()
  end

  -- Redraws the open popup from the setting's value, previewed or saved.
  function p.redraw()
    if view ~= nil then
      view.redraw()
    end
  end

  -- Moves a held press with the cursor, run every frame. A colour that began or stopped changing with health has the
  -- popup built again here, as the check box pressed goes with it.
  function p.follow()
    if view == nil then
      return
    end
    if view.stale() then
      p.open(cell, opener)
    end
    view.follow()
  end

  return p
end

return colourpicker
