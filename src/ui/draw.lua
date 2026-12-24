-- Drawing primitives shared by the HUD elements, the options window and edit mode: fonts, colours, and
-- component builders and writers that skip unchanged values and log a refused property write once instead of
-- erroring. src/ui/controls builds the window's buttons and fields on them.
local colour = require("src/lib/colour")
local style = require("src/settings/style")

local draw = {}

-- Closest client fonts to 13px values, 10px labels and seconds sized to each tile.
-- row is the letters of body a size smaller, which fit a setting's name beside its control.
draw.FONTS = {
  body = id.Font.MUSEO_SANS_13PT_BOLD,
  row = id.Font.NOTOSANS_SEMIBOLD_13,
  small = id.Font.NOTOSANS_BOLD_10,
  seconds = id.Font.MUSEO_SANS_17PT_BOLD,
  smallSeconds = id.Font.MUSEO_SANS_15PT_BOLD,
}
-- How tall the first three draw, for src/settings/labels to measure text by.
draw.POINTS = { body = 15, row = 14, small = 11 }

draw.COLOURS = {
  border = 0x000000,
  track = 0x1a1d21,
  healthTrack = style.EMPTY_HEALTH,
  adrenaline = 0xffb000,
  text = 0xffffff,
  emptyBlock = 0x22262b,
  dimText = 0xc7ccd1,
  tooltipEdge = 0x3a3632,
  highlight = 0xffffff,
  -- The damage meter's and the minimap button's face and gold.
  hudPanel = 0x111417,
  gold = 0xffd24a,
  -- Edit mode and tooltip palette: warm near-black panels and a teal accent.
  panel = 0x110f0c,
  popup = 0x1a1816,
  button = 0x221e1b,
  buttonHover = 0x302b27,
  accent = 0x0cd29d,
  accentHover = 0x3ddcb1,
  accentText = 0x0b0a08,
  -- Edit mode: anchored buttons and the hovered anchor spot, and the other spots' edges.
  chip = 0xdfe4ea,
  spotEdge = 0x6b645c,
}

-- Options window palette: black panels and parchment text. What is chosen is filled with pick, a dark gold, inside a
-- thin accent edge, and accentText is dark text on a white mark. A key it shares with draw.COLOURS names the same role.
draw.WINDOW = {
  border = 0x000000,
  edge = 0x5a4b33,
  panel = 0x0c0b09,
  sidebar = 0x000000,
  row = 0x17140f,
  rowAlt = 0x201c16,
  line = 0x3a3326,
  popup = 0x17140f,
  button = 0x2b261f,
  buttonHover = 0x3d362c,
  bronze = 0x7a6a4c,
  accent = 0xf2c66d,
  pick = 0x3b2f14,
  accentText = 0x140e03,
  ring = 0xffffff,
  text = 0xf4ead2,
  mutedText = 0xe0d3b2,
}

