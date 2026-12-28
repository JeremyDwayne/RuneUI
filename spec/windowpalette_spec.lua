local samples = require("spec/support/samples")
local style = require("src/settings/style")
local windowpalette = require("src/settings/windowpalette")

local PLAIN = windowpalette.PLAIN

-- The palette with skins on, a frame and a background colour at brightness percent, 30 when nil, and a weapon of
-- equippedStyle worn.
local function palette(frame, background, brightness, equippedStyle)
  local appearance = samples.appearance()
  appearance.restyleWindows = true
  appearance.windowFrameColour, appearance.windowBackgroundColour = frame, background
  appearance.windowFrameBrightness, appearance.windowBackgroundBrightness = brightness or 30, brightness or 30
  return windowpalette.of(appearance, equippedStyle)
end

-- Those of names that out has in another colour than the game's.
local function changed(out, names)
  local list = {}
  for _, name in ipairs(names) do
    list[#list + 1] = out[name] ~= PLAIN[name] and name or nil
  end
  return list
end

local BACKGROUND = { "panel", "sidebar", "row", "rowAlt", "popup", "button", "buttonHover", "wash", "backTint" }
local FRAME = { "accent", "frameTint", "trimLight", "trimDark" }

describe("windowpalette", function()
  it("keeps the game's brown and gold without a skin, and with Game for both of its colours", function()
    assert.are.equal(PLAIN, windowpalette.of(samples.appearance(), "magic"))
    assert.are.equal(PLAIN, palette("game", "game"))
  end)

  it("takes rows and buttons from the background, and headings and picks from the frame", function()
    local framed, washed = palette("blue", "game"), palette("game", "red")
    assert.are.same({ {}, FRAME }, { changed(framed, BACKGROUND), changed(framed, FRAME) })
    assert.are.same({ BACKGROUND, {} }, { changed(washed, BACKGROUND), changed(washed, FRAME) })
    assert.are.same({ "pick", "edge", "line", "bronze" }, changed(framed, { "pick", "edge", "line", "bronze" }))
  end)

  it("follows the weapon worn in Combat style", function()
    local magic, melee = palette("style", "style", 30, "magic"), palette("style", "style", 30, "melee")
    assert.are_not.same({ magic.accent, magic.row }, { melee.accent, melee.row })
  end)

  it("keeps text readable, picks apart from the rest and lines in sight in any two colours", function()
    local colours = { 0x000000, 0xffffff, 0x808080, 0xffff00, 0x00ff00, 0x0000ff }
    for _, choice in ipairs(style.COLOURS) do
      colours[#colours + 1] = choice.id
    end
    -- Each pair of colours and the least contrast between them.
    local pairsOf = {
      { "text", "pick", 6 },
      { "mutedText", "buttonHover", 4.5 },
      { "accent", "rowAlt", 7 },
      { "accent", "pick", 4.5 },
      { "accent", "bronze", 2 },
      { "bronze", "button", 1.9 },
      { "line", "row", 1.25 },
    }
    for _, brightness in ipairs({ 15, 100 }) do
      for _, frame in ipairs(colours) do
        for _, background in ipairs(colours) do
          local out = palette(frame, background, brightness)
          for _, p in ipairs(pairsOf) do
            local ratio = samples.contrast(out[p[1]], out[p[2]])
            assert.is_true(ratio >= p[3], ("%s on %s: %s on %s is %.2f"):format(frame, background, p[1], p[2], ratio))
          end
          -- What the window's own background comes out as is what the rows are told apart from.
          local drawn = style.washed(style.GAME_WINDOW.background, out.wash, 1)
          assert.are.equal(out.panel, drawn)
        end
      end
    end
  end)
end)
