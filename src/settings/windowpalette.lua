-- The colours RuneUI's own windows draw in: the game's brown and gold, or while the player skins the game's windows, a
-- set worked out from that skin. Rows, buttons and lines take after its background, and headings, edges and what is
-- picked after its frame. Text keeps its colour, so each colour under or beside it is darkened or lightened until it
-- reads well in any skin. Pure: src/ui/draw has the windows drawn in them.
local colour = require("src/lib/colour")
local style = require("src/settings/style")

local windowpalette = {}

-- Black panels and parchment text. What is chosen is filled with pick inside a thin accent edge. What is being changed
-- or dragged is marked with ring, white, and accentText is dark text on a white mark. The last five are the skin on the
-- window itself, as src/ui/windowtrim puts it on the game's: the tints of its frame's and its background's sprites, the
-- two lines round it, and the wash over its background. They show nothing here.
windowpalette.PLAIN = {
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
  frameTint = 0xffffff,
  backTint = 0xffffff,
  trimLight = colour.with(0x000000, 0),
  trimDark = colour.with(0x000000, 0),
  wash = colour.with(0x000000, 0),
}
-- Those of the two lines, in the order of style.WINDOW_LINES.
windowpalette.TRIM = { "trimLight", "trimDark" }

local PLAIN = windowpalette.PLAIN
local BLACK, WHITE = 0x000000, 0xffffff
local mix = colour.mix

-- rgb, moved toward white or black until its contrast with beside is at least least.
local function apart(rgb, toward, beside, least)
  while colour.contrast(rgb, beside) < least do
    rgb = mix(rgb, toward, 0.08)
  end
  return rgb
end

-- Fills out with wash, the rgb over the window's background at alpha, and the colours that take after it. A light one
-- is darkened, as text goes straight on the background too.
local function paintBackground(out, wash, alpha)
  local tint, opacity = mix(colour.plain(wash), WHITE, 0.25), math.floor(alpha * colour.opacity(wash) + 0.5)
  out.backTint = style.WINDOW_TINTS.background
  local background
  local function over(share)
    return mix(background, tint, share)
  end
  repeat
    out.wash, wash = colour.with(wash, opacity), mix(wash, BLACK, 0.1)
    background = style.washed(style.GAME_WINDOW.background, out.wash, 1)
  until colour.contrast(out.mutedText, over(0.24)) >= 4.5
  out.panel, out.sidebar = background, mix(BLACK, background, 0.55)
  out.row, out.rowAlt, out.popup = over(0.05), over(0.1), over(0.05)
  out.button, out.buttonHover = over(0.14), over(0.24)
end

-- Fills out with the colours that take after frame, the rgb of the lines round the window, and accent, a bright one.
local function paintFrame(out, frame, accent)
  out.accent = apart(accent, WHITE, out.rowAlt, 7)
  -- An edge as bright as accent would read as something picked.
  frame = apart(frame, BLACK, out.accent, 2.5)
  out.line = apart(mix(out.panel, frame, 0.5), WHITE, out.row, 1.25)
  out.edge = apart(mix(out.panel, frame, 0.75), WHITE, out.panel, 1.5)
  out.bronze = apart(frame, WHITE, out.button, 1.9)
  out.pick = apart(apart(mix(out.panel, frame, 0.55), BLACK, out.text, 6), BLACK, out.accent, 4.5)
end

-- rgb's hue at its brightest, a little paler, for words and thin edges on a dark background.
local function bright(rgb)
  local hue, saturation = colour.hsv(rgb)
  return colour.rgb(hue, saturation * 0.85, 1)
end

-- The colours for appearance, src/settings/settings', with a weapon of equippedStyle worn, laid out as PLAIN is.
function windowpalette.of(appearance, equippedStyle)
  local line, wash, alpha = style.windowLook(appearance, equippedStyle)
  if not appearance.restyleWindows or line == nil and wash == nil then
    return PLAIN
  end
  local out = {}
  for name, value in pairs(PLAIN) do
    out[name] = value
  end
  if wash ~= nil then
    paintBackground(out, wash, alpha)
  end
  local accent = PLAIN.accent
  if line ~= nil then
    out.frameTint = style.WINDOW_TINTS.frame
    for i, l in ipairs(style.WINDOW_LINES) do
      out[windowpalette.TRIM[i]] = colour.with(mix(BLACK, line, l.share), colour.opacity(line))
    end
    accent = bright(style.windowRgb("windowFrameColour", appearance.windowFrameColour, equippedStyle))
  end
  paintFrame(out, (style.windowPanel(appearance, equippedStyle)), accent)
  return out
end

return windowpalette
