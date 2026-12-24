-- The colour popup the options window opens beside a colour setting's bar: a chip per named colour, the shades to pick
-- one by eye, a hex field, the colour the setting had as it opened, an opacity field and the recent custom colours. A
-- colour that can change with health has a src/options/healthstrip over them, whose chosen mark's colour it picks, and
-- a border the rest of its look under them. A press in the shades picks there and keeps picking as the cursor moves
-- until release, which saves. Built on open and destroyed on close, so it holds none of the plugin layer's ids while
-- closed.
local borderrows = require("src/options/borderrows")
local colour = require("src/lib/colour")
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local grab = require("src/ui/grab")
local healthstrip = require("src/options/healthstrip")
local savedappearance = require("src/settings/savedappearance")
local shades = require("src/options/shades")
local style = require("src/settings/style")

local colourpicker = {}

local set = draw.set
local rect = draw.rect
local FONTS = draw.FONTS
local COLOURS = draw.WINDOW

local PAD = 10
local GAP = 6
-- The space between the popup and the control it opens beside.
local OPEN_GAP = 4
local CHIP_COLUMNS = 3
local CHIP_H = 24
local CHIP_SWATCH = 12
local HUE_GAP = 8
local SIDE_W = 92
local FIELD_H = 22
local SMALL = 16
local LABEL_H = 14
-- The width of the opacity's field, and of the Before and Now swatches.
local PERCENT_W, HELD_W = 42, 24

colourpicker.W = PAD + shades.W + HUE_GAP + shades.HUE_W + GAP + SIDE_W + PAD

-- The popup's height h for count chips and its parts' boxes, from its top left: chips in rows of CHIP_COLUMNS, the
-- shades with the hex field, Before and Now beside them, the opacity strip and field, and the Recent row's label and
-- swatches, all under a healthstrip healthH tall, 0 with none. edge is src/options/borderrows' box under the rest,
-- edgeH tall, 0 for a colour that is not a border's.
local function layout(count, healthH, edgeH)
  local first = PAD + healthH
  local chipW = (colourpicker.W - 2 * PAD - (CHIP_COLUMNS - 1) * GAP) // CHIP_COLUMNS
  local chips = {}
  for i = 1, count do
    local column = (i - 1) % CHIP_COLUMNS
    local line = (i - 1) // CHIP_COLUMNS
    chips[i] = { x = PAD + column * (chipW + GAP), y = first + line * (CHIP_H + GAP), w = chipW, h = CHIP_H }
  end
  local rows = (count + CHIP_COLUMNS - 1) // CHIP_COLUMNS
  local top = first + rows * CHIP_H + (rows - 1) * GAP + PAD
  local hueX = PAD + shades.W + HUE_GAP
  local sideX = hueX + shades.HUE_W + GAP
  local fadeY = top + shades.H + PAD
  local recentY = fadeY + FIELD_H + GAP
  local edgeY = recentY + SMALL + PAD
  return {
    h = edgeH > 0 and edgeY + edgeH + PAD or edgeY,
    chips = chips,
    square = { x = PAD, y = top, w = shades.W, h = shades.H },
    hue = { x = hueX, y = top, w = shades.HUE_W, h = shades.H },
    hexLabel = { x = sideX, y = top, w = SIDE_W, h = LABEL_H },
    hex = { x = sideX, y = top + LABEL_H + 2, w = SIDE_W, h = FIELD_H },
    before = { x = sideX, y = top + LABEL_H + FIELD_H + GAP + 2, w = SIDE_W, h = SMALL },
    now = { x = sideX, y = top + LABEL_H + FIELD_H + 2 * GAP + SMALL + 2, w = SIDE_W, h = SMALL },
    opacity = {
      x = PAD,
      y = fadeY + (FIELD_H - shades.OPACITY_H) // 2,
      w = shades.W + HUE_GAP + shades.HUE_W,
      h = shades.OPACITY_H,
    },
    opacityLabel = { x = sideX, y = fadeY, w = SIDE_W - PERCENT_W, h = FIELD_H },
    percent = { x = sideX + SIDE_W - PERCENT_W, y = fadeY, w = PERCENT_W, h = FIELD_H },
    recentLabel = { x = PAD, y = recentY, w = 50, h = SMALL },
    recent = { x = PAD + 50, y = recentY, size = SMALL, gap = 4 },
    edge = { x = PAD, y = edgeY, w = colourpicker.W - 2 * PAD, h = edgeH },
  }
end

