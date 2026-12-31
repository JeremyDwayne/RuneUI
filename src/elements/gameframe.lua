-- Draws a src/settings/outerborder round a box: the game's own frame art, with the dark fill it has behind what it
-- holds. The art keeps its corners and repeats or stretches its sides, and is drawn for the left, which the right
-- mirrors.
local colour = require("src/lib/colour")
local draw = require("src/ui/draw")
local id = require("src/data/gameids")
local outerborder = require("src/settings/outerborder")
local paint = require("src/ui/paint")
local tileborder = require("src/settings/tileborder")

local gameframe = {}

-- What each border is made of, in a box that goes outerborder.reach past what it holds.
--
-- art    its sprites from the bottom up, each with how far in from the box's edges it sits, or its w and h. both has it
--        on the right too, and band is the third of its height to draw, 0 the top
-- wide   how far in the art goes, which the fill covers past the border's size
-- fill   what is behind what the border holds
-- clear  how wide the art's clear edge is at the sides and foot
-- cut    how many pixels its corners are cut by
-- side   how much further in the fill starts at the sides
-- title  what a title bar adds on the fill
--
-- from leaves out the top of a sprite tall high, and h what is past it.
local PIECES = {
  window = {
    art = {
      { id.Sprite.RS3_HUD_WINDOW_SIDE_TILE, both = true, left = 0, w = 4, top = 4, bottom = 4 },
      { id.Sprite.RS3_HUD_WINDOW_CORNER_TOP, both = true, left = 0, w = 4, top = 0, h = 4 },
      { id.Sprite.RS3_HUD_WINDOW_TOP_TILE, left = 4, right = 4, top = 0, h = 4 },
      { id.Sprite.RS3_HUD_WINDOW_CORNER_BOTTOM, both = true, left = 0, w = 4, bottom = 0, h = 4 },
      { id.Sprite.RS3_HUD_WINDOW_BOTTOM_TILE, left = 4, right = 4, bottom = 0, h = 4 },
    },
    wide = 4,
    fill = { id.Sprite.RS3_HUD_WINDOW_CONTENT_TILE, left = 0, right = 0, top = 0, bottom = 0 },
    title = {
      { id.Sprite.RS3_CHILD_HEADER_TILE, left = 0, right = 0, top = 0, h = 20 },
      { id.Sprite.RS3_HUD_WINDOW_COMPACT_BOTTOM_TILE, left = 0, right = 0, top = 20, h = 2 },
    },
  },
  gilded = {
    art = {
      { id.Sprite.RS3_MODAL_WINDOW_1_SIDE_TILE, both = true, left = 0, w = 8, top = 6, bottom = 16 },
      { id.Sprite.RS3_MODAL_WINDOW_1_NOHEADER_CORNER, both = true, left = 0, w = 28, top = 0, h = 6 },
      { id.Sprite.RS3_MODAL_WINDOW_1_NOHEADER_TILE, left = 28, right = 28, top = 0, h = 6 },
      { id.Sprite.RS3_MODAL_WINDOW_1_BOTTOM_CORNER, both = true, left = 0, w = 16, bottom = 0, h = 16 },
      { id.Sprite.RS3_MODAL_WINDOW_1_BOTTOM_TILE, left = 16, right = 16, bottom = 0, h = 8 },
    },
    wide = 6,
    clear = 2,
    cut = 3,
    fill = { id.Sprite.RS3_MODAL_WINDOW_CONTENT_TILE, left = 0, right = 0, top = 0, bottom = 0 },
    title = {
      { id.Sprite.RS3_MODAL_WINDOW_1_TITLE_TILE, from = 8, tall = 32, left = 0, right = 0, top = 0, h = 22 },
    },
  },
  stone = {
    art = {
      -- The top corner's art runs on down the side.
      { id.Sprite.RS3_LEGACY_MAIN_MODAL_TOP_CORNER, both = true, from = 0, tall = 40, left = 0, w = 8, top = 0, h = 8 },
      { id.Sprite.RS3_LEGACY_MAIN_MODAL_SIDE_TILE, both = true, left = 0, w = 8, top = 8, bottom = 8 },
      { id.Sprite.RS3_LEGACY_MAIN_MODAL_TOP_TILE, left = 8, right = 8, top = 0, h = 8 },
      { id.Sprite.RS3_LEGACY_MAIN_MODAL_BOTTOM_CORNER, both = true, left = 0, w = 8, bottom = 0, h = 8 },
      { id.Sprite.RS3_LEGACY_MAIN_MODAL_BOTTOM_TILE, left = 8, right = 8, bottom = 0, h = 8 },
    },
    wide = 8,
    cut = 2,
    fill = { id.Sprite.RS3_LEGACY_CHILD_CONTENT_TILE, left = 0, right = 0, top = 0, bottom = 0 },
    title = {
      { id.Sprite.RS3_LEGACY_MAIN_MODAL_HEADER_TILE, from = 8, tall = 32, left = 0, right = 0, top = 0, h = 22 },
    },
  },
  -- Its outline, two pixels wide, is out of the box.
  silver = {
    art = {
      { id.Sprite.AIF_PROGRESS_BAR_FRAME_2_0, both = true, band = 1, left = -2, w = 12, top = 8, bottom = 8 },
      { id.Sprite.AIF_PROGRESS_BAR_FRAME_2_0, both = true, band = 0, left = -2, w = 12, top = -2, h = 10 },
      { id.Sprite.AIF_PROGRESS_BAR_FRAME_2_1, band = 0, left = 10, right = 10, top = -2, h = 10 },
      { id.Sprite.AIF_PROGRESS_BAR_FRAME_2_0, both = true, band = 2, left = -2, w = 12, bottom = -2, h = 10 },
      { id.Sprite.AIF_PROGRESS_BAR_FRAME_2_1, band = 2, left = 10, right = 10, bottom = -2, h = 10 },
    },
    wide = 8,
    side = 1,
    fill = { rgb = 0x202020, left = 0, right = 0, top = 0, bottom = 0 },
  },
}
-- The inset of the art.
local NO_INSET = { side = 0, top = 0, foot = 0 }
-- What a sprite takes for its own colours.
local UNTINTED = 0xffffff
-- How much of a border's colour lies over its art, in percent. A tint alone comes out as dark as the art is.
local WASH = 45

