local bardefs = require("src/settings/bardefs")
local colour = require("src/lib/colour")
local party = require("src/track/party")
local samples = require("spec/support/samples")
local savedappearance = require("src/settings/savedappearance")
local style = require("src/settings/style")
local tileborder = require("src/settings/tileborder")

local DEFAULTS = {
  font = "museo",
  textStep = 0,
  edge = "shadow",
  textColour = "auto",
  playerColour = "default",
  targetColour = "default",
  playerBorder = "hud",
  targetBorder = "hud",
  texture = "flat",
  playerWidth = 250,
  playerHeight = 55,
  targetWidth = 250,
  targetHeight = 55,
  combatBuffsIcon = 36,
  combatBuffsText = "hud",
  upkeepBuffsIcon = 26,
  upkeepBuffsText = "hud",
  playerDebuffsIcon = 26,
  playerDebuffsText = "hud",
  targetDebuffsIcon = 26,
  targetDebuffsText = "hud",
  playerPlateFont = "noto",
  playerPlateTextSize = 12,
  playerPlateEdge = "shadow",
  enemyPlateFont = "noto",
  enemyPlateTextSize = 12,
  enemyPlateEdge = "shadow",
  targetPlateFont = "museo",
  targetPlateTextSize = 13,
  targetPlateEdge = "shadow",
  plateNameColour = "default",
  plateBossColour = "default",
  plateEnemyColour = "default",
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

describe("style.contrast", function()
  it("goes from 1 for two alike to 21 for black and white, in either order", function()
    local contrasts = { style.contrast(0x808080, 0x808080), style.contrast(0, 0xffffff), style.contrast(0xffffff, 0) }
    assert.are.same({ 1, 21, 21 }, contrasts)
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
    local changed = require("src/settings/savedappearance").defaults()
    local look = style.look(changed, nil)
    assert.are.same({ rgb = 0xf2c66d, border = "light" }, look.highlights.run)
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

  it(
    "gives each resource bar the HUD's font family until it has its own, and one that matches it adrenaline's width",
    function()
      local bars = {}
      for _, def in ipairs(bardefs.BARS) do
        bars[def.name] = bardefs.defaults(def.name)
        bars[def.name].match = true
      end
      bars.resource.width = 333
      local follows = style.look(appearance({ font = "noto", textStep = 2 }), "ranged", bars).bars
      assert.are.same(
        { "noto", 333, 20, bardefs.BY_NAME.castbar.rgb },
        { follows.castbar.family, follows.castbar.width, follows.castbar.height, follows.castbar.rgb }
      )
      assert.are.same({ "noto", 333, "flat", bars.familiarLife.labels }, {
        follows.familiarLife.family,
        follows.familiarLife.width,
        follows.familiarLife.texture,
        follows.familiarLife.labels,
      })
      local cast = bars.castbar
      cast.font, cast.colour, cast.match, cast.width = "cinzel", "purple", false, 200
      local own = style.look(appearance({ font = "noto", textStep = 2 }), nil, bars).bars.castbar
      assert.are.same({ "cinzel", 200, 0x6b3fa0 }, { own.family, own.width, own.rgb })
    end
  )

  it("gives what has no border of its own the HUD's, and the thin bars a square one", function()
    local function borders(changes, bars, tiers)
      local out = samples.look(changes, bars, tiers)
      local frames = { out.frames.player.border, out.frames.target.border, out.plates.target.border }
      return {
        frames,
        { out.bars.resource.border, out.bars.castbar.border, out.party.duo.border },
        out.bars.souls.border,
      }
    end
    local red, blue = tileborder.new(0xff0000, 3, false, true), tileborder.new(0x0000ff, 2, false)
    local square = tileborder.HUD.square
    assert.are.same({ { red, red, red }, { red, red, red }, square }, borders({ hudBorder = red }))
    local bars = { resource = { border = blue }, souls = { border = blue } }
    local tiers = samples.withSelf(party.TIER_DEFAULTS, { border = blue })
    local own = { hudBorder = red, playerBorder = "game", targetPlateBorder = blue }
    assert.are.same({ { "game", red, blue }, { blue, red, blue }, blue }, borders(own, bars, tiers))
  end)

  it("leaves Combat style to each channel on the cast bar, and takes the worn style's on any other bar", function()
    local bars = { resource = bardefs.defaults("resource"), castbar = bardefs.defaults("castbar") }
    bars.resource.colour, bars.castbar.colour = "style", "style"
    local looks = style.look(appearance(), "ranged", bars).bars
    assert.are.same({ style.STYLE_COLOURS.ranged, nil }, { looks.resource.rgb, looks.castbar.rgb })
    bars.resource.colour, bars.castbar.colour = "style@40", "style@40"
    looks = style.look(appearance(), "ranged", bars).bars
    assert.are.same({ colour.with(style.STYLE_COLOURS.ranged, 40), 40 }, { looks.resource.rgb, looks.castbar.opacity })
  end)

  it("gives each buff row its icon size, and carries the appearance's labels", function()
    local saved = appearance({ upkeepBuffsIcon = 40 })
    local look = style.look(saved, nil)
    assert.are.same({ 36, 40 }, { look.buffRows.combatBuffs.size, look.buffRows.upkeepBuffs.size })
    assert.are.equal(saved.labels, look.labels)
  end)

  it("colours a frame from a fixed colour, the worn combat style, a hex number or its default", function()
    local look = style.look(appearance({ playerColour = "green", targetColour = 0x123456 }), nil)
    assert.are.same({ 0x2b8a1e, 0x123456 }, { look.player, look.target })
    local worn = style.look(appearance({ playerColour = "style", targetColour = "style" }), "necromancy")
    assert.are.same({ 0x6b3fa0, 0x6b3fa0 }, { worn.player, worn.target })
    local unarmed = style.look(appearance({ playerColour = "style", targetColour = "default" }), nil)
    assert.are.same({ 0xb3160c, 0x38a02e }, { unarmed.player, unarmed.target })
  end)

  it(
    "colours the health left and the missing health each by the nearest whole percent, and neither while off",
    function()
      local red, black, empty = 0xc8281c, 0x1a1a1a, style.EMPTY_HEALTH
      local left = { { 100, "black" }, { 20, "red" } }
      local function colours(fill, missing, off)
        local own = samples.byHealth(left, missing)
        own.on = not off
        local look = style.look(appearance({ playerHealthColour = own }), nil)
        return { style.healthRgb(look.player, look.health.player, fill) }
      end
      assert.are.same({ black, empty }, colours(1))
      assert.are.same({ style.mix(red, black, 0.5), empty }, colours(0.6))
      assert.are.same(colours(0.6), colours(0.6049))
      assert.are.same({ red, empty }, colours(0.1))
      assert.are.same({ black, empty }, colours(nil))
      -- Green health with the missing part turning red by 12%.
      left = { { 100, "green" } }
      local green, missing = style.colourRgb("green"), { { 100, "default" }, { 12, "red" } }
      assert.are.same({ green, empty }, colours(1, missing))
      assert.are.same({ green, style.mix(red, empty, 0.5) }, colours(0.56, missing))
      assert.are.same({ green, red }, colours(0.12, missing))
      assert.are.same({ style.FRAME_COLOURS.player, empty }, colours(0.1, missing, true))
    end
  )

  it("draws names over heads as the game does until a kind of name changes, each kind on its own", function()
    local function game(rgb)
      return { family = "noto", size = 12, outline = false, shadow = true, rgb = rgb }
    end
    local plates = style.look(appearance(), nil).plates
    assert.are.same({ game(0xffffff), game(0xffffff), game(0xffff00) }, { plates.player, plates.enemy, plates.boss })
    plates = style.look(
      appearance({
        enemyPlateFont = "museo",
        enemyPlateTextSize = 15,
        enemyPlateEdge = "outline",
        plateNameColour = 0x123456,
        plateEnemyColour = "blue",
      }),
      "magic"
    ).plates
    local own = { family = "museo", size = 15, outline = true, shadow = false, rgb = 0x3a8dde }
    assert.are.same({ game(0x123456), own }, { plates.player, plates.enemy })
    own.rgb = 0xffff00
    assert.are.same(own, plates.boss)
  end)

  it("gives the target's nameplate fonts of its own, and places its debuffs", function()
    local target = style.look(
      appearance({
        targetPlateFont = "noto",
        targetPlateTextSize = 16,
        targetPlateSide = "bottom",
        targetPlateAlign = "left",
        targetPlatePer = 4,
        targetPlateIcon = 24,
      }),
      nil
    ).plates.target
    assert.are.same({ "noto", 16, "NOTOSANS_BOLD_16" }, { target.family, target.size, target.fonts.body })
    assert.are.same({ side = "bottom", align = "left", per = 4, size = 24 }, target.debuffs)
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

  it("draws tooltips in the game's colours until the player skins the game's windows", function()
    local function colours(changes, equippedStyle)
      return style.look(appearance(changes), equippedStyle).tooltip
    end
    local game = style.GAME_TOOLTIP
    local skin = { windowFrameColour = "style", windowFrameBrightness = 100, windowBackgroundColour = "game" }
    assert.are.same(game, colours(skin, "magic"))
    skin.restyleWindows = true
    -- The skin's lines are the edge's second and third, the third a little darker, between two dark ones.
    assert.are.same({ 0x110e0a, 0x4db8ff, 0x3e93cc, 0x130f0b, game[5] }, colours(skin, "magic"))
    assert.are.equal(0x8f3dff, colours(skin, "necromancy")[2])
    skin.windowFrameColour, skin.windowBackgroundColour = "game", 0xffffff
    skin.windowBackgroundBrightness, skin.windowOpacity = 100, 0
    -- A light background is drawn darker than the windows', for the text on it: 0x848383 there.
    assert.are.same({ game[1], game[2], game[3], game[4], 0x4d4d4d }, colours(skin))
    skin.windowBackgroundBrightness = 40
    assert.are.equal(0x393938, colours(skin)[5])
  end)

  it("brightens a colour by a quarter, white at most, and leaves its opacity", function()
    assert.are.same({ 0x4c4e4f, 0xad915a, 0xffffff }, {
      style.brighter(0x3d3e3f),
      style.brighter(0x8a7448),
      style.brighter(0xffffff),
    })
    assert.are.equal(colour.with(0x4c4e4f, 40), style.brighter(colour.with(0x3d3e3f, 40)))
  end)

  it("tints a sprite to the colour wanted, or as near as the sprite's own light parts allow", function()
    local art = 0xfad394
    assert.are.equal(0xffffff, style.tint(art, art))
    assert.are.equal(0x80ffff, style.tint(0x7dffff, art))
    -- How see-through the colour is stays with it.
    assert.are.equal(60, colour.opacity(style.tint(colour.with(art, 60), art)))
  end)

  it("gives the damage meter its own background and border until it matches the game's windows", function()
    -- The meter's background with its opacity, and its border.
    local function panel(changes, equippedStyle)
      local settings = savedappearance.defaults()
      for field, value in pairs(changes) do
        settings[field] = value
      end
      local meter = style.look(settings, equippedStyle).meter
      return { colour.plain(meter.background), colour.opacity(meter.background), meter.border }
    end
    local function edge(rgb)
      return tileborder.new(rgb, 2, false, true)
    end
    assert.are.same({ 0x111417, 100, tileborder.METER }, panel({ restyleWindows = true, windowOpacity = 60 }))
    assert.are.same(
      { 0x3a3a3a, 100, edge(0xffffff) },
      panel({ meterBackground = "charcoal", meterBorder = edge(0xffffff) })
    )
    local game = style.GAME_WINDOW
    assert.are.same({ game.background, 100, edge(game.frame) }, panel({ meterMatchWindows = true, windowOpacity = 60 }))
    local skin = {
      meterMatchWindows = true,
      restyleWindows = true,
      windowFrameColour = "style",
      windowFrameBrightness = 100,
      windowBackgroundColour = "game",
      windowOpacity = 60,
    }
    assert.are.same({ game.background, 60, edge(0x8f3dff) }, panel(skin, "necromancy"))
    assert.are.same({ game.background, 60, edge(0x4db8ff) }, panel(skin, "magic"))
    -- A see-through frame colour shows the dark frame under it, and the background's colour is half as strong at most.
    skin.windowFrameColour = colour.with(0xffffff, 0)
    skin.windowBackgroundColour, skin.windowBackgroundBrightness = 0xffffff, 100
    assert.are.same({ 0x888684, 60, edge(0x1c1814) }, panel(skin))
  end)
end)
