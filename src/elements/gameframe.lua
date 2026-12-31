-- Draws a src/settings/outerborder round a box: the game's own frame art, with the dark fill it has behind what it
-- holds. The art keeps its corners and repeats or stretches its sides, and is drawn for the left, which the right
-- mirrors.
local draw = require("src/ui/draw")
local id = require("src/data/gameids")
local outerborder = require("src/settings/outerborder")

local gameframe = {}

-- What each border is made of, from the bottom up, in a box that goes outerborder.reach past what it holds. A piece
-- is a sprite, or an rgb, with how far in from the box's left, top, right and bottom it sits, or its w and h in place
-- of one of two. both has it on the right side too, and band says which third of the sprite's height it is, 0 the top.
local PIECES = {
  window = {
    { id.Sprite.RS3_HUD_WINDOW_CONTENT_TILE, left = 4, right = 4, top = 4, bottom = 4 },
    { id.Sprite.RS3_HUD_WINDOW_SIDE_TILE, both = true, left = 0, w = 4, top = 4, bottom = 4 },
    { id.Sprite.RS3_HUD_WINDOW_CORNER_TOP, both = true, left = 0, w = 4, top = 0, h = 4 },
    { id.Sprite.RS3_HUD_WINDOW_TOP_TILE, left = 4, right = 4, top = 0, h = 4 },
    { id.Sprite.RS3_HUD_WINDOW_CORNER_BOTTOM, both = true, left = 0, w = 4, bottom = 0, h = 4 },
    { id.Sprite.RS3_HUD_WINDOW_BOTTOM_TILE, left = 4, right = 4, bottom = 0, h = 4 },
  },
  gilded = {
    { id.Sprite.RS3_MODAL_WINDOW_CONTENT_TILE, left = 7, right = 7, top = 5, bottom = 7 },
    { id.Sprite.RS3_MODAL_WINDOW_1_SIDE_TILE, both = true, left = 0, w = 8, top = 6, bottom = 16 },
    { id.Sprite.RS3_MODAL_WINDOW_1_NOHEADER_CORNER, both = true, left = 0, w = 28, top = 0, h = 6 },
    { id.Sprite.RS3_MODAL_WINDOW_1_NOHEADER_TILE, left = 28, right = 28, top = 0, h = 6 },
    { id.Sprite.RS3_MODAL_WINDOW_1_BOTTOM_CORNER, both = true, left = 0, w = 16, bottom = 0, h = 16 },
    { id.Sprite.RS3_MODAL_WINDOW_1_BOTTOM_TILE, left = 16, right = 16, bottom = 0, h = 8 },
  },
  stone = {
    { id.Sprite.RS3_LEGACY_CHILD_CONTENT_TILE, left = 8, right = 8, top = 8, bottom = 8 },
    -- The top corner's art runs on down the side, which covers it.
    { id.Sprite.RS3_LEGACY_MAIN_MODAL_TOP_CORNER, both = true, left = 0, w = 8, top = 0, h = 40 },
    { id.Sprite.RS3_LEGACY_MAIN_MODAL_SIDE_TILE, both = true, left = 0, w = 8, top = 8, bottom = 8 },
    { id.Sprite.RS3_LEGACY_MAIN_MODAL_TOP_TILE, left = 8, right = 8, top = 0, h = 8 },
    { id.Sprite.RS3_LEGACY_MAIN_MODAL_BOTTOM_CORNER, both = true, left = 0, w = 8, bottom = 0, h = 8 },
    { id.Sprite.RS3_LEGACY_MAIN_MODAL_BOTTOM_TILE, left = 8, right = 8, bottom = 0, h = 8 },
  },
  silver = {
    { rgb = 0x202020, left = 6, right = 6, top = 6, bottom = 6 },
    { id.Sprite.AIF_PROGRESS_BAR_FRAME_2_0, both = true, band = 1, left = 0, w = 12, top = 10, bottom = 10 },
    { id.Sprite.AIF_PROGRESS_BAR_FRAME_2_0, both = true, band = 0, left = 0, w = 12, top = 0, h = 10 },
    { id.Sprite.AIF_PROGRESS_BAR_FRAME_2_1, band = 0, left = 12, right = 12, top = 0, h = 10 },
    { id.Sprite.AIF_PROGRESS_BAR_FRAME_2_0, both = true, band = 2, left = 0, w = 12, bottom = 0, h = 10 },
    { id.Sprite.AIF_PROGRESS_BAR_FRAME_2_1, band = 2, left = 12, right = 12, bottom = 0, h = 10 },
  },
}
-- What a title bar adds over the fill, or for gilded in place of its top. The silver one is only more of the fill.
local TITLES = {
  window = {
    { id.Sprite.RS3_CHILD_HEADER_TILE, left = 4, right = 4, top = 4, h = 24 },
    { id.Sprite.RS3_CHILD_HEADER_CORNER_LEFT, both = true, left = 0, w = 32, top = 0, h = 32 },
    { id.Sprite.RS3_HUD_WINDOW_BOTTOM_TILE, left = 4, right = 4, top = 28, h = 4 },
  },
  gilded = {
    { id.Sprite.RS3_MODAL_WINDOW_1_TITLE_CORNER, both = true, left = 0, w = 28, top = 0, h = 32 },
    { id.Sprite.RS3_MODAL_WINDOW_1_TITLE_TILE, left = 28, right = 28, top = 0, h = 32 },
  },
  stone = { { id.Sprite.RS3_LEGACY_MAIN_MODAL_HEADER_TILE, left = 8, right = 8, top = 2, h = 32 } },
}