local function whole(n)
  return math.floor(n + 0.5)
end

-- The place or size of piece called key, on whole units at times as large, from an edge that is inset by. Nil for none.
local function placed(piece, key, times, inset)
  return piece[key] and whole(piece[key] * times) + inset
end

-- How long piece is by key, its w or h, at times as large, from near in from its edge. Its ends round the way those of
-- the pieces beside it do. Nil for one as long as there is room for.
local function length(piece, key, near, times)
  return piece[key] and whole((near + piece[key]) * times) - whole(near * times)
end

-- Builds piece on layer, on its right side for mirrored, times as large as it says. Returns fit(w, h, inset), which
-- puts it where it goes inset, { side, top, foot }, into a box that big, the component to destroy and the one to tint.
local function build(layer, piece, mirrored, times)
  local clip = (piece.band or piece.from) and draw.new(ui.Layer, layer) or nil
  local c
  if piece.rgb then
    c = draw.rect(layer, piece.rgb, 0, 0, 0, 0)
  else
    c = draw.new(ui.Sprite, clip or layer)
    draw.set(c, "sprite", piece[1])
    draw.set(c, "isFlippedHorizontally", mirrored)
    if piece.band == nil and times == 1 then
      draw.tile(c)
    end
  end
  local outside = clip or c
  local function fit(w, h, inset)
    local left, right = placed(piece, "left", times, inset.side), placed(piece, "right", times, inset.side)
    if mirrored then
      left, right = right, left
    end
    local top, bottom = placed(piece, "top", times, inset.top), placed(piece, "bottom", times, inset.foot)
    local across = length(piece, "w", piece.left or piece.right, times) or math.max(0, w - left - right)
    local down = length(piece, "h", piece.top or piece.bottom, times) or math.max(0, h - top - bottom)
    local x, y = left or w - right - across, top or h - bottom - down
    -- A layer rounds its size on its own, which would leave a gap beside it.
    x, y, across, down = draw.snap(layer, x, y, across, down)
    draw.pos(outside, x, y)
    draw.size(outside, across, down)
    if clip ~= nil then
      draw.pos(c, 0, piece.band and -piece.band * down or -whole(piece.from * times))
      draw.size(c, across, piece.band and 3 * down or whole(piece.tall * times))
    end
  end
  return fit, outside, c
end