local warned = {}
-- Last value written per component and field, so per-tick redraws only touch what changed.
local written = setmetatable({}, { __mode = "k" })
-- Each draw.edgedText label's edge: { copies, on, rgb }.
local edges = setmetatable({}, { __mode = "k" })
-- Label fields its edge copies repeat, and each copy's offset from the label.
local MIRRORED = { content = true, font = true, hidden = true, alpha = true, isShadowed = true }
local EDGE_OFFSETS = { { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }

local function writtenFor(obj)
  local fields = written[obj]
  if fields == nil then
    fields = {}
    written[obj] = fields
  end
  return fields
end

-- The edge of obj while it is on, or nil.
local function edgeOn(obj)
  local edge = edges[obj]
  return edge ~= nil and edge.on and edge or nil
end

-- The draw.float layer of each layer with one, and the layer those of each root go on.
local floats = setmetatable({}, { __mode = "k" })
local fronts = setmetatable({}, { __mode = "k" })
-- How far a float reaches past each side of its layer: room for the widest and tallest label outside an icon.
draw.FLOAT = { x = 450, y = 90 }

local function assign(obj, field, value)
  obj[field] = value
end

-- Layers draw.hold covers, each with the hidden state its element last set, and whether they are held hidden.
-- A steady layer is held only when every layer is, and never fades.
local holdable = setmetatable({}, { __mode = "k" })
local steady = setmetatable({}, { __mode = "k" })
local holding = false
local holdingAll = false
-- draw.conceal layers, hidden whatever their element sets.
local concealed = setmetatable({}, { __mode = "k" })
-- Each component built through draw.new and its parent, so draw.fade finds the components under a holdable
-- layer. Each component's root, the holdable layer it sits under or false, is cached until the next
-- draw.holdable.
local parents = setmetatable({}, { __mode = "k" })
local roots = setmetatable({}, { __mode = "k" })
-- The alpha each component was last given through draw.set, before draw.fade scales it, and the fade level.
local alphas = setmetatable({}, { __mode = "k" })
local fading = 1
-- The opacity, from 0 to 1, of the see-through colour each component was last given, which its alpha takes too.
local tints = setmetatable({}, { __mode = "k" })
-- The level each layer given to draw.fadeLayer fades what it holds to.
local layerFade = setmetatable({}, { __mode = "k" })

-- The layer everything c sits under was built on: the game's layer RuneUI draws on, which spans the window.
function draw.screen(c)
  while parents[c] ~= nil do
    c = parents[c]
  end
  return c
end

-- The holdable layer obj sits under, or false when it sits under none or under a steady one.
local function rootOf(obj)
  local root = roots[obj]
  if root == nil then
    root = false
    local c = obj
    while c ~= nil do
      if holdable[c] ~= nil then
        root = not steady[c] and c
        break
      end
      c = parents[c]
    end
    roots[obj] = root
  end
  return root
end

-- The level the draw.fadeLayer layer obj sits under fades it to, 1 under none.
local function ownLevel(obj)
  while obj ~= nil do
    if layerFade[obj] ~= nil then
      return layerFade[obj]
    end
    obj = parents[obj]
  end
  return 1
end

-- Writes value unless obj already holds it. A draw.edgedText label's edge copies take raw, the value as the
-- element set it, through draw.set.
local function write(obj, field, value, raw)
  local fields = writtenFor(obj)
  if fields[field] == value then
    return
  end
  -- Held first, as the client can report the write to a hook, such as a text field's, before it returns.
  local held = fields[field]
  fields[field] = value
  local ok, err = pcall(assign, obj, field, value)
  if ok then
    local edge = MIRRORED[field] and edgeOn(obj)
    if edge then
      if raw == nil then
        raw = value
      end
      for _, copy in ipairs(edge.copies) do
        draw.set(copy, field, raw)
      end
    end
    if field == "hidden" and floats[obj] ~= nil then
      write(floats[obj], field, value)
    end
  else
    fields[field] = held
    if not warned[field] then
      warned[field] = true
      log("cannot set " .. field .. ":", err)
    end
  end
end

-- The alpha obj was last given, 1 before that, at the opacity of its colour.
local function ownAlpha(obj)
  return (alphas[obj] or 1) * (tints[obj] or 1)
end

-- Writes a component property unless it already holds value, logging the first failure per property. An "rgb" can be a
-- see-through src/lib/colour, which scales the component's alpha. A draw.edgedText label's edge copies take the same
-- write while its edge is on. A layer given to draw.holdable
-- stays hidden while draw.hold holds it, and takes the hidden state set meanwhile once released. A component
-- under a holdable layer takes its alpha scaled by the draw.fade level. Runs on every redraw, so it passes
-- assign to pcall rather than building a closure per write.
function draw.set(obj, field, value)
  local raw = value
  if field == "hidden" and holdable[obj] ~= nil then
    holdable[obj] = value
    if steady[obj] then
      value = value or holdingAll
    else
      value = value or holding
    end
    value = value or concealed[obj] == true
  elseif field == "rgb" then
    local opacity = colour.opacity(value) / 100
    value = colour.plain(value)
    if opacity ~= (tints[obj] or 1) then
      tints[obj] = opacity ~= 1 and opacity or nil
      draw.set(obj, "alpha", alphas[obj] or 1)
    end
  elseif field == "alpha" then
    alphas[obj] = value
    value = ownAlpha(obj)
    raw = value
    if fading ~= 1 and rootOf(obj) then
      value = value * fading
    elseif next(layerFade) ~= nil then
      value = value * ownLevel(obj)
    end
  end
  write(obj, field, value, raw)
end

-- Stand-ins draw.new returned for creates the client refused, and whether one was refused in the draw.whole under way.
local standIns = setmetatable({}, { __mode = "k" })
local refused = false

local function noop() end

-- A stand-in keeps what is written to it and takes every method as a no-op, so code building on it carries on.
local STAND_IN = {
  __index = function(_, key)
    if type(key) == "string" and key:match("^%u") then
      return noop
    end
  end,
}

local function standIn()
  local s = setmetatable({}, STAND_IN)
  standIns[s] = true
  return s
end

-- Called through pcall: the client aborts on a constructor passed to pcall directly, but not through a Lua
-- function.
local function create(kind, parent)
  return kind.new(parent)
end

-- Builds a component of kind, such as ui.Sprite, on parent. Every component RuneUI builds goes through this,
-- so draw.fade reaches them, and one built while faded, such as a tile's lazily built queued border, starts at
-- the fade's level. The client refuses a create once its root's 4096 dynamic ids are taken, by every plugin on
-- it together; a refused create returns a stand-in, as does a create on a stand-in, and the first of a draw.whole logs.
function draw.new(kind, parent)
  if standIns[parent] then
    return standIn()
  end
  local ok, c = pcall(create, kind, parent)
  if not ok or c == nil then
    if not refused then
      log("cannot build a component:", c)
    end
    refused = true
    return standIn()
  end
  parents[c] = parent
  if fading ~= 1 and rootOf(c) then
    write(c, "alpha", fading, 1)
  elseif next(layerFade) ~= nil then
    write(c, "alpha", ownLevel(c), 1)
  end
  return c
end

-- A layer that covers root, whatever size root takes.
function draw.span(root)
  local layer = draw.new(ui.Layer, root)
  layer:SetSize(0, 0, 1, 1)
  return layer
end

-- Has every draw.float under root go on front, a draw.span of it.
function draw.setFront(root, front)
  fronts[root] = front
end

-- The layer for what the element on layer draws outside its own box, over every element, built on the first call. Its
-- corner is draw.FLOAT up and left of layer's, and it moves, sizes, hides, fades and goes with layer. It is on the
-- draw.setFront layer of their root, or with none beside layer.
function draw.float(layer)
  local float = floats[layer]
  if float ~= nil then
    return float
  end
  float = draw.new(ui.Layer, fronts[draw.screen(layer)] or parents[layer])
  floats[layer], parents[float] = float, layer
  local fields = writtenFor(layer)
  write(float, "hidden", fields.hidden == true)
  if fields["place.x"] ~= nil then
    local x, y = fields["place.x"] - draw.FLOAT.x, fields["place.y"] - draw.FLOAT.y
    draw.place(float, x, y, fields["place.anchorX"], fields["place.anchorY"])
  elseif fields["SetPos.x"] ~= nil then
    draw.pos(float, fields["SetPos.x"] - draw.FLOAT.x, fields["SetPos.y"] - draw.FLOAT.y)
  end
  if fields["SetSize.w"] ~= nil then
    draw.size(float, fields["SetSize.w"] + 2 * draw.FLOAT.x, fields["SetSize.h"] + 2 * draw.FLOAT.y)
  end
  return float
end

-- Runs build() and returns whether the client took every component it made. One build can run another, whose refusal
-- counts for both.
function draw.whole(build)
  local outer = refused
  refused = false
  build()
  local took = not refused
  refused = refused or outer
  return took
end

-- Whether the root layer still takes n more components, found by building and destroying them. A full pool refuses
-- whichever plugin asks, so this counts what every plugin holds. For a click, never a tick.
function draw.room(root, n)
  local ok, layer = pcall(create, ui.Layer, root)
  if not ok then
    return false
  end
  local built = 1
  while built < n and pcall(create, ui.Rectangle, layer) do
    built = built + 1
  end
  layer:Destroy()
  return built >= n
end

-- Lets draw.hold hide layer, an element's root layer, whose hidden state the element sets through draw.set,
-- and draw.fade fade every component built on it through draw.new. A layer given as steady never fades and is
-- hidden only when draw.hold holds every layer. A layer added during a hold hides at once.
function draw.holdable(layer, isSteady)
  holdable[layer] = writtenFor(layer).hidden == true
  steady[layer] = isSteady or nil
  roots = setmetatable({}, { __mode = "k" })
  draw.set(layer, "hidden", holdable[layer])
end

-- Whether c is layer or sits under it.
local function under(c, layer)
  while c ~= nil do
    if c == layer then
      return true
    end
    c = parents[c]
  end
  return false
end

-- Destroys c, a component that holds no others, with a draw.edgedText label's copies.
function draw.drop(c)
  local edge = edges[c]
  if edge ~= nil then
    for _, copy in ipairs(edge.copies) do
      parents[copy] = nil
      copy:Destroy()
    end
  end
  parents[c] = nil
  c:Destroy()
end

-- Destroys layer, an element's root layer, with everything on it, and drops them from draw.hold and draw.fade.
function draw.destroy(layer)
  local gone = {}
  for c in pairs(parents) do
    if under(c, layer) then
      gone[#gone + 1] = c
    end
  end
  for _, c in ipairs(gone) do
    parents[c] = nil
  end
  holdable[layer], steady[layer] = nil, nil
  roots = setmetatable({}, { __mode = "k" })
  if floats[layer] ~= nil then
    floats[layer]:Destroy()
    floats[layer] = nil
  end
  layer:Destroy()
end

-- Draws every component under layer at level, from 0 to 1, times the alpha its element gave it, apart from
-- draw.fade: for a steady layer with a fade of its own. A level of 1 or nil ends it. Writes nothing when level
-- is unchanged.
function draw.fadeLayer(layer, level)
  if level == 1 then
    level = nil
  end
  if layerFade[layer] == level then
    return
  end
  layerFade[layer] = level
  for c in pairs(parents) do
    if under(c, layer) then
      local alpha = ownAlpha(c)
      write(c, "alpha", alpha * (level or 1), alpha)
    end
  end
end

-- Hides every draw.holdable layer but the steady ones while held is true, and those too while all is true, and
-- gives each back its own hidden state once false. Writes nothing when neither changed.
function draw.hold(held, all)
  all = all == true
  if held == holding and all == holdingAll then
    return
  end
  holding, holdingAll = held, all
  for layer, hidden in pairs(holdable) do
    if steady[layer] then
      write(layer, "hidden", hidden or all or concealed[layer] == true)
    else
      write(layer, "hidden", hidden or held or concealed[layer] == true)
    end
  end
end

-- Hides layer, a draw.holdable one, whatever its element sets while on is true, and gives it back the state
-- draw.hold and its element give it once false.
function draw.conceal(layer, on)
  concealed[layer] = on or nil
  local held = steady[layer] and holdingAll or not steady[layer] and holding
  write(layer, "hidden", holdable[layer] == true or held or on == true)
end

-- Draws every component under a draw.holdable layer at level, from 0 to 1, times the alpha its element gave
-- it, and at that alpha again once level is 1. A layer's alpha does not fade its children, so each component
-- takes its own. Writes nothing when level is unchanged.
function draw.fade(level)
  if level == fading then
    return
  end
  fading = level
  for c in pairs(parents) do
    if rootOf(c) then
      local alpha = ownAlpha(c)
      write(c, "alpha", alpha * level, alpha)
    end
  end
end

-- Remembers that a component property holds value with no draw.set, as a text field's does once the player types in it.
-- Returns whether it held another.
function draw.observe(obj, field, value)
  local fields = writtenFor(obj)
  local changed = fields[field] ~= value
  fields[field] = value
  return changed
end

-- SetPos for components moved on every redraw; skips the call when the position is unchanged.
function draw.pos(obj, x, y)
  local fields = writtenFor(obj)
  if fields["SetPos.x"] == x and fields["SetPos.y"] == y then
    return
  end
  obj:SetPos(x, y)
  fields["SetPos.x"], fields["SetPos.y"] = x, y
  local edge = edgeOn(obj)
  if edge then
    for i, copy in ipairs(edge.copies) do
      draw.pos(copy, x + EDGE_OFFSETS[i][1], y + EDGE_OFFSETS[i][2])
    end
  end
  if floats[obj] ~= nil then
    draw.pos(floats[obj], x - draw.FLOAT.x, y - draw.FLOAT.y)
  end
end

-- SetPos with anchors as fractions of the parent, with the same unchanged-value skip as draw.pos.
function draw.place(obj, x, y, anchorX, anchorY)
  local fields = writtenFor(obj)
  if
    fields["place.x"] == x
    and fields["place.y"] == y
    and fields["place.anchorX"] == anchorX
    and fields["place.anchorY"] == anchorY
  then
    return
  end
  obj:SetPos(x, y, anchorX, anchorY)
  fields["place.x"], fields["place.y"], fields["place.anchorX"], fields["place.anchorY"] = x, y, anchorX, anchorY
  if floats[obj] ~= nil then
    draw.place(floats[obj], x - draw.FLOAT.x, y - draw.FLOAT.y, anchorX, anchorY)
  end
end

-- SetWidth with the same unchanged-value skip as draw.pos.
function draw.width(obj, width)
  local fields = writtenFor(obj)
  if fields.SetWidth == width then
    return
  end
  obj:SetWidth(width)
  fields.SetWidth, fields["SetSize.w"] = width, width
end

-- SetSize with the same unchanged-value skip as draw.pos. A draw.edgedText label's edge copies follow it.
function draw.size(obj, width, height)
  local fields = writtenFor(obj)
  if fields["SetSize.w"] == width and fields["SetSize.h"] == height then
    return
  end
  obj:SetSize(width, height)
  fields["SetSize.w"], fields["SetSize.h"], fields.SetWidth = width, height, width
  local edge = edgeOn(obj)
  if edge then
    for _, copy in ipairs(edge.copies) do
      draw.size(copy, width, height)
    end
  end
  if floats[obj] ~= nil then
    draw.size(floats[obj], width + 2 * draw.FLOAT.x, height + 2 * draw.FLOAT.y)
  end
end

-- Gives c the game stylesheet named sheet, when the client has it, and returns c.
function draw.styled(c, sheet)
  local sheetID = id.StyleSheet[sheet]
  if sheetID ~= nil then
    draw.set(c, "stylesheetID", sheetID)
  end
  return c
end

function draw.rect(parent, rgb, x, y, width, height)
  local r = draw.new(ui.Rectangle, parent)
  draw.set(r, "fill", true)
  draw.set(r, "rgb", rgb)
  draw.pos(r, x, y)
  draw.size(r, width, height)
  return r
end

-- A white, shadowed label in font, aligned horizontal and centred vertically.
function draw.text(parent, font, horizontal, x, y, width, height)
  local t = draw.new(ui.Text, parent)
  draw.set(t, "font", font)
  draw.set(t, "rgb", draw.COLOURS.text)
  draw.set(t, "isShadowed", true)
  t:AlignTo(horizontal, ui.AlignMode.CENTRE)
  writtenFor(t).align = horizontal
  draw.pos(t, x, y)
  draw.size(t, width, height)
  return t
end

-- Aligns a draw.text label's text across its box to horizontal, a ui.AlignMode, centred down it, unless it is
-- already. A draw.edgedText label's edge copies take it too.
function draw.align(label, horizontal)
  local fields = writtenFor(label)
  if fields.align == horizontal then
    return
  end
  fields.align = horizontal
  label:AlignTo(horizontal, ui.AlignMode.CENTRE)
  for _, copy in ipairs(edges[label] and edges[label].copies or {}) do
    draw.align(copy, horizontal)
  end
end

-- The ui.AlignMode of each labels.place column: left, centre and right.
draw.COLUMNS = { [0] = ui.AlignMode.TOPLEFT, ui.AlignMode.CENTRE, ui.AlignMode.BOTTOMRIGHT }

-- Canvas text configs by font and colour, each built once: centred in its box and unshadowed.
local textConfigs = {}

local function plainConfig(font, rgb)
  local key = tostring(font) .. ":" .. rgb
  local config = textConfigs[key]
  if config == nil then
    config = draw.textConfig(font, ui.AlignMode.CENTRE, rgb)
    config.isShadowed = false
    textConfigs[key] = config
  end
  return config
end

-- Adds text centred in the w by h box at x, y on canvas, in font and rgb over four copies in edgeRgb offset 1px
-- diagonally, the outline draw.edgedText draws with five components.
function draw.addEdgedText(canvas, x, y, w, h, text, font, rgb, edgeRgb)
  local edge = plainConfig(font, edgeRgb)
  for _, offset in ipairs(EDGE_OFFSETS) do
    canvas:AddText(x + offset[1], y + offset[2], w, h, text, edge)
  end
  canvas:AddText(x, y, w, h, text, plainConfig(font, rgb))
end

-- A draw.text label with four hidden copies under it, offset 1px diagonally, that draw.setEdge shows as an
-- outline. Built before the label so they draw beneath it.
function draw.edgedText(parent, font, horizontal, x, y, width, height)
  local copies = {}
  for i, offset in ipairs(EDGE_OFFSETS) do
    copies[i] = draw.text(parent, font, horizontal, x + offset[1], y + offset[2], width, height)
    draw.set(copies[i], "hidden", true)
  end
  local t = draw.text(parent, font, horizontal, x, y, width, height)
  edges[t] = { copies = copies, on = false }
  return t
end

-- Whether label came from draw.edgedText, and so can show an outline in any font.
function draw.takesEdge(label)
  return edges[label] ~= nil
end

-- Shows a draw.edgedText label's outline in rgb, or hides it when rgb is nil. Once on, the copies take every
-- change to the label's content, font, visibility, alpha, shadow, position and size. A draw.text label takes none.
function draw.setEdge(label, rgb)
  local edge = edges[label]
  if edge == nil or edge.rgb == rgb and edge.on == (rgb ~= nil) then
    return
  end
  edge.on = rgb ~= nil
  edge.rgb = rgb
  if rgb == nil then
    draw.hideAll(edge.copies, true)
    return
  end
  local fields = writtenFor(label)
  for i, copy in ipairs(edge.copies) do
    draw.set(copy, "rgb", rgb)
    for field in pairs(MIRRORED) do
      -- The label's alpha as its element set it, which draw.set scales again for the copy.
      local value = fields[field]
      if field == "alpha" then
        value = alphas[label] and ownAlpha(label)
      end
      if value ~= nil then
        draw.set(copy, field, value)
      end
    end
    draw.set(copy, "hidden", fields.hidden == true)
    draw.pos(copy, fields["SetPos.x"] + EDGE_OFFSETS[i][1], fields["SetPos.y"] + EDGE_OFFSETS[i][2])
    draw.size(copy, fields["SetSize.w"], fields["SetSize.h"])
  end
end

-- draw.text in the options window's parchment.
function draw.windowText(parent, font, horizontal, x, y, width, height)
  local t = draw.text(parent, font, horizontal, x, y, width, height)
  draw.set(t, "rgb", draw.WINDOW.text)
  return t
end

-- Draws a tick 12 by 10 on canvas in rgb.
function draw.tick(canvas, rgb)
  pcall(canvas.AddLine, canvas, 1, 5, 4, 8, 2, draw.opaque(rgb))
  pcall(canvas.AddLine, canvas, 4, 8, 10, 1, 2, draw.opaque(rgb))
end

-- The opacity of an icon with a draw.padlock.
draw.LOCKED_ALPHA = 0.45

-- A white padlock with a black edge, which marks an ability the player has not unlocked, on parent in the bottom right
-- corner of the icon size px wide at x, y. Returns its canvas, and its offset from the icon's corner.
function draw.padlock(parent, x, y, size)
  local w = (size + 2) // 6 * 2 + 1
  local inner = w - 2
  local thick, inset, bar, body = 2, inner // 5, inner * 4 // 9, inner * 6 // 9
  local h = bar + body + 2
  local offset, down = size - w - 1, size - h - 1
  local canvas = draw.new(ui.Canvas, parent)
  draw.pos(canvas, x + offset, y + down)
  draw.size(canvas, w, h)
  -- The shackle's top and sides, then the body, each as { x, y, w, h } inside the edge.
  local parts = {
    { inset, 0, inner - 2 * inset, thick },
    { inset, 0, thick, bar },
    { inner - inset - thick, 0, thick, bar },
    { 0, bar, inner, body },
  }
  for _, part in ipairs(parts) do
    canvas:AddRectangle(part[1], part[2], part[3] + 2, part[4] + 2, draw.opaque(draw.COLOURS.border))
  end
  for _, part in ipairs(parts) do
    canvas:AddRectangle(part[1] + 1, part[2] + 1, part[3], part[4], draw.opaque(draw.COLOURS.text))
  end
  local keyW, keyH = inner // 12 * 2 + 1, body // 2
  canvas:AddRectangle(
    1 + (inner - keyW) // 2,
    1 + bar + (body - keyH) // 2,
    keyW,
    keyH,
    draw.opaque(draw.COLOURS.border)
  )
  return canvas, offset, down
end

-- Makes c take clicks and stop them, like a button: plain components start enabled = false and
-- clickthrough = true, so a click reaches everything beneath and the game world. Each clickable thing has
-- one hit area at the bottom; components drawn over it keep the defaults and pass clicks down to it.
function draw.hitArea(c)
  draw.set(c, "enabled", true)
  draw.set(c, "clickthrough", false)
  return c
end

function draw.on(c, hook, fn)
  c:Subscribe(ui.Hook[hook], fn)
end

-- Mouse reports physical pixels, a multiple of UI units on a high-DPI display. pressAt sets the multiple
-- from a press at local x on c, and cursor returns the mouse in UI units, or nil when there is none.
local scale = 1

function draw.pressAt(c, x)
  local g = c.xyGlobal
  local mx = Mouse.GetX()
  scale = g ~= nil and mx ~= nil and g.x + x > 0 and mx / (g.x + x) or 1
end

function draw.cursor()
  local mx = Mouse.GetX()
  local my = Mouse.GetY()
  if mx == nil or my == nil then
    return nil
  end
  return mx / scale, my / scale
end

function draw.hideAll(components, hidden)
  for _, c in ipairs(components) do
    draw.set(c, "hidden", hidden)
  end
end

-- Components that move together, each at a fixed offset from the group's top-left. add(c, dx, dy) returns
-- c; place(x, y) moves them all and keeps x and y on the group; set(field, value) writes it on each.
function draw.group()
  local members = {}
  local group = {}

  function group.add(c, dx, dy)
    members[#members + 1] = { c = c, dx = dx, dy = dy }
    return c
  end

  function group.place(x, y)
    group.x = x
    group.y = y
    for _, m in ipairs(members) do
      draw.pos(m.c, x + m.dx, y + m.dy)
    end
  end

  function group.set(field, value)
    for _, m in ipairs(members) do
      draw.set(m.c, field, value)
    end
  end

  return group
end

-- Shows icon on the ui.Sprite c: a sprite id, or minus an item id for an icon the client draws from an item.
-- Skips an unchanged icon.
function draw.icon(c, icon)
  local fields = writtenFor(c)
  local last = fields.icon
  if last == icon then
    return
  end
  if icon < 0 then
    c:SetAssociatedObject(-icon)
  else
    if last ~= nil and last < 0 then
      c:SetAssociatedObject(-1)
    end
    c.sprite = icon
  end
  fields.icon = icon
end

-- Shows a src/track/cooldowns tile's icon on sprite, or its initials on label when it has no icon.
function draw.iconOrInitials(sprite, label, tile)
  draw.set(sprite, "hidden", tile.icon == nil)
  if tile.icon ~= nil then
    draw.icon(sprite, tile.icon)
  end
  draw.set(label, "hidden", tile.icon ~= nil)
  draw.set(label, "content", tile.initials)
end

-- Whether these values differ from those last given for owner, a component or the table of an icon's or a cell's parts.
-- What paints or measures from them returns at once for false, so a redraw with nothing changed does neither.
function draw.stale(owner, ...)
  local held, stale = writtenFor(owner), false
  for i = 1, select("#", ...) do
    local value = select(i, ...)
    if held[i] ~= value then
      held[i], stale = value, true
    end
  end
  return stale
end

-- Four thin rects forming a box outline; returns them for moving and hiding.
function draw.outline(parent, rgb, thickness)
  return {
    draw.rect(parent, rgb, 0, 0, 0, 0),
    draw.rect(parent, rgb, 0, 0, 0, 0),
    draw.rect(parent, rgb, 0, 0, 0, 0),
    draw.rect(parent, rgb, 0, 0, 0, 0),
    thickness = thickness,
  }
end

-- Places an outline around the box at x, y sized w by h, its thickness drawn outside.
function draw.placeOutline(box, x, y, w, h)
  local t = box.thickness
  draw.pos(box[1], x - t, y - t)
  draw.size(box[1], w + 2 * t, t)
  draw.pos(box[2], x - t, y + h)
  draw.size(box[2], w + 2 * t, t)
  draw.pos(box[3], x - t, y)
  draw.size(box[3], t, h)
  draw.pos(box[4], x + w, y)
  draw.size(box[4], t, h)
end

local DASH = 6
local DASH_GAP = 4

-- Redraws canvas as a w by h box outline of dashes thickness wide, inside its edges. rgba is 0xRRGGBBAA.
function draw.dashedBox(canvas, w, h, thickness, rgba)
  canvas:Clear()
  draw.dashedBoxAt(canvas, 0, 0, w, h, thickness, rgba)
end

-- Adds a dashed box at x, y to canvas without clearing it, so one canvas can hold several.
function draw.dashedBoxAt(canvas, x0, y0, w, h, thickness, rgba)
  for x = 0, w - 1, DASH + DASH_GAP do
    local length = math.min(DASH, w - x)
    canvas:AddRectangle(x0 + x, y0, length, thickness, rgba)
    canvas:AddRectangle(x0 + x, y0 + h - thickness, length, thickness, rgba)
  end
  for y = 0, h - 1, DASH + DASH_GAP do
    local length = math.min(DASH, h - y)
    canvas:AddRectangle(x0, y0 + y, thickness, length, rgba)
    canvas:AddRectangle(x0 + w - thickness, y0 + y, thickness, length, rgba)
  end
end

-- Adds rgb to canvas in the w by h box at x, y as a page shows a colour, over draw.checks while it is see-through.
function draw.addSwatch(canvas, x, y, w, h, rgb)
  if colour.opacity(rgb) < 100 then
    draw.checks(canvas, x, y, w, h)
  end
  canvas:AddRectangle(x, y, w, h, draw.rgba(rgb))
end

-- Gradient ends as fractions toward white and black.
local LIGHTEN = 0.15
local DARKEN = 0.35

-- Canvas colours are 0xRRGGBBAA. draw.opaque gives rgb as one, and draw.rgba a colour the player picks, at its opacity.
function draw.opaque(rgb)
  return colour.plain(rgb) << 8 | 0xFF
end
function draw.rgba(rgb)
  return colour.plain(rgb) << 8 | math.floor(colour.opacity(rgb) * 2.55 + 0.5)
end

-- The side of a draw.checks square, and the two greys.
local CHECK = 5
local CHECKS = { draw.opaque(0x5a5a5a), draw.opaque(0xb4b4b4) }

-- Adds grey squares to canvas in the w by h box at x, y, for a see-through colour to show over.
function draw.checks(canvas, x, y, w, h)
  canvas:AddRectangle(x, y, w, h, CHECKS[1])
  for row = 0, (h - 1) // CHECK do
    for column = row % 2, (w - 1) // CHECK, 2 do
      local dx, dy = column * CHECK, row * CHECK
      canvas:AddRectangle(x + dx, y + dy, math.min(CHECK, w - dx), math.min(CHECK, h - dy), CHECKS[2])
    end
  end
end

-- Adds stops, as src/settings/style healthLook gives them, to canvas as a strip w by h at x, y that runs from no health
-- at its left to full at its right.
function draw.addBlend(canvas, x, y, w, h, stops)
  local right, rgb = w, stops[1].rgb
  for _, stop in ipairs(stops) do
    local left = w * stop.at // 100
    if left < right then
      canvas:AddGradientH(x + left, y, right - left, h, draw.rgba(stop.rgb), draw.rgba(rgb))
    end
    right, rgb = left, stop.rgb
  end
  if right > 0 then
    canvas:AddRectangle(x, y, right, h, draw.rgba(rgb))
  end
end

-- A text config for a canvas's AddText: font, a ui.AlignMode across, centred down, in rgb with a shadow.
function draw.textConfig(font, horizontal, rgb)
  local config = ui.TextDataConfig.new()
  config.font = font
  config.alignHorizontal = horizontal
  config.alignVertical = ui.AlignMode.CENTRE
  config.rgba = draw.rgba(rgb)
  config.isShadowed = true
  return config
end

-- Seconds a bar takes to ease to a new fill, under the 0.6 s between server ticks so each ends before the next.
draw.EASE = 0.4

-- A bar fill over its track, flat or with a savedappearance.TEXTURES gradient, its components in parts. The gradient
-- is drawn once per texture on a canvas, and a track-coloured cover hides the empty part, so a fill change moves one
-- rect. A see-through track covers nothing, so the gradient is drawn again as far as each new fill.
function draw.bar(parent, rgb, trackRgb, x, y, width, height)
  local solid = draw.rect(parent, rgb, x, y, width, height)
  local canvas = draw.new(ui.Canvas, parent)
  draw.pos(canvas, x, y)
  draw.size(canvas, width, height)
  local cover = draw.rect(parent, trackRgb, x, y, width, height)
  local texture = "flat"
  -- Whether the fill starts at the right end, so the bar empties from the left.
  local reversed = false
  -- The fill drawn, the one it eases from and to, and the seconds left until it gets there.
  local fill = nil
  local from, goal = nil, nil
  local left = 0
  -- The width the gradient is drawn to, nil until it is and once it needs another.
  local painted = nil

  -- Draws the first w pixels of the gradient for the texture and colour, unless they are drawn.
  local function paint(w)
    if w == painted then
      return
    end
    painted = w
    canvas:Clear()
    if w <= 0 then
      return
    end
    local light, dark = style.mix(rgb, 0xffffff, LIGHTEN), style.mix(rgb, 0x000000, DARKEN)
    if texture == "vertical" then
      canvas:AddGradientV(0, 0, w, height, draw.rgba(light), draw.rgba(dark))
    else
      local start, stop = draw.rgba(dark), draw.rgba(style.mix(dark, light, w / width))
      canvas:AddGradientH(0, 0, w, height, reversed and stop or start, reversed and start or stop)
    end
  end

  local function redraw()
    local gradient = texture ~= "flat"
    local covers = colour.opacity(trackRgb) == 100
    local filled = fill and math.floor(width * fill)
    draw.set(solid, "hidden", gradient or fill == nil)
    draw.set(canvas, "hidden", not gradient or fill == nil)
    draw.set(cover, "hidden", not gradient or fill == nil or filled == width or not covers)
    if fill == nil then
      return
    end
    local fillX = reversed and x + width - filled or x
    if gradient then
      paint(covers and width or filled)
      draw.pos(canvas, covers and x or fillX, y)
      draw.pos(cover, reversed and x or x + filled, y)
      draw.width(cover, width - filled)
    else
      draw.pos(solid, fillX, y)
      draw.width(solid, filled)
    end
  end

  local bar = { parts = { solid, canvas, cover } }

  -- Shows a fill from 0 to 1, or hides the bar for nil.
  function bar.setFill(value)
    fill, goal, left = value, value, 0
    redraw()
  end

  -- Moves to a fill over EASE seconds, fast then slowing, or at once from or to nil.
  function bar.easeTo(value)
    if fill == nil or value == nil then
      bar.setFill(value)
    elseif value ~= goal then
      from, goal, left = fill, value, draw.EASE
    end
  end

  -- Moves easeTo on by seconds and returns the fill now drawn, or nil, doing nothing, while the bar is still.
  function bar.step(seconds)
    if left <= 0 then
      return nil
    end
    -- Under a millisecond is rounding left over from the steps.
    left = left - seconds > 0.001 and left - seconds or 0
    local rest = left / draw.EASE
    fill = goal + (from - goal) * rest * rest
    redraw()
    return fill
  end

  -- Shows the fill with its gradient drawn again.
  local function repaint()
    painted = nil
    redraw()
  end

  function bar.setTexture(value)
    if value == texture then
      return
    end
    texture = value
    repaint()
  end

  -- Whether the fill starts at the right end, false until set.
  function bar.setReversed(value)
    if value ~= reversed then
      reversed = value
      repaint()
    end
  end

  function bar.setColour(value)
    if value == rgb then
      return
    end
    rgb = value
    draw.set(solid, "rgb", rgb)
    repaint()
  end

  -- Colours the empty part, where the track behind the bar shows it in the same colour.
  function bar.setTrack(value)
    trackRgb = value
    draw.set(cover, "rgb", value)
    redraw()
  end

  -- Moves and resizes the bar, repainting the gradient at a new size.
  function bar.setBox(newX, newY, w, h)
    if newX == x and newY == y and w == width and h == height then
      return
    end
    local resized = w ~= width or h ~= height
    x = newX
    y = newY
    width = w
    height = h
    for _, part in ipairs(bar.parts) do
      draw.pos(part, x, y)
      draw.size(part, w, h)
    end
    if resized then
      repaint()
    else
      redraw()
    end
  end

  return bar
end

return draw
