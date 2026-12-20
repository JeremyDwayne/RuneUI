local bardefs = require("src/bardefs")
local style = require("src/style")

local DEFAULTS = {
  font = "museo",
  textStep = 0,
  edge = "shadow",
  textColour = "auto",
  playerColour = "default",
  targetColour = "default",
  border = "runeui",
  texture = "flat",
  frameWidth = 250,
  frameHeight = 55,
  combatBuffsIcon = 36,
  combatBuffsText = "hud",
  upkeepBuffsIcon = 26,
  upkeepBuffsText = "hud",
  playerDebuffsIcon = 26,
  playerDebuffsText = "hud",
  targetDebuffsIcon = 26,
  targetDebuffsText = "hud",
  debuffEdge = "orange",
  plateFont = "noto",
  plateTextSize = 12,
  plateEdge = "shadow",
  plateNameColour = "default",
  plateBossColour = "default",
  plateEnemyColour = "default",
  plateIdleColour = "default",
}

local function appearance(changes)
  local out = {}
  for k, v in pairs(DEFAULTS) do
    out[k] = v
  end
  for k, v in pairs(changes or {}) do
    out[k] = v
  end
  return out
end

describe("style.font", function()
  it("keeps today's fonts at step 0 and moves every role by the step", function()
    assert.are.equal("MUSEO_SANS_13PT_BOLD", style.font("museo", "body", 0))
    assert.are.equal("NOTOSANS_BOLD_10", style.font("museo", "small", 0))
    assert.are.equal("MUSEO_SANS_17PT_BOLD", style.font("museo", "seconds", 0))
    assert.are.equal("MUSEO_SANS_15PT_BOLD", style.font("museo", "smallSeconds", 0))
    assert.are.equal("NOTOSANS_BOLD_16", style.font("noto", "body", 3))
    assert.are.equal("NOTOSANS_BOLD_13", style.font("noto", "small", 3))
  end)

  it("snaps to the nearest size the family has, toward the step on a tie", function()
    assert.are.equal("MUSEO_SANS_15PT_BOLD", style.font("museo", "body", 1))
    assert.are.equal("MUSEO_SANS_24PT_BOLD", style.font("museo", "seconds", 6))
    assert.are.equal("VERDANA_13PT_BOLD", style.font("verdana", "body", 6))
    assert.are.equal("VERDANA_11PT_BOLD", style.font("verdana", "small", 0))
    assert.are.equal("CINZEL_12PT_BOLD", style.font("cinzel", "small", -3))
    assert.are.equal("CINZEL_15PT_BOLD", style.font("cinzel", "body", 1))
    assert.are.equal("CINZEL_13PT_BOLD", style.font("cinzel", "seconds", -3))
  end)
end)

describe("style.outlineFont", function()
  it("finds the native outline font for Noto Sans Bold at 11, 13 and 21 only", function()
    assert.are.equal("NOTO_SANS_11PT_BOLD_OUTLINE", style.outlineFont("NOTOSANS_BOLD_11"))
    assert.are.equal("NOTO_SANS_13PT_BOLD_OUTLINE", style.outlineFont("NOTOSANS_BOLD_13"))
    assert.are.equal("NOTO_SANS_21PT_BOLD_OUTLINE", style.outlineFont("NOTOSANS_BOLD_21"))
    assert.is_nil(style.outlineFont("NOTOSANS_BOLD_10"))
    assert.is_nil(style.outlineFont("MUSEO_SANS_13PT_BOLD"))
  end)
end)

describe("style hex", function()
  it("parses #RRGGBB in either case, with or without the hash, and formats it back", function()
    assert.are.equal(0x2f63a8, style.parseHex("#2F63A8"))
    assert.are.equal(0x2f63a8, style.parseHex(" 2f63a8 "))
    assert.are.equal("#2F63A8", style.formatHex(0x2f63a8))
    assert.are.equal("#000000", style.formatHex(0))
  end)

  it("rejects anything that is not six hex digits", function()
    for _, bad in ipairs({ "#2f63a", "#2f63a8f", "#2g63a8", "", "blue" }) do
      assert.is_nil(style.parseHex(bad))
    end
  end)
end)

