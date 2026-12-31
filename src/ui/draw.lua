-- Drawing primitives shared by the HUD elements, the options window and edit mode: fonts, colours, and
-- component builders and writers that skip unchanged values and log a refused property write once instead of
-- erroring. src/ui/controls builds the window's buttons and fields on them.
local colour = require("src/lib/colour")
local id = require("src/data/gameids")
local scaling = require("src/ui/scaling")
local style = require("src/settings/style")
local windowpalette = require("src/settings/windowpalette")

local draw = {}

-- Closest client fonts to 13px values, 10px labels and seconds sized to each tile.
-- row is the letters of body a size smaller, which fit a setting's name beside its control.
draw.FONTS = {
  body = id.Font.MUSEO_SANS_13PT_BOLD,
  row = id.Font.NOTOSANS_SEMIBOLD_13,
  small = id.Font.NOTOSANS_BOLD_10,
  seconds = id.Font.MUSEO_SANS_17PT_BOLD,
  smallSeconds = id.Font.MUSEO_SANS_15PT_BOLD,
  -- The game's ability tooltip's, for its name and time, and for the rest of it.
  tipName = id.Font.NOTOSANS_14,
  tipText = id.Font.NOTOSANS_12,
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
  tipName = 0xf0be79,
  tipText = 0xe3d7cf,
  highlight = 0xffffff,
  -- The damage meter's and the minimap button's face and gold.
  hudPanel = 0x111417,
  gold = 0xffd24a,
  -- Edit mode palette: warm near-black panels and a teal accent.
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

-- The names of the colours RuneUI's own windows draw in, those of src/settings/windowpalette. One goes wherever these
-- functions take an rgb, and a component given one follows it through draw.recolour. A name draw.COLOURS has too is the
-- same role.
draw.WINDOW = {}
for name in pairs(windowpalette.PLAIN) do
  draw.WINDOW[name] = name
end
-- The colour each name stands for now, the name each component was last given as its rgb, and what draw.onRecolour runs
-- for each canvas.
local worn = windowpalette.PLAIN
local named = setmetatable({}, { __mode = "k" })
local repaints = setmetatable({}, { __mode = "k" })
-- What draw.onResize runs for each component.
local fits = setmetatable({}, { __mode = "k" })

local warned = {}
-- Last value written per component and field, so per-tick redraws only touch what changed.
local written = setmetatable({}, { __mode = "k" })
-- Each draw.edgedText label's edge: { copies, on, rgb }.
local edges = setmetatable({}, { __mode = "k" })
-- The font each label was last given, before its scale picks the size of it that draws.
local fonts = setmetatable({}, { __mode = "k" })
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
-- The same for draw.behind.
local behinds = setmetatable({}, { __mode = "k" })
local backs = setmetatable({}, { __mode = "k" })
-- The layers each component given to draw.showWith shows with, what runs as one of those hides or shows, and for each
-- such layer those components.
local shownWith = setmetatable({}, { __mode = "k" })
local refits = setmetatable({}, { __mode = "k" })
local showing = setmetatable({}, { __mode = "k" })
-- How far a float reaches past each side of its layer: room for the widest and tallest label outside an icon.
draw.FLOAT = { x = 450, y = 90 }

local function assign(obj, field, value)
  obj[field] = value
end

-- The HUD elements' root layers, given to draw.hudLayer, each with the hidden state its element last set, and which of
-- them are steady. draw.hideHud hides the others while hudHidden, and the steady ones only while allHidden.
local hudLayers = setmetatable({}, { __mode = "k" })
local steady = setmetatable({}, { __mode = "k" })
local hudHidden = false
local allHidden = false
-- draw.conceal layers, hidden whatever their element sets.
local concealed = setmetatable({}, { __mode = "k" })
-- Each component built through draw.new and its parent, for draw.recolour, draw.fade, draw.scale and draw.forget to
-- find. This holds each until it is destroyed, since Lua would collect one that no other code holds, such as a
-- background, while the client still draws it. Each component's root, the HUD layer it sits under or false, is cached
-- until the next draw.hudLayer.
local parents = {}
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

-- count pixels in c's units, for what is as wide at every scale, such as a border. See src/ui/scaling.
draw.px = scaling.px
-- c's scale, 1 being 100%.
draw.scaleOf = scaling.of
-- snap(c, x, y, w, h) puts a box in c on whole pixels, trim(c, units) cuts a length to them, and pixels(c, units)
-- counts them.
draw.snap = scaling.snap
draw.trim = scaling.trim
draw.pixels = scaling.whole
-- The font c draws text of font in, both the client's ids.
draw.fontOn = scaling.font

-- The width and height of the game window in c's units, each nil when it does not read.
function draw.window(c)
  local screen = draw.screen(c)
  local w, h = tonumber(screen.width), tonumber(screen.height)
  return w and draw.px(c, w), h and draw.px(c, h)
end

-- The HUD layer obj sits under, or false when it sits under none or under a steady one.
local function rootOf(obj)
  local root = roots[obj]
  if root == nil then
    root = false
    local c = obj
    while c ~= nil do
      if hudLayers[c] ~= nil then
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

local write

-- Hides c, given to draw.showWith, while every layer it shows with is hidden, and runs its refit.
local function follow(c)
  local hidden = true
  for _, layer in ipairs(shownWith[c]) do
    hidden = hidden and writtenFor(layer).hidden == true
  end
  write(c, "hidden", hidden)
  if refits[c] ~= nil then
    refits[c]()
  end
end

-- Writes value unless obj already holds it. A draw.edgedText label's edge copies take raw, the value as the
-- element set it, through draw.set.
function write(obj, field, value, raw)
  local fields = writtenFor(obj)
  if fields[field] == value then
    return
  end
  -- Kept first, as the client can report the write to a hook, such as a text field's, before it returns.
  local last = fields[field]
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
    if field == "hidden" and showing[obj] ~= nil then
      for c in pairs(showing[obj]) do
        follow(c)
      end
    end
  else
    fields[field] = last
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
-- draw.WINDOW name, or a see-through src/lib/colour, which scales the component's alpha. A draw.edgedText label's edge
-- copies take the same write while its edge is on. A HUD layer stays hidden while draw.hideHud hides it, and then takes
-- the hidden state set meanwhile. A component under one takes its alpha scaled by the draw.fade level. Runs on every
-- redraw, so it passes assign to pcall rather than building a closure per write.
function draw.set(obj, field, value)
  local raw = value
  if field == "font" then
    fonts[obj] = value
    value = scaling.font(obj, value)
  elseif field == "hidden" and hudLayers[obj] ~= nil then
    hudLayers[obj] = value
    if steady[obj] then
      value = value or allHidden
    else
      value = value or hudHidden
    end
    value = value or concealed[obj] == true
  elseif field == "rgb" then
    local rgb = worn[value]
    if rgb ~= nil or named[obj] ~= nil then
      named[obj] = rgb and value
      value = rgb or value
    end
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

-- Runs repaint() each time draw.recolour changes the colours, until canvas is destroyed. For one painted in draw.WINDOW
-- colours, which keeps those it was painted in. repaint only paints, and builds no component.
function draw.onRecolour(canvas, repaint)
  repaints[canvas] = repaint
end

-- Has the draw.WINDOW names stand for colours, a src/settings/windowpalette one, and draws all that is in them again
-- where it is. Writes nothing when none changed.
function draw.recolour(colours)
  local changed = false
  for name, rgb in pairs(colours) do
    changed = changed or worn[name] ~= rgb
  end
  if not changed then
    return
  end
  worn = colours
  for c, name in pairs(named) do
    draw.set(c, "rgb", name)
  end
  for _, repaint in pairs(repaints) do
    repaint()
  end
end

-- Runs fit() each time the game window has another size, which draw.resized says, until c is destroyed.
function draw.onResize(c, fit)
  fits[c] = fit
end
function draw.resized()
  for _, fit in pairs(fits) do
    fit()
  end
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
  scaling.inherit(c, parent, kind == ui.Layer or kind == ui.Canvas)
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

-- Has c, a component, show while any of layers does, a list that may be empty, in place of those it was given last.
-- refit, or nil, runs now and each time one of them hides or shows, for c to be drawn by those draw.shows is true for.
function draw.showWith(c, layers, refit)
  for _, layer in ipairs(shownWith[c] or {}) do
    showing[layer][c] = nil
  end
  shownWith[c], refits[c] = layers, refit
  for _, layer in ipairs(layers) do
    showing[layer] = showing[layer] or {}
    showing[layer][c] = true
  end
  follow(c)
end

-- Whether layer's element has it show, as it still does while draw.hideHud hides it.
function draw.shows(layer)
  local hidden = hudLayers[layer]
  if hidden == nil then
    hidden = writtenFor(layer).hidden
  end
  return not (hidden or concealed[layer])
end

-- Has every draw.behind under root go on back, a draw.span of it built before what it is behind.
function draw.setBack(root, back)
  backs[root] = back
end

-- A layer for what is drawn behind the element on layer and past its box, built on the first call. It fades and goes
-- with layer, on the draw.setBack layer of the nearest component over it that has one, or with none beside layer. Its
-- place, its size and when it shows are the caller's.
function draw.behind(layer)
  if behinds[layer] == nil then
    local root = parents[layer]
    while parents[root] ~= nil and backs[root] == nil do
      root = parents[root]
    end
    local behind = draw.new(ui.Layer, backs[root] or parents[layer])
    behinds[layer], parents[behind] = behind, layer
    scaling.inherit(behind, layer, true)
  end
  return behinds[layer]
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
  scaling.inherit(float, layer, true)
  local fields = writtenFor(layer)
  draw.showWith(float, { layer })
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

-- Lets draw.hideHud hide layer, an element's root layer, whose hidden state the element sets through draw.set,
-- and draw.fade fade every component built on it through draw.new. A layer given as steady never fades and hides only
-- when every layer does. One added while the HUD is hidden hides at once.
function draw.hudLayer(layer, isSteady)
  hudLayers[layer] = writtenFor(layer).hidden == true
  steady[layer] = isSteady or nil
  roots = setmetatable({}, { __mode = "k" })
  draw.set(layer, "hidden", hudLayers[layer])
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

-- What draw.on runs for each component, a list of { hook, fn }.
local hooked = {}

-- Lets go of c, and has its hooks run nothing more. The client keeps the callbacks of a destroyed component, so what
-- they run is let go here, with all that holds. They stay subscribed, since an Unsubscribe inside c's own callback can
-- close the game.
local function release(c)
  parents[c], named[c], repaints[c], fits[c] = nil, nil, nil, nil
  for _, run in ipairs(hooked[c] or {}) do
    run.hook, run.fn = nil, nil
  end
  hooked[c] = nil
end

-- Destroys c, a component that holds no others, with a draw.edgedText label's copies.
function draw.drop(c)
  local edge = edges[c]
  if edge ~= nil then
    for _, copy in ipairs(edge.copies) do
      release(copy)
      copy:Destroy()
    end
  end
  release(c)
  c:Destroy()
end

-- Forgets everything built on layer, one that the game destroys itself, and what it all runs.
function draw.forget(layer)
  local gone = {}
  for c in pairs(parents) do
    if under(c, layer) then
      gone[#gone + 1] = c
    end
  end
  for _, c in ipairs(gone) do
    release(c)
  end
end

-- Destroys layer, or any component, with everything on it, and drops them from draw.hideHud and draw.fade.
function draw.destroy(layer)
  draw.forget(layer)
  hudLayers[layer], steady[layer] = nil, nil
  roots = setmetatable({}, { __mode = "k" })
  for _, beside in ipairs({ floats, behinds }) do
    local other = beside[layer]
    if other ~= nil then
      for _, with in ipairs(shownWith[other] or {}) do
        showing[with][other] = nil
      end
      other:Destroy()
      beside[layer] = nil
    end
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

-- Hides every HUD layer but the steady ones while hides is true, and those too while all is true, and gives each back
-- its own hidden state once false. Writes nothing when neither changed.
function draw.hideHud(hides, all)
  all = all == true
  if hides == hudHidden and all == allHidden then
    return
  end
  hudHidden, allHidden = hides, all
  for layer, hidden in pairs(hudLayers) do
    if steady[layer] then
      write(layer, "hidden", hidden or all or concealed[layer] == true)
    else
      write(layer, "hidden", hidden or hides or concealed[layer] == true)
    end
  end
end

-- Hides layer, a HUD layer, whatever its element sets while on is true, and gives it back the state draw.hideHud and
-- its element give it once false.
function draw.conceal(layer, on)
  concealed[layer] = on or nil
  local hides = steady[layer] and allHidden or not steady[layer] and hudHidden
  write(layer, "hidden", hudLayers[layer] == true or hides or on == true)
end

-- Draws every component under a HUD layer at level, from 0 to 1, times the alpha its element gave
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

-- Gives obj the size it was last given, in the pixels it takes where obj is.
local function resize(obj, fields)
  local x, y = fields["SetPos.x"] or 0, fields["SetPos.y"] or 0
  local w, h = scaling.size(obj, x, y, fields["SetSize.w"], fields["SetSize.h"])
  if w ~= fields.pixelsW or h ~= fields.pixelsH then
    obj:SetSize(w, h)
    fields.pixelsW, fields.pixelsH = w, h
  end
end

-- Puts the edge copies of label a pixel off it, diagonally.
local function placeCopies(label, edge, x, y)
  for i, copy in ipairs(edge.copies) do
    draw.pos(copy, x + draw.px(label, EDGE_OFFSETS[i][1]), y + draw.px(label, EDGE_OFFSETS[i][2]))
  end
end

-- Puts what obj was last given on the screen again, at the scale obj has now.
local function redo(obj)
  local fields = writtenFor(obj)
  local x, y = fields["SetPos.x"], fields["SetPos.y"]
  if x ~= nil then
    obj:SetPos(scaling.whole(obj, x), scaling.whole(obj, y))
  elseif fields["place.x"] ~= nil then
    local left, top = scaling.whole(obj, fields["place.x"]), scaling.whole(obj, fields["place.y"])
    obj:SetPos(left, top, fields["place.anchorX"], fields["place.anchorY"])
  end
  if fields["SetSize.w"] ~= nil then
    resize(obj, fields)
  end
  if fonts[obj] ~= nil then
    write(obj, "font", scaling.font(obj, fonts[obj]), fonts[obj])
  end
  local edge = edgeOn(obj)
  if edge then
    placeCopies(obj, edge, x, y)
  end
end

-- The layers draw.scale gave a scale.
local scaled = setmetatable({}, { __mode = "k" })

-- Draws layer and all it holds, now and later, at scale, 1 being 100%, but for a layer on it given a scale of its own.
-- What is measured in draw.px and what is painted on a canvas has to be drawn again after, as draw.stale then says.
function draw.scale(layer, scale)
  scaled[layer] = true
  if scaling.of(layer) == scale then
    return
  end
  local held = { layer }
  for c in pairs(parents) do
    local from = c
    while from ~= nil and not scaled[from] do
      from = parents[from]
    end
    if from == layer and c ~= layer then
      held[#held + 1] = c
    end
  end
  for _, c in ipairs(held) do
    scaling.set(c, scale)
  end
  for _, c in ipairs(held) do
    -- One already destroyed raises.
    pcall(redo, c)
  end
end

-- SetPos for components moved on every redraw; skips the call when the position is unchanged.
function draw.pos(obj, x, y)
  local fields = writtenFor(obj)
  if fields["SetPos.x"] == x and fields["SetPos.y"] == y then
    return
  end
  obj:SetPos(scaling.whole(obj, x), scaling.whole(obj, y))
  fields["SetPos.x"], fields["SetPos.y"], fields["place.x"] = x, y, nil
  if fields["SetSize.w"] ~= nil then
    -- A box in pixels can be one longer in one place than in another.
    resize(obj, fields)
  end
  local edge = edgeOn(obj)
  if edge then
    placeCopies(obj, edge, x, y)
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
  obj:SetPos(scaling.whole(obj, x), scaling.whole(obj, y), anchorX, anchorY)
  fields["place.x"], fields["place.y"], fields["place.anchorX"], fields["place.anchorY"] = x, y, anchorX, anchorY
  fields["SetPos.x"] = nil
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
  fields.SetWidth, fields["SetSize.w"] = width, width
  if scaling.of(obj) == 1 then
    obj:SetWidth(width)
    fields.pixelsW = width
  else
    resize(obj, fields)
  end
end

-- SetSize with the same unchanged-value skip as draw.pos. A draw.edgedText label's edge copies follow it.
function draw.size(obj, width, height)
  local fields = writtenFor(obj)
  if fields["SetSize.w"] == width and fields["SetSize.h"] == height then
    return
  end
  fields["SetSize.w"], fields["SetSize.h"], fields.SetWidth = width, height, width
  resize(obj, fields)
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

-- A draw.rect for the face of a box with an edge, count pixels in from each of the box's sides, 1 for nil, or for the
-- edge of a face at less than 0.
function draw.inside(parent, rgb, x, y, width, height, count)
  local edge = draw.px(parent, count or 1)
  return draw.rect(parent, rgb, x + edge, y + edge, width - 2 * edge, height - 2 * edge)
end

-- Repeats the picture of c, a ui.Sprite, along it. The client repeats it at its own size, which fits a box at 100%, and
-- stretches it across one at another scale.
function draw.tile(c)
  if scaling.of(c) == 1 then
    draw.set(c, "isTiling", true)
  end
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

-- A draw.text label with four hidden copies under it, offset 1px diagonally, that draw.setEdge shows as an
-- outline. Built before the label so they draw beneath it.
function draw.edgedText(parent, font, horizontal, x, y, width, height)
  local copies = {}
  for i = 1, #EDGE_OFFSETS do
    copies[i] = draw.text(parent, font, horizontal, x, y, width, height)
    draw.set(copies[i], "hidden", true)
  end
  local t = draw.text(parent, font, horizontal, x, y, width, height)
  edges[t] = { copies = copies, on = false }
  return t
end

-- The client's outlined copy of the font called name for text on c, or nil when it has none. It has few sizes, so text
-- at another scale than 100% takes none.
function draw.outlineFont(c, name)
  return scaling.of(c) == 1 and style.outlineFont(name) or nil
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
  for _, copy in ipairs(edge.copies) do
    draw.set(copy, "rgb", rgb)
    for field in pairs(MIRRORED) do
      -- The label's alpha as its element set it, which draw.set scales again for the copy.
      local value = fields[field]
      if field == "alpha" then
        value = alphas[label] and ownAlpha(label)
      elseif field == "font" then
        value = fonts[label]
      end
      if value ~= nil then
        draw.set(copy, field, value)
      end
    end
    draw.set(copy, "hidden", fields.hidden == true)
    draw.size(copy, fields["SetSize.w"], fields["SetSize.h"])
  end
  placeCopies(label, edge, fields["SetPos.x"], fields["SetPos.y"])
end

-- draw.text in the options window's parchment.
function draw.windowText(parent, font, horizontal, x, y, width, height)
  local t = draw.text(parent, font, horizontal, x, y, width, height)
  draw.set(t, "rgb", draw.WINDOW.text)
  return t
end

-- Makes c take clicks and stop them, like a button: plain components start enabled = false and
-- clickthrough = true, so a click reaches everything beneath and the game world. Each clickable thing has
-- one hit area at the bottom; components drawn over it keep the defaults and pass clicks down to it.
function draw.hitArea(c)
  draw.set(c, "enabled", true)
  draw.set(c, "clickthrough", false)
  return c
end

-- What the mouse holds, a src/ui/grab hold, or nil. It holds one thing at a time.
draw.held = nil

-- What a click runs in place of fn, with where on the component it was in that one's units: one while something is held
-- is another mouse button's, and only puts that back.
local function clicked(fn)
  return function(c, x, y)
    if draw.held ~= nil then
      draw.held.cancel()
    else
      fn(c, x and draw.px(c, x), y and draw.px(c, y))
    end
  end
end

-- Runs fn on hook of c, until draw.drop, draw.destroy or draw.forget.
function draw.on(c, hook, fn)
  if standIns[c] then
    return
  end
  local run = { hook = hook, fn = hook == "ONCLICK" and clicked(fn) or fn }
  hooked[c] = hooked[c] or {}
  table.insert(hooked[c], run)
  c:Subscribe(ui.Hook[hook], function(...)
    if run.fn ~= nil then
      run.fn(...)
    end
  end)
end

-- The components under layer that draw.on has listen to one of hooks, each a key, for all of them to listen to another.
function draw.listening(layer, hooks)
  local found = {}
  for c, runs in pairs(hooked) do
    for _, run in ipairs(under(c, layer) and runs or {}) do
      if hooks[run.hook] then
        found[#found + 1] = c
        break
      end
    end
  end
  return found
end

-- Mouse reports the display's own pixels, a multiple of the client's on a high-DPI one. pressAt sets the multiple from
-- a press at x on c, in c's units, and cursor returns the mouse in the client's pixels, or nil when there is none.
local density = 1

function draw.pressAt(c, x)
  local g = c.xyGlobal
  local mx = Mouse.GetX()
  local at = g and g.x + x * draw.scaleOf(c)
  density = at ~= nil and mx ~= nil and at > 0 and mx / at or 1
end

function draw.cursor()
  local mx = Mouse.GetX()
  local my = Mouse.GetY()
  if mx == nil or my == nil then
    return nil
  end
  return mx / density, my / density
end

-- The part of a box at x, y on layer, w by h, that layer and those it is in let show, as pixels of the client's on the
-- screen: x, y, w and h, or nil when none of it does. A layer cuts what is on it to the size draw.size gave it.
function draw.shownPart(layer, x, y, w, h)
  local at, scale = layer.xyGlobal, draw.scaleOf(layer)
  if at == nil then
    return nil
  end
  local left, top = at.x + x * scale, at.y + y * scale
  local right, bottom = left + w * scale, top + h * scale
  local c = layer
  while parents[c] ~= nil do
    local fields, from = writtenFor(c), c.xyGlobal
    if fields["SetSize.w"] ~= nil then
      scale = draw.scaleOf(c)
      left, top = math.max(left, from.x), math.max(top, from.y)
      right = math.min(right, from.x + fields["SetSize.w"] * scale)
      bottom = math.min(bottom, from.y + fields["SetSize.h"] * scale)
    end
    c = parents[c]
  end
  if left >= right or top >= bottom then
    return nil
  end
  return left, top, right - left, bottom - top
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

-- Whether these values differ from those last given for owner, a component or the table of an icon's parts, or a
-- component's scale from what it was then. What paints or measures from them returns at once for false, so a redraw
-- with nothing changed does neither.
function draw.stale(owner, ...)
  local last, scale = writtenFor(owner), scaling.of(owner)
  local stale = (last.scale or 1) ~= scale
  last.scale = scale
  for i = 1, select("#", ...) do
    local value = select(i, ...)
    if last[i] ~= value then
      last[i], stale = value, true
    end
  end
  return stale
end

-- Four thin rects forming a box outline, thickness pixels wide; returns them for moving and hiding.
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
  local t = draw.px(box[1], box.thickness)
  draw.pos(box[1], x - t, y - t)
  draw.size(box[1], w + 2 * t, t)
  draw.pos(box[2], x - t, y + h)
  draw.size(box[2], w + 2 * t, t)
  draw.pos(box[3], x - t, y)
  draw.size(box[3], t, h)
  draw.pos(box[4], x + w, y)
  draw.size(box[4], t, h)
end

-- What each draw.textConfig was made from, and those made of it in other sizes, by font.
local configs = setmetatable({}, { __mode = "k" })

-- How src/ui/paint writes text on a canvas: in font, a ui.AlignMode across its box and centred down it, in rgb, with a
-- shadow unless plain is true. One in a draw.WINDOW colour is made anew after draw.recolour.
function draw.textConfig(font, horizontal, rgb, plain)
  local config = ui.TextDataConfig.new()
  -- Nil for a font the client lacks.
  if font ~= nil then
    config.font = font
  end
  config.alignHorizontal = horizontal
  config.alignVertical = ui.AlignMode.CENTRE
  config.rgba = draw.rgba(rgb)
  config.isShadowed = not plain
  configs[config] = { font = font, horizontal = horizontal, rgb = rgb, plain = plain, sizes = {} }
  return config
end

-- The draw.textConfig that writes on canvas as config does at 100%.
function draw.configOn(canvas, config)
  local made = configs[config]
  local font = scaling.font(canvas, made.font)
  if font == made.font then
    return config
  end
  if made.sizes[font] == nil then
    made.sizes[font] = draw.textConfig(font, made.horizontal, made.rgb, made.plain)
  end
  return made.sizes[font]
end

-- Canvas colours are 0xRRGGBBAA. draw.opaque gives rgb as one, and draw.rgba a colour the player picks, at its opacity.
function draw.opaque(rgb)
  return colour.plain(worn[rgb] or rgb) << 8 | 0xFF
end
function draw.rgba(rgb)
  rgb = worn[rgb] or rgb
  return colour.plain(rgb) << 8 | math.floor(colour.opacity(rgb) * 2.55 + 0.5)
end

return draw