-- How far the clear edge of a border's art goes past its box at the sides and the foot.
local CLEAR = { gilded = 2 }

-- Builds piece on layer, on its right side for mirrored. Returns fit(w, h), which puts it where it goes in a box that
-- big, and the component to destroy.
local function build(layer, piece, mirrored)
  local clip = piece.band and draw.new(ui.Layer, layer) or nil
  local c
  if piece.rgb then
    c = draw.rect(layer, piece.rgb, 0, 0, 0, 0)
  else
    c = draw.new(ui.Sprite, clip or layer)
    draw.set(c, "sprite", piece[1])
    draw.set(c, "isFlippedHorizontally", mirrored)
    if clip == nil then
      draw.tile(c)
    end
  end
  local left, right = piece.left, piece.right
  if mirrored then
    left, right = right, left
  end
  local whole = clip or c
  local function fit(w, h)
    local across = piece.w or math.max(0, w - left - right)
    local down = piece.h or math.max(0, h - piece.top - piece.bottom)
    draw.pos(whole, left or w - right - across, piece.top or h - piece.bottom - down)
    draw.size(whole, across, down)
    if clip ~= nil then
      draw.pos(c, 0, -piece.band * down)
      draw.size(c, across, 3 * down)
    end
  end
  return fit, whole
end

-- A frame on layer, one of its own, that shows nothing until frame.fit.
function gameframe.create(layer)
  local frame = { layer = layer }
  local built, fits, parts = nil, {}, {}
  local x, y = 0, 0

  -- Draws the border called outer round box, { x, y, w, h } from the place frame.place takes, with a title bar when
  -- titled.
  function frame.fit(box, outer, titled)
    local want = outer .. (titled and " titled " or " ") .. draw.scaleOf(layer)
    if want ~= built then
      for _, part in ipairs(parts) do
        draw.destroy(part)
      end
      built, fits, parts = want, {}, {}
      for _, pieces in ipairs({ PIECES[outer], titled and TITLES[outer] or nil }) do
        for _, piece in ipairs(pieces) do
          for side = 1, piece.both and 2 or 1 do
            fits[#fits + 1], parts[#parts + 1] = build(layer, piece, side == 2)
          end
        end
      end
    end
    local reach, clear = outerborder.reach(outer, titled), CLEAR[outer] or 0
    x, y = box.x - reach.side - clear, box.y - reach.top
    local w, h = box.w + 2 * (reach.side + clear), box.h + reach.top + reach.foot + clear
    draw.size(layer, w, h)
    for _, fit in ipairs(fits) do
      fit(w, h)
    end
  end

  -- Puts the frame where at, as src/elements/view's place takes it, is.
  function frame.place(at)
    draw.place(layer, at.x + x, at.y + y, at.anchorX, at.anchorY)
  end

  return frame
end

return gameframe