-- Paints rgb on canvas over the art of a w by h box, once at each pixel, from its clear edge, clear wide, to the fill,
-- which starts inset in, with its corners cut by cut.
local function wash(canvas, w, h, clear, inset, cut, rgb)
  local rgba, pixel = draw.rgba(rgb), draw.px(canvas, 1)
  local function edges(...)
    local at = { ... }
    for i, units in ipairs(at) do
      at[i] = draw.pixels(canvas, units)
    end
    return table.unpack(at)
  end
  -- The edges of the art and those of the fill, in pixels.
  local left, right, foot = edges(clear, w - clear, h - clear)
  local fillLeft, fillTop, fillRight, fillFoot = edges(inset.side, inset.top, w - inset.side, h - inset.foot)
  local function box(x, y, toX, toY)
    if toX > x and toY > y then
      paint.rect(canvas, x * pixel, y * pixel, (toX - x) * pixel, (toY - y) * pixel, rgba)
    end
  end
  cut = math.min(edges(cut), fillTop, foot - fillFoot)
  for y = 0, cut - 1 do
    local off = cut - y
    box(left + off, y, right - off, y + 1)
    box(left + off, foot - y - 1, right - off, foot - y)
  end
  box(left, cut, right, fillTop)
  box(left, fillFoot, right, foot - cut)
  box(left, fillTop, fillLeft, fillFoot)
  box(fillRight, fillTop, right, fillFoot)
end

-- A frame on layer, one of its own, that shows nothing until frame.fit.
function gameframe.create(layer)
  local frame = { layer = layer }
  -- What is built, the sprites of the art, the canvas over those, and how many times its own size the art is.
  local parts, art, over, times = {}, {}, nil, 1
  -- The fits of the art, and of the fill and what is on it.
  local round, inner = {}, {}
  local x, y = 0, 0

  local function add(fits, piece, size)
    for side = 1, piece.both and 2 or 1 do
      local c
      fits[#fits + 1], parts[#parts + 1], c = build(layer, piece, side == 2, size)
      art[#art + 1] = fits == round and c or nil
    end
  end

  -- Draws border, a src/settings/tileborder outer, round box, { x, y, w, h } from the place frame.place takes, with a
  -- title bar when titled.
  function frame.fit(box, border, titled)
    local pieces, size, tint = PIECES[border.outer], border.size, border.tint
    if draw.stale(layer, border.outer, size, titled == true) then
      for _, part in ipairs(parts) do
        draw.destroy(part)
      end
      parts, art, round, inner = {}, {}, {}, {}
      local least = tileborder.OUTER[border.outer].size
      times = size < least and size / least or math.max(1, size / pieces.wide)
      for _, piece in ipairs(pieces.art) do
        add(round, piece, times)
      end
      over = draw.new(ui.Canvas, layer)
      parts[#parts + 1] = over
      add(inner, pieces.fill, 1)
      for _, piece in ipairs(titled and pieces.title or {}) do
        add(inner, piece, 1)
      end
    end
    local reach, clear = outerborder.reach(border, titled), whole((pieces.clear or 0) * times)
    x, y = box.x - reach.side - clear, box.y - reach.top
    local w, h = box.w + 2 * (reach.side + clear), box.h + reach.top + reach.foot + clear
    draw.size(layer, w, h)
    for _, fit in ipairs(round) do
      fit(w, h, NO_INSET)
    end
    -- At least a pixel of the art shows at every scale.
    local seen = math.max(size, draw.px(layer, 1))
    local inset = { side = seen + clear + (pieces.side or 0), top = seen, foot = seen + clear }
    for _, fit in ipairs(inner) do
      fit(w, h, inset)
    end
    local share = tint and colour.opacity(tint) / 100
    for _, c in ipairs(art) do
      draw.set(c, "rgb", tint and colour.mix(UNTINTED, colour.plain(tint), share) or UNTINTED)
    end
    draw.set(over, "hidden", tint == nil)
    draw.size(over, w, h)
    if tint ~= nil and draw.stale(over, w, h, tint) then
      over:Clear()
      wash(over, w, h, clear, inset, whole((pieces.cut or 0) * times), colour.with(tint, whole(WASH * share)))
    end
  end

  -- Puts the frame where at, as src/elements/view's place takes it, is.
  function frame.place(at)
    draw.place(layer, at.x + x, at.y + y, at.anchorX, at.anchorY)
  end

  return frame
end

return gameframe