describe("style hsv", function()
  it("round-trips a colour through hue, saturation and value", function()
    for _, rgb in ipairs({ 0x2f63a8, 0xa4511c, 0xffffff, 0x000000, 0xff0000, 0x6b3fa0 }) do
      assert.are.equal(rgb, style.rgb(style.hsv(rgb)))
    end
    local h, s, v = style.hsv(0x00ff00)
    assert.are.same({ 120, 1, 1 }, { h, s, v })
  end)
end)

describe("style.dark", function()
  it("wants dark text over a fill above the luminance cut", function()
    assert.is_true(style.dark(0xffb000))
    assert.is_true(style.dark(0xdfe4ea))
    assert.is_false(style.dark(0x2f63a8))
    assert.is_false(style.dark(0xa4511c))
  end)
end)

describe("style.look", function()
  it("resolves today's look from the defaults", function()
    local look = style.look(appearance(), nil)
    assert.are.same({
      body = "MUSEO_SANS_13PT_BOLD",
      small = "NOTOSANS_BOLD_10",
      seconds = "MUSEO_SANS_17PT_BOLD",
      smallSeconds = "MUSEO_SANS_15PT_BOLD",
    }, look.fonts)
    assert.are.same({ 0xb3160c, 0x38a02e }, { look.player, look.target })
    assert.is_true(look.shadow)
    assert.is_false(look.outline)
    assert.is_true(look.auto)
    assert.are.equal(0xffffff, look.text)
  end)

  it("draws every highlight in gold until it has a colour, and a stack bar's whole casts in the next hit's", function()
    local changed = require("src/savedappearance").defaults()
    local look = style.look(changed, nil)
    assert.are.same({ rgb = 0xf2c66d, border = "solid" }, look.highlights.run)
    assert.are.same({ rgb = 0xf2c66d, border = "double" }, look.highlights.next)
    assert.are.equal(0xf2c66d, look.bars.necrosis.gold)
    changed.nextColour = 0x5fd3ff
    changed.queuedColour = "steel"
    local necrosis = bardefs.defaults("necrosis")
    necrosis.goldColour = "red"
    look = style.look(changed, nil, { necrosis = necrosis })
    assert.are.same({ 0x5fd3ff, 0x8a96a3 }, { look.highlights.next.rgb, look.highlights.queued.rgb })
    assert.are.same({ 0x5fd3ff, 0xc8281c }, { look.bars.souls.gold, look.bars.necrosis.gold })
  end)

  it("gives each resource bar the HUD's text and the adrenaline bar's width until it has its own", function()
    local bars = {}
    for _, def in ipairs(bardefs.BARS) do
      bars[def.name] = bardefs.defaults(def.name)
    end
    bars.resource.width = 333
    local follows = style.look(appearance({ font = "noto", textStep = 2 }), "ranged", bars).bars
    assert.are.same(
      { "NOTOSANS_BOLD_15", 333, 22, bardefs.BY_NAME.castbar.rgb },
      { follows.castbar.font, follows.castbar.width, follows.castbar.height, follows.castbar.rgb }
    )
    assert.are.same({ "NOTOSANS_BOLD_12", 333, "flat" }, {
      follows.familiarLife.font,
      follows.familiarLife.width,
      follows.familiarLife.texture,
    })
    local cast = bars.castbar
    cast.font, cast.textSize, cast.colour, cast.match, cast.width = "cinzel", 18, "purple", false, 200
    local own = style.look(appearance({ font = "noto", textStep = 2 }), nil, bars).bars.castbar
    assert.are.same({ "CINZEL_18PT_BOLD", 200, 0x6b3fa0 }, { own.font, own.width, own.rgb })
  end)

  it("leaves Combat style to each channel on the cast bar, and takes the worn style's on any other bar", function()
    local bars = { resource = bardefs.defaults("resource"), castbar = bardefs.defaults("castbar") }
    bars.resource.colour, bars.castbar.colour = "style", "style"
    local looks = style.look(appearance(), "ranged", bars).bars
    assert.are.same({ style.STYLE_COLOURS.ranged, nil }, { looks.resource.rgb, looks.castbar.rgb })
  end)

  it("sizes each aura row's text in its role at Match HUD, following the text step", function()
    local look = style.look(appearance({ textStep = 2, upkeepBuffsIcon = 40 }), nil)
    assert.are.same({
      size = 36,
      points = 15,
      font = "MUSEO_SANS_15PT_BOLD",
      stacksPoints = 12,
      stacksFont = "NOTOSANS_BOLD_12",
    }, look.auras.combatBuffs)
    assert.are.same({ 40, 12, "NOTOSANS_BOLD_12" }, {
      look.auras.upkeepBuffs.size,
      look.auras.upkeepBuffs.points,
      look.auras.upkeepBuffs.font,
    })
  end)

  it("gives an aura row's time and stacks its own text size once it has one", function()
    local row = style.look(appearance({ font = "noto", targetDebuffsText = 16 }), nil).auras.targetDebuffs
    assert.are.same(
      { 16, "NOTOSANS_BOLD_16", 16, "NOTOSANS_BOLD_16" },
      { row.points, row.font, row.stacksPoints, row.stacksFont }
    )
  end)

  it("edges debuff icons in the chosen colour", function()
    assert.are.same(
      { 0xff8a1f, 0xffffff },
      { style.look(appearance(), nil).debuffEdge, style.look(appearance({ debuffEdge = "white" }), nil).debuffEdge }
    )
  end)

  it("colours a frame from a fixed colour, the worn combat style, a hex number or its default", function()
    local look = style.look(appearance({ playerColour = "green", targetColour = 0x123456 }), nil)
    assert.are.same({ 0x2b8a1e, 0x123456 }, { look.player, look.target })
    local worn = style.look(appearance({ playerColour = "style", targetColour = "style" }), "necromancy")
    assert.are.same({ 0x6b3fa0, 0x6b3fa0 }, { worn.player, worn.target })
    local unarmed = style.look(appearance({ playerColour = "style", targetColour = "default" }), nil)
    assert.are.same({ 0xb3160c, 0x38a02e }, { unarmed.player, unarmed.target })
  end)

  it("dresses nameplates in the game's overhead look until each plate setting changes it", function()
    assert.are.same({
      family = "noto",
      size = 12,
      name = 0xffffff,
      boss = 0xffff00,
      enemy = 0xffffff,
      idle = 0xa8a8a8,
      outline = false,
      shadow = true,
    }, style.look(appearance(), nil).plates)
    local plates = style.look(
      appearance({
        plateFont = "museo",
        plateTextSize = 15,
        plateEdge = "outline",
        plateNameColour = 0x123456,
        plateIdleColour = "blue",
      }),
      "magic"
    ).plates
    assert.are.same(
      { "museo", 15, 0x123456, 0x3a8dde, true, false },
      { plates.family, plates.size, plates.name, plates.idle, plates.outline, plates.shadow }
    )
  end)

  it("picks a nameplate's font nearest its text size times its scale", function()
    local plates = { family = "noto", size = 12 }
    assert.are.same({ "NOTOSANS_BOLD_10", "NOTOSANS_BOLD_12", "NOTOSANS_BOLD_30" }, {
      style.plateFont(plates, 0.5),
      style.plateFont(plates, 1),
      style.plateFont(plates, 2.5),
    })
    plates.family = "runescape"
    assert.are.same({ "P11_FULL", "B12_FULL" }, { style.plateFont(plates, 0.85), style.plateFont(plates, 2) })
  end)

  it("reads the edge and text colour", function()
    local look = style.look(appearance({ edge = "outlineShadow", textColour = "yellow" }), nil)
    assert.are.same({ true, true, false, 0xffea00 }, { look.outline, look.shadow, look.auto, look.text })
  end)
end)