-- The layout of the popup for setting, byHealth while its colour changes with health, with x and y on a page pageW by
-- pageH: under its control, at place as openBeside takes it. One too low for that has it beside it, clear of the page's
-- preview, or over it where left is not known. A colour that can change with health always has it beside, where it
-- stays as that turns on and off. Beside is to the left where that fits, since the previews draw in the middle of
-- their page.
local function boxAt(setting, byHealth, place, pageW, pageH)
  local count, health, border = #setting.choices, setting.health, setting.border
  local healthH = health and (byHealth and healthstrip.ON_H or healthstrip.OFF_H) or 0
  local box = layout(count, healthH, border and borderrows.height(border.plain) or 0)
  local low = place.bottom + OPEN_GAP + box.h > pageH
  if health ~= nil or low and place.left ~= nil then
    local x = place.left - OPEN_GAP - colourpicker.W
    local tallest = health and layout(count, healthstrip.ON_H, 0).h or box.h
    box.x = x >= 0 and x or math.min(place.right + OPEN_GAP, pageW - colourpicker.W)
    box.y = math.max(0, math.min(place.top, pageH - tallest))
  else
    box.x = math.max(0, math.min(place.right, pageW) - colourpicker.W)
    box.y = low and math.max(0, place.top - OPEN_GAP - box.h) or place.bottom + OPEN_GAP
  end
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
    addSwatch(canvas, b.x + 6, b.y + (b.h - CHIP_SWATCH) // 2, CHIP_SWATCH, CHIP_SWATCH, rgbOf(choice.id))
    local tx = b.x + CHIP_SWATCH + 10
    draw.addEdgedText(canvas, tx, b.y, b.w - (tx - b.x) - 2, b.h, choice.label, FONTS.small, 0xffffff, COLOURS.border)
  end
end

-- Draws the Before and Now swatches and the recent colours on canvas, in the boxes of colourpicker.layout.
local function addSwatches(canvas, box, before, now, recent)
  canvas:Clear()
  addSwatch(canvas, box.before.x, box.before.y, HELD_W, SMALL, before)
  addSwatch(canvas, box.now.x, box.now.y, HELD_W, SMALL, now)
  for i, rgb in ipairs(recent) do
    addSwatch(canvas, box.recent.x + (i - 1) * (SMALL + box.recent.gap), box.recent.y, SMALL, SMALL, rgb)
  end
end

-- rgb at the opacity of held, the colour it is picked over, or solid over one that does not show at all.
local function replacing(held, rgb)
  local opacity = colour.opacity(held)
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
  label(box.before, HELD_W + GAP, "Before")
  label(box.now, HELD_W + GAP, "Now")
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

-- Builds the popup for setting, as colourpicker.create takes one, at place, as openBeside takes it. page: { layer, w,
-- h, saved, shade, the src/options/shades it uses, close() }. Returns { redraw(), follow(), cancel(), destroy(),
-- stale() }, stale saying whether the colour began or stopped changing with health since, which lays it out anew.
local function build(page, setting, place)
  local byHealth = onHealth(setting)
  local box = boxAt(setting, byHealth, place, page.w, page.h)
  local shade, saved = page.shade, page.saved
  local view = {}
  -- What a pick changes: the setting, or the healthstrip's chosen mark while the colour changes with health.
  local target = setting
  -- The value picked as the popup opened or another mark was chosen, and the one last saved, so a click that changes
  -- nothing saves nothing.
  local before, committed
  -- The value from before a press in the shades, while it is held.
  local from = nil
  -- What the chips, the swatches and the hex field last drew. A redraw leaves the field alone while it is typed in.
  local chipsDrawn, swatchesDrawn, hexShown

  -- A layer over the whole page, where a click outside the popup closes it, and the popup's own on it.
  local root = draw.new(ui.Layer, page.layer)
  draw.size(root, page.w, page.h)
  draw.on(clearArea(root, { x = 0, y = 0, w = page.w, h = page.h }), "ONCLICK", page.close)
  local panel = draw.new(ui.Layer, root)
  draw.pos(panel, box.x, box.y)
  draw.size(panel, colourpicker.W, box.h)
  draw.hitArea(rect(panel, COLOURS.border, 0, 0, colourpicker.W, box.h))
  rect(panel, COLOURS.popup, 1, 1, colourpicker.W - 2, box.h - 2)

  -- Saves value unless it is the value last saved, and keeps a new custom colour among the recent ones.
  local function commit(value)
    if value ~= committed then
      if type(value) == "number" and colour.plain(value) ~= colour.plain(target.rgbOf(committed)) then
        saved.addRecentColour(colour.plain(value))
      end
      committed = value
      target.set(value)
    end
  end

  -- Saves rgb at the opacity shown.
  local function commitColour(rgb)
    commit(replacing(target.rgbOf(target.get()), rgb))
  end

  -- The value picked, at opacity, percent.
  local function fadedTo(opacity)
    local value = target.get()
    return atOpacity(value, target.rgbOf(value), opacity)
  end

  local function clickArea(b, onClick)
    draw.on(clearArea(panel, b), "ONCLICK", onClick)
  end

  -- A press on b, a box of the popup, which goes on with the cursor anywhere on the page, for src/ui/grab's handlers.
  local holds = {}
  local function hold(b, handlers)
    local area = clearArea(root, b)
    holds[#holds + 1] = grab.hold(area, handlers)
    holds[#holds].rest(box.x + b.x, box.y + b.y, b.w, b.h)
  end

  -- A canvas over the popup's top h.
  local function canvasDown(h)
    local canvas = draw.new(ui.Canvas, panel)
    draw.size(canvas, colourpicker.W, h)
    return canvas
  end

  local chips = canvasDown(box.square.y)
  for i, choice in ipairs(setting.choices) do
    clickArea(box.chips[i], function()
      commit(choice.id)
    end)
  end
  shade.build(panel, box)

  -- Starts over from the value picked, as the popup opens or another mark is chosen.
  local function restart()
    before = target.get()
    committed = before
    view.redraw()
  end

  local strip, edge
  if setting.health ~= nil then
    strip = healthstrip.create(panel, PAD, PAD, setting, byHealth, hold, restart)
    target = strip.mark or setting
  end
  if setting.border ~= nil then
    edge = borderrows.create(panel, box.edge, {
      plain = setting.border.plain,
      get = setting.border.get,
      set = function(border)
        setting.border.set(border)
        committed = target.get()
      end,
    })
  end

  addLabels(panel, box)
  local hex = controls.inputField(panel, box.hex.x, box.hex.y, box.hex.w, box.hex.h, 7)
  -- A typed colour saves on Enter. The field may report after the popup has closed.
  controls.onEdit(hex, function(_, reason, contents)
    local rgb = style.parseHex(contents)
    if root ~= nil and reason == ui.InputFieldActionResult.SUBMIT and rgb ~= nil then
      commitColour(rgb)
    end
  end)
  local at = box.percent
  local percent = controls.numberField(panel, at.x, at.y, at.w, at.h, 0, 100, function(n)
    commit(fadedTo(n))
  end, 1)
  local swatches = canvasDown(box.h)
  clickArea(box.before, function()
    commit(before)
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

  -- Shows what a press at x, y on part of the shades picks, on the HUD and, through the page's redraw, in the popup,
  -- unsaved.
  local function pickAt(part, x, y)
    local held = target.get()
    local rgb = target.rgbOf(held)
    local value = part == "opacity" and fadedTo(shade.opacityAt(x))
      or replacing(rgb, shade.pick(x, y, rgb, part == "hue"))
    if value ~= held then
      target.set(value, true)
    end
    -- The page redraws the popup only for a new colour, and a hue picked for a grey keeps the one it had.
    mark(target.rgbOf(value))
  end

  for _, part in ipairs({ "square", "hue", "opacity" }) do
    local startX, startY
    hold(box[part], {
      press = function(x, y)
        from, startX, startY = target.get(), x, y
        pickAt(part, x, y)
      end,
      move = function(dx, dy)
        pickAt(part, startX + dx, startY + dy)
      end,
      release = function()
        from = nil
        commit(target.get())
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
    if edge ~= nil then
      edge.show()
    end
    local value = target.get()
    drawChips(type(value) == "string" and colour.split(value) or nil)
    mark(target.rgbOf(value))
  end

  function view.follow()
    for _, held in ipairs(holds) do
      held.follow()
    end
  end

  function view.cancel()
    for _, held in ipairs(holds) do
      held.cancel()
    end
  end

  -- Frees the popup, saving nothing.
  function view.destroy()
    percent.close()
    if strip ~= nil then
      strip.close()
    end
    if edge ~= nil then
      edge.close()
    end
    root:Destroy()
    root = nil
  end

  restart()
  return view
end

-- A popup on layer, an options page pageW by pageH, closed by a click outside it. saved is src/settings/settings, for
-- the recent custom colours, and closed runs as it closes. A colour setting is { choices, get(), rgbOf(value),
-- set(value, unsaved), health, border }: choices lists { id, label }, get gives its value, an id or a src/lib/colour
-- number, rgbOf the colour a value stands for, set saves a value, or with unsaved only shows it on the HUD, health is
-- src/ui/form blend's, for a colour that can change with health, and border is src/options/borderrows', for a border's
-- colour.
function colourpicker.create(layer, pageW, pageH, saved, closed)
  local p = {}
  local page = { layer = layer, w = pageW, h = pageH, saved = saved, shade = shades.create() }
  -- The setting the popup is open for, where it opened, as openBeside takes it, and what build returned.
  local setting, place, view = nil, nil, nil

  -- Ends a held press, putting back the colour from before it.
  function p.cancel()
    if view ~= nil then
      view.cancel()
    end
  end

  -- Frees the popup without showing or saving anything, as the options window is destroyed.
  function p.destroy()
    if view ~= nil then
      view.destroy()
    end
    view, setting = nil, nil
  end

  function p.close()
    if view ~= nil then
      p.cancel()
      p.destroy()
      closed()
    end
  end
  page.close = p.close

  -- Whether the popup is open for setting s.
  function p.shows(s)
    return view ~= nil and setting == s
  end

  function p.isOpen()
    return view ~= nil
  end

  -- Opens the popup for setting s, whose control ends at right from top to bottom. left is where the control starts,
  -- which a setting with health needs.
  function p.openBeside(right, top, bottom, s, left)
    p.close()
    setting, place = s, { right = right, top = top, bottom = bottom, left = left }
    view = build(page, setting, place)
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
      view.destroy()
      view = build(page, setting, place)
    end
    view.follow()
  end

  return p
end

return colourpicker
