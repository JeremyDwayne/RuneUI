local colour = require("src/lib/colour")
local fake = require("spec/support/fake_ui")
local samples = require("spec/support/samples")
local draw = require("src/ui/draw")
local style = require("src/settings/style")
local tileborder = require("src/settings/tileborder")
local view = require("src/elements/view")

local look = samples.look
local label = samples.label
local THICK = tileborder.new(0xffffff, 8, false, true)

-- The player and target frames on one root, styled with the default look and showing a name and value each.
local function frames()
  local root = fake.component()
  local elements = { player = view.playerFrame(root), target = view.targetFrame(root) }
  view.setLook(elements, look())
  elements.player.update({
    hidden = false,
    name = "Jeremy",
    valueText = "13.1K | 78%",
    fill = 0.78,
    prayerText = "960",
    prayerFill = 0.9,
  })
  elements.target.update({ hidden = false, name = "Aviansie", valueText = "6,800 | 58%", fill = 0.58 })
  return elements
end

describe("unitframe", function()
  before_each(fake.reset)

  it("draws the player and target frames the same height, with or without a prayer bar", function()
    local elements = frames()
    -- A frame's box is the tallest full-width part of its layer: its black border.
    local function boxHeight(frame)
      local tallest = 0
      fake.find(function(c, d)
        if fake.under(c, frame.layer) and d.width == frame.bounds.w then
          tallest = math.max(tallest, d.height or 0)
        end
      end)
      return tallest
    end
    assert.are.equal(boxHeight(elements.player), boxHeight(elements.target))
  end)

  it("sizes each unit frame and its bounds by its own width and height, reporting the change once", function()
    local elements = frames()
    local big = look({ playerWidth = 400, playerHeight = 80, targetWidth = 300, targetHeight = 60 })
    assert.is_true(view.setLook(elements, big))
    for name, size in pairs({ player = { 400, 80 }, target = { 300, 60 } }) do
      local frame = elements[name]
      assert.are.same({ size[1], size[1], size[2] }, { frame.layer.width, frame.bounds.w, frame.bounds.h }, name)
    end
    fake.writes = 0
    assert.is_false(view.setLook(elements, big))
    assert.are.equal(0, fake.writes)
  end)

  it("draws in any size a frame can be set to", function()
    local elements = frames()
    for _, size in ipairs({ { 10, 4 }, { 10, 8 }, { 10, 2000 }, { 90, 14 }, { 4000, 4 }, { 4000, 2000 } }) do
      for prayer, border in pairs({ [1] = "game", [6] = THICK, [2000] = tileborder.HUD.rounded }) do
        local sizes = { playerWidth = size[1], playerHeight = size[2], prayerHeight = prayer, playerBorder = border }
        view.setLook(elements, look(sizes))
        for _, c in ipairs(fake.created) do
          assert.is_true((c.width or 0) >= 0 and (c.height or 0) >= 0, table.concat(size, " by "))
        end
      end
    end
  end)

  it("cuts a name with a word too long for its room, and hides one with no room", function()
    local target = frames().target
    local function name(width)
      view.setLook({ target }, look({ targetWidth = width }))
      return fake.find(function(c, d)
        return d.parent == target.layer and fake.shown(c) and type(d.content) == "string" and d.content:find("^Av")
      end)
    end
    assert.are.equal("Aviansie", name(250).content)
    assert.are.equal("Avia", name(150).content)
    assert.is_nil(name(90))
    assert.are.equal("Aviansie", name(250).content)
  end)

  it("leaves the name the whole frame while the health text is off", function()
    local target = frames().target
    local labels = samples.look().labels
    labels.targetValue.on = false
    view.setLook({ target }, look({ labels = labels }))
    target.update({ hidden = false, id = 1, name = "Aviansie", valueText = "12.2K | 78%", fill = 0.5 })
    assert.is_true(label("Aviansie").width > 230)
  end)

  it("widens the health text's box to what it holds, taking the room from the name, until the next target", function()
    local target = frames().target
    local function boxes(id, text)
      target.update({ hidden = false, id = id, name = "Aviansie", valueText = text, fill = 0.5 })
      local name, value = label("Aviansie"), label(text)
      return { name.width, value.width, value.x + value.width }
    end
    assert.are.same({ 140, 95, 244 }, boxes(1, "12.2K | 78%"))
    assert.are.same({ 132, 103, 244 }, boxes(1, "12,242 / 15,695"))
    assert.are.same({ 132, 103, 244 }, boxes(1, "9,999 / 15,695"))
    assert.are.same({ 140, 95, 244 }, boxes(2, "9,999"))
  end)

  it(
    "draws the prayer bar in its height and colour, leaving the health bar at least 12 px where there is room",
    function()
      local elements = frames()
      local function heights(changes)
        changes.texture = "flat"
        view.setLook(elements, look(changes))
        local prayer = fake.find(function(c, d)
          return fake.under(c, elements.player.layer) and d.rgb == (changes.prayerColour or style.FRAME_COLOURS.prayer)
        end)
        local health = fake.find(function(c, d)
          return fake.under(c, elements.player.layer) and d.rgb == style.FRAME_COLOURS.player
        end)
        return { health.height, prayer.y, prayer.height, elements.player.bounds.h }
      end
      assert.are.same({ 29, 31, 6, 38 }, heights({}))
      assert.are.same({ 21, 23, 14, 38 }, heights({ prayerHeight = 14, prayerColour = 0x3a8dde }))
      assert.are.same({ 12, 14, 15, 30 }, heights({ prayerHeight = 24, playerHeight = 30 }))
      -- A frame too short for that gives the prayer bar a third.
      assert.are.same({ 8, 10, 3, 14 }, heights({ prayerHeight = 6, playerHeight = 14 }))
    end
  )

  it("empties a reversed frame's bars from the left, in every shading", function()
    local elements = frames()
    -- Where each bar of the player frame draws its fill, and where the part gone is covered.
    local function fills(texture, reversed)
      view.setLook(elements, look({ texture = texture, playerReversed = reversed, playerWidth = 102 }))
      local out = {}
      for _, c in ipairs(fake.created) do
        if fake.under(c, elements.player.layer) and fake.shown(c) then
          local rgb = c.rgb
          if rgb == style.FRAME_COLOURS.player or rgb == style.FRAME_COLOURS.prayer then
            out[#out + 1] = { c.x, c.width }
          elseif c.width == 22 or c.width == 10 then
            out[#out + 1] = { c.x, c.width }
          end
        end
      end
      return out
    end
    assert.are.same({ { 1, 78 }, { 1, 90 } }, fills("flat", false))
    assert.are.same({ { 23, 78 }, { 11, 90 } }, fills("flat", true))
    assert.are.same({ { 79, 22 }, { 91, 10 } }, fills("vertical", false))
    assert.are.same({ { 1, 22 }, { 1, 10 } }, fills("horizontal", true))
    assert.are.same({ { 1, 78 }, { 1, 90 } }, fills("flat", false))
  end)

  it("draws Auto text by what a reversed frame has under it", function()
    local elements = frames()
    local function rgbs(reversed)
      view.setLook(elements, look({ targetColour = 0xffea00, targetReversed = reversed }))
      elements.target.update({ hidden = false, name = "Aviansie", valueText = "6,800 | 60%", fill = 0.6 })
      elements.target.ease(1)
      return { label("Aviansie").rgb, label("6,800 | 60%").rgb }
    end
    assert.are.same({ colour.DARK_TEXT, 0xffffff }, rgbs(false))
    assert.are.same({ 0xffffff, colour.DARK_TEXT }, rgbs(true))
  end)

  it("shows the prayer label over its bar once turned on, dark over a bright fill", function()
    local elements = frames()
    local function shown()
      return fake.find(function(c, d)
        return d.content == "960" and fake.shown(c)
      end)
    end
    assert.is_nil(shown())
    local on = samples.labels({ playerPrayer = { on = true } })
    view.setLook(elements, look({ labels = on, prayerHeight = 14, prayerColour = 0xffea00 }))
    local text = shown()
    assert.are.same({ 23, 14, colour.DARK_TEXT }, { text.y, text.height, text.rgb })
    -- Text taller than its bar stays inside the frame.
    view.setLook(elements, look({ labels = on }))
    text = shown()
    assert.are.same({ 23, 14, 0xffffff }, { text.y, text.height, text.rgb })
  end)

  it("draws Auto text dark over a bright fill only", function()
    local elements = frames()
    view.setLook(elements, look({ targetColour = 0xffea00 }))
    elements.target.update({ hidden = false, name = "Aviansie", valueText = "6,800 | 100%", fill = 1 })
    elements.target.ease(1)
    local function rgb(content)
      return label(content).rgb
    end
    assert.are.same(
      { colour.DARK_TEXT, colour.DARK_TEXT, 0xffffff },
      { rgb("Aviansie"), rgb("6,800 | 100%"), rgb("Jeremy") }
    )
    view.setLook(elements, look({ targetColour = 0xffea00, textColour = "white" }))
    assert.are.equal(0xffffff, rgb("Aviansie"))
  end)

  it("draws Auto text light over a bright fill that a dark texture darkens, and dark again without it", function()
    local elements = frames()
    local on = samples.labels({ playerPrayer = { on = true } })
    local function rgbs(texture)
      local colours = { playerColour = 0xffea00, prayerColour = 0xffea00, labels = on, prayerHeight = 14 }
      colours.barTexture, colours.barTextureStrength = texture, 100
      view.setLook(elements, look(colours))
      return { label("Jeremy").rgb, label("960").rgb }
    end
    assert.are.same({ 0xffffff, 0xffffff }, rgbs("water"))
    assert.are.same({ colour.DARK_TEXT, colour.DARK_TEXT }, rgbs("none"))
  end)

  it("places each label where it is set, aligned to its place, and darkens it once the fill reaches its box", function()
    local elements = frames()
    local moved = samples.labels({ targetName = { place = 6, x = -55 }, targetValue = { colour = "white" } })
    view.setLook(elements, look({ targetColour = 0xffea00, labels = moved }))
    local name = label("Aviansie")
    local origin = elements.target.origin
    assert.are.same({ 49, 1, 140, 36, ui.AlignMode.BOTTOMRIGHT }, {
      name.x - origin.x,
      name.y - origin.y,
      name.width,
      name.height,
      name.alignHorizontal,
    })
    elements.target.update({ hidden = false, name = "Aviansie", valueText = "6,800 | 75%", fill = 0.75 })
    elements.target.ease(1)
    assert.are.same({ 0xffffff, 0xffffff }, { label("Aviansie").rgb, label("6,800 | 75%").rgb })
    elements.target.update({ hidden = false, name = "Aviansie", valueText = "6,800 | 76%", fill = 0.76 })
    elements.target.ease(1)
    assert.are.same({ colour.DARK_TEXT, 0xffffff }, { label("Aviansie").rgb, label("6,800 | 76%").rgb })
  end)

  it("puts the name on the title bar of an outer border, in its colour, until the player moves it", function()
    local elements = frames()
    local titled = { hudBorder = tileborder.OUTER.gilded, titles = "all" }
    -- How far the name's middle is under the bar's top, and its colour.
    local function name(labels)
      titled.labels = labels
      view.setLook(elements, look(titled))
      local shown = label("Jeremy")
      return shown.y - elements.player.origin.y + shown.height / 2, shown.rgb
    end
    local title = look(titled).outers.player.title
    assert.are.same({ title.h / 2 - title.up, title.rgb }, { name() })
    -- One larger than the title bar stays in the middle of it, to within half a pixel.
    local large = name(samples.labels({ playerName = { size = 27 } }))
    assert.is_true(math.abs(large - (title.h / 2 - title.up)) <= 0.5)
    assert.is_true(label("Jeremy").y >= 0)
    assert.is_true(name(samples.labels({ playerName = { place = 6 } })) > 0)
    titled.titles = "boss"
    assert.is_true(name() > 0)
  end)

  it("recolours a frame once as its health changes, not as the bar eases, and never on a steady tick", function()
    local elements = frames()
    local value = samples.byHealth({ { 100, "black" }, { 20, "red" } })
    view.setLook(elements, look({ targetHealthColour = value }))
    local function target(fill)
      elements.target.update({ hidden = false, name = "Aviansie", valueText = "", fill = fill })
    end
    target(0.58)
    local canvas = fake.find(function(c, d)
      return fake.under(c, elements.target.layer) and (d.clears or 0) > 0
    end)
    local clears = canvas.clears
    target(0.4)
    elements.target.ease(0.1)
    elements.target.ease(0.1)
    assert.are.equal(clears + 1, canvas.clears)
    elements.target.ease(1)
    fake.writes = 0
    target(0.4)
    elements.target.ease(0.1)
    assert.are.equal(0, fake.writes)
  end)

  it(
    "draws Auto text dark over bright missing health, and by the lower contrast where it crosses both parts",
    function()
      local elements = frames()
      local function healthy(left)
        local value = samples.byHealth({ { 100, left } }, { { 60, "gold" } })
        view.setLook(elements, look({ targetHealthColour = value }))
      end
      healthy("black")
      local function rgbs(fill)
        elements.target.update({ hidden = false, name = "Aviansie", valueText = "6,800", fill = fill })
        elements.target.ease(1)
        return { label("Aviansie").rgb, label("6,800").rgb }
      end
      assert.are.same({ 0xffffff, colour.DARK_TEXT }, rgbs(0.3))
      assert.are.same({ colour.DARK_TEXT, colour.DARK_TEXT }, rgbs(0))
      healthy("red")
      assert.are.same({ colour.DARK_TEXT, colour.DARK_TEXT }, rgbs(0.05))
    end
  )

  it("hides a label turned off", function()
    local elements = frames()
    view.setLook(elements, look({ labels = samples.labels({ playerValue = { on = false } }) }))
    assert.is_nil(fake.find(function(c, d)
      return d.content == "13.1K | 78%" and fake.shown(c)
    end))
  end)

  it("eases health and prayer to their new fills, and jumps for a new target or a frame just shown", function()
    local elements = frames()
    local function healthWidth(kind)
      return fake.find(function(c, d)
        return fake.under(c, elements[kind].layer) and d.rgb == style.FRAME_COLOURS[kind]
      end).width
    end
    local function prayerWidth()
      return fake.find(function(c, d)
        return fake.under(c, elements.player.layer) and d.rgb == style.FRAME_COLOURS.prayer
      end).width
    end
    local inner = elements.player.bounds.w - 2
    local function at(fill)
      return math.floor(inner * fill)
    end
    local function target(id, fill)
      elements.target.update({ hidden = false, id = id, name = "Aviansie", valueText = "", fill = fill })
    end
    view.setLook(elements, look({ texture = "flat" }))
    elements.player.update({
      hidden = false,
      name = "Jeremy",
      valueText = "",
      fill = 0.5,
      prayerText = "1",
      prayerFill = 0.2,
    })
    assert.are.same({ at(0.78), at(0.9) }, { healthWidth("player"), prayerWidth() })
    elements.player.ease(1)
    assert.are.same({ at(0.5), at(0.2) }, { healthWidth("player"), prayerWidth() })
    fake.writes = 0
    elements.player.ease(0.02)
    assert.are.equal(0, fake.writes)

    target(1, 0.4)
    assert.are.equal(at(0.4), healthWidth("target"))
    target(1, 0.1)
    assert.are.equal(at(0.4), healthWidth("target"))
    target(2, 1)
    assert.are.equal(at(1), healthWidth("target"))
    elements.target.update({ hidden = true })
    target(2, 0.3)
    assert.are.equal(at(0.3), healthWidth("target"))
  end)

  it("draws the game's window border round both unit frames for Game frame, and no edge for None", function()
    local elements = frames()
    local function shownSprites(frame)
      local n = 0
      for _, c in ipairs(fake.created) do
        if fake.under(c, frame.layer) and c.isTiling ~= nil and fake.shown(c) then
          n = n + 1
        end
      end
      return n
    end
    local function edgeShown(frame)
      return fake.find(function(c, d)
        return fake.under(c, frame.layer) and d.rgb == draw.COLOURS.border
      end) ~= nil
    end
    assert.are.same({ 0, true }, { shownSprites(elements.player), edgeShown(elements.player) })
    view.setLook(elements, look({ playerBorder = "game", targetBorder = "game" }))
    assert.are.same({ 8, 8 }, { shownSprites(elements.player), shownSprites(elements.target) })
    view.setLook(elements, look({ playerBorder = "game", targetBorder = tileborder.new(0xffffff, 0, false) }))
    assert.are.equal(8, shownSprites(elements.player))
    assert.are.same({ 0, false }, { shownSprites(elements.target), edgeShown(elements.target) })
  end)
end)
