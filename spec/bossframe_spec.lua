local fake = require("spec/support/fake_ui")
local samples = require("spec/support/samples")
local bossicons = require("src/data/bossicons")
local bossmodel = require("src/track/bossmodel")
local colour = require("src/lib/colour")
local draw = require("src/ui/draw")
local fillbar = require("src/ui/fillbar")
local outerborder = require("src/settings/outerborder")
local textfit = require("src/lib/textfit")
local tileborder = require("src/settings/tileborder")
local util = require("src/lib/util")
local view = require("src/elements/view")

local look = samples.look
local label = samples.label
local GREEN, RED, GREY = 0x0a9900, 0x991100, 0x303030
local TRAIL = 0x8e1b12
local POISON = id.Sprite.DEBUFF_ICON_POISONED
local BUBBLE = id.Sprite.ORTHEN_BOSS_ICON_BUFF_SIPHONED_ENERGY

-- What src/game/bossbar reads for a boss at health of 1,000, with fields changed.
local function reads(health, fields)
  local none = { value = 0, max = 0 }
  local out = { struct = 5, secondary = none, shield = none }
  out.health = { value = health, max = 1000, colour = GREEN }
  out.main = { name = "Zamorak", marks = { 0.75, 0.25 } }
  out.bars, out.icons = {}, {}
  for field, value in pairs(fields or {}) do
    out[field] = value
  end
  return out
end

-- The frame in the default look with changes, at scale, 1 for nil, and show(health, fields, format) to draw those reads
-- with the lifepoints in format, "short" for nil, and timer, nil for none, which returns what update does.
local function boss(changes, scale)
  local root = fake.component()
  draw.scale(root, scale or 1)
  local tip = view.tooltip(root)
  local frame = view.bossFrame(root, tip, function(sprite)
    return bossicons.NAMES[sprite] or {}
  end)
  frame.setLook(look(changes))
  local model = bossmodel.create()
  return frame,
    function(health, fields, format, timer)
      return frame.update(model.update(health and reads(health, fields) or nil, format or "short", timer))
    end
end

-- The default labels with changes, { [id] = { [field] = value } }.
local function labelled(changes)
  local out = {}
  for id, setting in pairs(look().labels) do
    out[id] = util.copy(setting)
    for field, value in pairs(changes[id] or {}) do
      out[id][field] = value
    end
  end
  return out
end

-- The shown rectangle in rgb, or nil.
local function filled(rgb)
  return fake.find(function(c, d)
    return d.rgb == rgb and d.content == nil and (c.width or 0) > 0
  end)
end

-- Every shown icon, by its place in the row.
local function icons()
  local out = {}
  fake.find(function(_, d)
    if d.sprite == POISON or d.sprite == BUBBLE then
      out[#out + 1] = d
    end
  end)
  return out
end

describe("bossframe", function()
  before_each(fake.reset)

  it("shows a boss's name and health, and nothing once it is gone", function()
    local frame, show = boss()
    show(580)
    assert.is_true(fake.shown(label("Zamorak")) and fake.shown(label("580 | 58%")))
    assert.are.same({ 300, 40 }, { frame.bounds.w, frame.bounds.h })
    show(nil)
    assert.is_nil(label("Zamorak"))
  end)

  it("fills the bar in the game's colours whatever the other frames take", function()
    local _, show = boss({ texture = "flat", targetColour = "gold", playerColour = "gold" })
    show(500)
    assert.are.equal(149, filled(GREEN).width)
    local health = { value = 500, max = 1000, colour = RED }
    show(500, { health = health, main = { name = "Zamorak", missing = GREY } })
    assert.is_nil(filled(GREEN))
    assert.are.equal(149, filled(RED).width)
    assert.are.equal(298, filled(GREY).width)
  end)

  it("marks where phases start, white ahead and grey once passed", function()
    local _, show = boss()
    show(500)
    -- The colours of the notches at the bar's top from the left.
    local function notches()
      local canvas = fake.find(function(_, d)
        return d.rects ~= nil and #d.rects == 8
      end)
      local out = {}
      for i = 2, 8, 4 do
        out[#out + 1] = canvas.rects[i].rgba
      end
      return out
    end
    assert.are.same({ 0x8a8a8aff, 0xffffffff }, notches())
    show(800)
    assert.are.same({ 0xffffffff, 0xffffffff }, notches())
    -- A shield fills the bar, and the marks still stand for the boss's own health.
    show(500, { shield = { value = 1, max = 10 } })
    assert.are.same({ 0x8a8a8aff, 0xffffffff }, notches())
  end)

  it("drops at once for damage with a trail that eases after it, but not as another value fills the bar", function()
    local frame, show = boss({ texture = "flat" })
    show(1000)
    show(500)
    assert.are.same({ 149, 298 }, { filled(GREEN).width, filled(TRAIL).width })
    frame.ease(fillbar.EASE / 2)
    local eased = filled(TRAIL).width
    assert.is_true(eased > 149 and eased < 298)
    frame.ease(fillbar.EASE)
    assert.are.equal(149, filled(TRAIL).width)
    show(500, { shield = { value = 10, max = 100 } })
    assert.is_true(filled(GREEN).width == filled(TRAIL).width and filled(GREEN).width < 32)
  end)

  it("puts a second boss and extra bars under it, without moving its place", function()
    local frame, show = boss()
    show(500)
    local second = { name = "Vorkath", colour = RED, value = 300, max = 1000 }
    assert.is_true(
      show(500, { second = second, bars = { { text = "Anima: 40%", value = 40, max = 100, colour = GREY } } })
    )
    assert.are.equal("300 | 30%", label("300 | 30%").content)
    assert.are.equal("Anima: 40%", label("Anima: 40%").content)
    assert.is_true(frame.bounds.h > 40 + 18)
    assert.are.same({ 0, 0, 300, 40 }, {
      frame.bounds.first.x,
      frame.bounds.first.y,
      frame.bounds.first.w,
      frame.bounds.first.h,
    })
    -- They stay under the boss's own bar as it makes room for a text over it.
    local function under(text)
      return fake.place(label(text)).y - frame.origin.y
    end
    local anima, vorkath = under("Anima: 40%"), under("300 | 30%")
    frame.setLook(look({ labels = labelled({ bossName = { outside = true, place = 2 } }) }))
    assert.is_true(frame.origin.y > 0)
    assert.are.same({ anima, vorkath }, { under("Anima: 40%"), under("300 | 30%") })
    frame.setLook(look())
    show(500)
    assert.is_nil(label("Vorkath"))
    assert.is_nil(label("Anima: 40%"))
    assert.are.equal(40, frame.bounds.h)
  end)

  it("lists the icons at the left, on as many lines as the text at the right leaves them", function()
    local frame, show = boss()
    local eight = {}
    for i = 1, 8 do
      eight[i] = { sprite = POISON }
    end
    show(500, { icons = eight })
    assert.are.equal(8, #icons())
    assert.are.equal(icons()[1].y, icons()[8].y)
    local short = frame.bounds.h
    show(500, { icons = eight, phase = "Phase: 3", enrage = "Enrage: 120%" })
    assert.is_true(icons()[8].y > icons()[1].y and frame.bounds.h > short)
    assert.is_true(fake.shown(label("Enrage: 120%")) and fake.shown(label("Phase: 3")))
    show(500)
    assert.are.equal(0, #icons())
    assert.is_nil(label("Phase: 3"))
  end)

  it("spaces the icons as set, fewer going in a line as they spread", function()
    local eight = {}
    for i = 1, 8 do
      eight[i] = { sprite = POISON }
    end
    local function placed(gap)
      fake.reset()
      local _, show = boss({ bossIconGap = gap })
      show(500, { icons = eight })
      local all = icons()
      return all[2].x - all[1].x, all[8].y > all[1].y
    end
    local step = placed(2)
    assert.are.same({ step - 2, false }, { placed(0) })
    assert.are.same({ step + 18, true }, { placed(20) })
  end)

  it("numbers the icons that came in an order, and writes stacks on those with some", function()
    local _, show = boss()
    local mage = next(bossicons.MAGES)
    show(500, { icons = { { sprite = mage }, { sprite = BUBBLE, label = "12" } } })
    assert.is_true(fake.shown(label("1")) and fake.shown(label("12")))
    show(500, { icons = { { sprite = BUBBLE } } })
    assert.is_nil(label("1"))
    assert.is_nil(label("12"))
  end)

  it("puts each text and the icons where they are set, making room round the bar without moving it", function()
    local frame, show = boss({
      bossIconPlace = "top2",
      labels = labelled({
        bossName = { outside = true, place = 4 },
        bossPhase = { place = 2, align = "left", size = 20, colour = 0x123456 },
        bossEnrage = { place = 2, x = 5, y = -7 },
      }),
    })
    show(500, { icons = { { sprite = POISON } }, phase = "Phase: 3", enrage = "Enrage: 120%" })
    local origin, first = frame.origin, frame.bounds.first
    assert.are.same({ 0, 0, 300, 40 }, { first.x, first.y, first.w, first.h })
    assert.is_true(frame.bounds.x < 0 and frame.bounds.y < 0)
    -- The boss's own bar is the first part on the frame.
    local bar = fake.find(function(_, d)
      return d.parent == frame.layer
    end)
    assert.are.same({ origin.x, origin.y, 300, 40 }, { bar.x, bar.y, bar.width, bar.height })
    local name, phase, enrage = label("Zamorak"), label("Phase: 3"), label("Enrage: 120%")
    assert.is_true(name.x + name.width < origin.x)
    -- Aligned to the bar.
    assert.are.same({ ui.AlignMode.BOTTOMRIGHT, ui.AlignMode.TOPLEFT }, { name.alignHorizontal, phase.alignHorizontal })
    assert.is_true(enrage.x + enrage.width <= frame.layer.width)
    assert.are.same({ origin.x, 0x123456 }, { phase.x, phase.rgb })
    assert.is_true(phase.y + phase.height < origin.y and phase.height > enrage.height)
    assert.are.equal(origin.x + 300 + 5, enrage.x + enrage.width)
    assert.are.equal(origin.y - 3 - 7, enrage.y + enrage.height)
    local icon = icons()[1]
    assert.is_true(math.abs(origin.x + 150 - (icon.x + icon.width / 2)) <= 1 and icon.y < phase.y)
    assert.is_true(fake.shown(label("500 | 50%")))
  end)

  it("shows the kill timer right of the bar in the game's colour, also once the boss is dead", function()
    local frame, show = boss()
    show(500, nil, nil, { text = "01:24", rgb = 0xffffff })
    local timer = label("01:24")
    assert.is_true(timer.x >= frame.origin.x + 300)
    assert.are.equal(0xffffff, timer.rgb)
    local x, middle = timer.x, timer.y + timer.height / 2
    assert.is_true(math.abs(frame.origin.y + 20 - middle) <= 1)
    show(nil, nil, nil, { text = "01:25", rgb = 0x00ff00 })
    timer = label("01:25")
    assert.are.same({ x, 0x00ff00, nil }, { timer.x, timer.rgb, label("Zamorak") })
    frame.setLook(look({ labels = labelled({ bossTimer = { colour = 0x123456 } }) }))
    assert.are.equal(0x123456, label("01:25").rgb)
    show(nil)
    assert.is_false(fake.shown(timer))
  end)

  it("puts the name and the kill timer on the title bar of its outer border, and what is round it past that", function()
    local frame, show = boss()
    local titled = look({ hudBorder = tileborder.OUTER.window, titles = "boss" })
    local title = titled.outers.boss.title
    show(500, { phase = "Phase: 3" }, nil, { text = "01:24", rgb = 0xffffff })
    local under = label("Phase: 3").y - frame.origin.y
    frame.setLook(titled)
    for _, text in ipairs({ "Zamorak", "01:24" }) do
      local shown = label(text)
      assert.are.equal(title.h / 2 - title.up, shown.y - frame.origin.y + shown.height / 2, text)
    end
    assert.is_true(label("01:24").x + label("01:24").width < frame.origin.x + 300)
    assert.are.equal(under + outerborder.reach(tileborder.OUTER.window).foot, label("Phase: 3").y - frame.origin.y)
  end)

  it("draws the icons as the game does, with nothing round or behind them, until they have a look", function()
    local _, show = boss()
    show(500, { icons = { { sprite = POISON } } })
    local icon, seen = icons()[1], 0
    fake.find(function(c, d)
      -- What fills a rectangle as big as the icon in the icon's own place, seen or not.
      if fake.shown(c) and d.rgb and d.content == nil and d.width == icon.width and d.height == icon.height then
        seen = seen + (d.alpha or 1)
      end
    end)
    assert.are.same({ 27, 0 }, { icon.width, seen })
  end)

  it("draws the icons in a background and border of their own, and their texts where they are set", function()
    local blue = tileborder.new(0x0000ff, 3, true, false)
    local frame, show = boss({ bossIconBackground = 0x112233, bossIconBorder = blue })
    show(500, { icons = { { sprite = next(bossicons.MAGES) }, { sprite = BUBBLE, label = "12" } } })
    assert.are.equal(27 + 2 * 3, filled(0x0000ff).width)
    assert.is_not_nil(filled(0x112233))
    assert.is_true(fake.shown(label("1")) and fake.shown(label("12")))
    frame.setLook(look({ labels = labelled({ bossStacks = { size = 15, colour = 0x123456 } }) }))
    assert.are.same({ "MUSEO_SANS_15PT_BOLD", 0x123456 }, { label("12").font, label("12").rgb })
    frame.setLook(look({ labels = labelled({ bossStacks = { on = false } }) }))
    assert.is_true(fake.shown(label("1")))
    assert.is_nil(label("12"))
    frame.setLook(look({ labels = labelled({ bossOrder = { on = false } }) }))
    assert.is_nil(label("1"))
  end)

  it("boxes the order number in its background and border, on the icon and outside it", function()
    local frame, show = boss()
    show(500, { icons = { { sprite = next(bossicons.MAGES) } } })
    -- The box in changes, with the order number's label settings: how far it is from the icon, its side, and what is
    -- painted on it, first the face, then the line. Then the number's own colour.
    local function box(order, changes)
      changes = changes or {}
      changes.labels = labelled({ bossOrder = order })
      frame.setLook(look(changes))
      local number = label("1")
      local canvas = fake.find(function(c, d)
        return d.parent == fake.parentOf(number) and d.rects and fake.shown(c) and c.x == number.x and c.y == number.y
      end)
      local face, line = canvas.rects[1], canvas.rects[2]
      assert.are.same({ canvas.width, canvas.height }, { number.width, number.height })
      local at, reach = fake.place(canvas), order.outside and draw.FLOAT or { x = 0, y = 0 }
      local place = { x = at.x - reach.x, y = at.y - reach.y }
      return { canvas.width, face.x, face.w, face.rgba, line and line.rgba }, number.rgb, place
    end
    local black, white, blue = 0x000000FF, 0xFFFFFFFF, 0x0000FFFF
    local usual = { 12, 1, 10, black, white }
    local got, _, first = box({})
    assert.are.same(usual, got)
    local _, _, last = box({ place = 9 })
    assert.are.same({ 15, 15 }, { last.x - first.x, last.y - first.y })
    local outside, _, under = box({ outside = true, place = 8 })
    assert.are.same(usual, outside)
    assert.are.same({ first.x + (27 - 12) // 2, true }, { under.x, under.y >= first.y + 27 })
    local _, _, left = box({ outside = true, place = 4 })
    assert.is_true(left.x + 12 <= first.x)
    local thick = { bossOrderBorder = tileborder.new(0x0000ff, 3, true, false), bossOrderBackground = 0xffffff }
    thick.textColour = "auto"
    local own, rgb = box({}, thick)
    assert.are.same({ 16, 3, 10, white, blue }, own)
    assert.are.equal(colour.DARK_TEXT, rgb)
    thick.bossOrderBackground = colour.with(0xffffff, 40)
    assert.are_not.equal(colour.DARK_TEXT, select(2, box({}, thick)))
    thick.bossOrderBackground = 0xffffff
    assert.are.equal(0x123456, select(2, box({ colour = 0x123456 }, thick)))
    local bare = { bossOrderBorder = tileborder.NONE, bossOrderBackground = colour.with(0x000000, 0) }
    assert.are.same({ 10, 0, 10, 0x00000000 }, (box({}, bare)))
  end)

  it("makes room for a box wider than its icon", function()
    local frame, show = boss()
    show(500, { icons = { { sprite = next(bossicons.MAGES) } } })
    for place = 1, 9 do
      frame.setLook(look({
        bossIcon = 18,
        bossOrderBorder = tileborder.new(0xffffff, 8, false, true),
        labels = labelled({ bossOrder = { place = place, size = 27 } }),
      }))
      local number, layer = label("1"), frame.layer
      assert.is_true(number.x >= 0 and number.y >= 0)
      assert.is_true(number.x + number.width <= layer.width and number.y + number.height <= layer.height)
    end
  end)

  it("makes room for labels as tall as an icon that its border takes in, at any HUD scale", function()
    local border = tileborder.new(0xffffff, 8, false, false)
    for _, scale in ipairs({ 1, 1.25, 2 }) do
      fake.reset()
      local frame, show = boss(nil, scale)
      show(500, { icons = { { sprite = next(bossicons.MAGES), label = "7" } } })
      for place = 1, 9 do
        local at = { place = place, size = 16 }
        local labelsNow = labelled({ bossOrder = at, bossStacks = at })
        frame.setLook(look({ bossIcon = 18, bossIconBorder = border, labels = labelsNow }))
        for _, text in ipairs({ "1", "7" }) do
          local c = label(text)
          assert.is_true(c.y >= 0 and c.y + c.height <= frame.layer.height)
        end
      end
    end
  end)

  it("places order numbers and a short line of icons on whole pixels", function()
    local frame, show = boss()
    show(500, { icons = { { sprite = next(bossicons.MAGES) }, { sprite = POISON }, { sprite = POISON } } })
    for place = 1, 9 do
      for _, outside in ipairs({ true, false }) do
        frame.setLook(look({
          bossIconPlace = "bottom2",
          bossIconPer = 2,
          labels = labelled({ bossOrder = { place = place, outside = outside } }),
        }))
        fake.find(function(c)
          assert.are.same({ 0, 0 }, { (c.x or 0) % 1, (c.y or 0) % 1 })
        end)
      end
    end
  end)

  it("keeps what is beside a number where it is as the number gets shorter", function()
    local frame, show = boss({ labels = labelled({ bossValue = { outside = true, place = 6 } }) })
    show(1000, { icons = { { sprite = POISON } } })
    local shown = look({
      bossIconPlace = "right2",
      font = "verdana",
      labels = labelled({ bossValue = { outside = true, place = 6 } }),
    })
    frame.setLook(shown)
    local wide = textfit.numberWidth("1,000 | 100%", 13, "verdana")
    assert.is_true(label("1,000 | 100%").width >= wide)
    local x = icons()[1].x
    local function shownAt(health, format)
      local moved = show(health, { icons = { { sprite = POISON } } }, format)
      return moved, icons()[1].x
    end
    assert.are.same({ false, x }, { shownAt(9) })
    -- The look is made again as the player swaps weapon.
    frame.setLook(util.copy(shown))
    assert.are.same({ false, x }, { shownAt(9) })
    local percent = select(2, shownAt(9, "percent"))
    assert.is_true(percent < x)
    -- A smaller size takes less room at once.
    shown.labels = labelled({ bossValue = { outside = true, place = 6, size = 9 } })
    frame.setLook(shown)
    assert.is_true(icons()[1].x < percent)
  end)

  it("says that it moved when the bar alone changes size", function()
    local frame, show = boss({ bossIconPlace = "left1", bossIconPer = 1 })
    show(500, { icons = { { sprite = POISON }, { sprite = POISON }, { sprite = POISON } } })
    local was = frame.bounds.h
    assert.is_true(frame.setLook(look({ bossIconPlace = "left1", bossIconPer = 1, bossHeight = 60 })))
    assert.are.equal(was, frame.bounds.h)
  end)

  it("says what an icon is in its tooltip", function()
    local _, show = boss()
    show(500, { icons = { { sprite = POISON, label = "3" } } })
    local edge = fake.find(function(_, d)
      return d.hooks.ONMOUSEOVER ~= nil
    end)
    fake.hook(edge, "ONMOUSEOVER")
    assert.is_true(fake.shown(label("Delirium")))
    show(500)
    assert.is_nil(label("Delirium"))
  end)

  it("takes the size, border and icon size it is given, and draws in any of them", function()
    local thick = tileborder.new(0xffffff, 8, true, false)
    local fields =
      { icons = { { sprite = POISON } }, phase = "Phase: 3", bars = { { text = "9s", value = 1, max = 0 } } }
    fields.second = { name = "Vorkath", colour = RED, value = 300, max = 1000 }
    local frame, show = boss()
    show(500, fields)
    for _, size in ipairs({ { 10, 4, 18 }, { 420, 60, 56 }, { 4000, 2000, 27 } }) do
      for _, border in ipairs({ "game", thick, tileborder.HUD.rounded }) do
        local changes = { bossWidth = size[1], bossHeight = size[2], bossIcon = size[3], bossBorder = border }
        assert.is_true(frame.setLook(look(changes)) or border ~= "game")
        assert.are.same({ size[1], size[2] }, { frame.bounds.first.w, frame.bounds.first.h })
        for _, c in ipairs(fake.created) do
          assert.is_true((c.width or 0) >= 0 and (c.height or 0) >= 0, table.concat(size, " by "))
        end
      end
    end
  end)

  it("has its outer border round the bars alone, and away while only the timer shows", function()
    local outer = { hudBorder = tileborder.OUTER.gilded, titles = "boss" }
    local frame, show = boss(outer)
    local timer = { text = "01:24", rgb = 0xffffff }
    show(500, nil, nil, timer)
    local one = frame.framed.h
    assert.are.same({ frame.width(), false }, { frame.framed.w, frame.bare })
    assert.is_true(show(500, { second = { name = "Vorkath", colour = RED, value = 300, max = 1000 } }, nil, timer))
    assert.is_true(frame.framed.h > one)
    assert.is_true(show(nil, nil, nil, timer))
    assert.is_true(frame.bare)
  end)

  it("makes room for a timer nudged off its title bar or larger than that", function()
    local timer = { text = "01:24", rgb = 0xffffff }
    for _, nudge in ipairs({ { 0, 0, 12 }, { 60, 0, 12 }, { 0, -70, 12 }, { 0, 0, 27 } }) do
      fake.reset()
      local labels = labelled({ bossTimer = { x = nudge[1], y = nudge[2], size = nudge[3] } })
      local frame, show = boss({ hudBorder = tileborder.OUTER.gilded, titles = "boss", labels = labels })
      show(500, nil, nil, timer)
      local text = label("01:24")
      assert.is_true(text.y >= 0 and text.x + text.width <= frame.layer.width, table.concat(nudge, ","))
      assert.is_true(text.height >= nudge[3])
    end
  end)

  it("writes nothing while the boss stays as it is", function()
    local round = labelled({
      bossName = { outside = true, place = 6 },
      bossPhase = { outside = false, place = 5 },
      bossStacks = { outside = true, place = 8 },
      bossOrder = { outside = true, place = 2 },
    })
    for _, changes in ipairs({ {}, { bossIconPlace = "left2", labels = round } }) do
      local frame, show = boss(changes)
      local fields = { icons = { { sprite = next(bossicons.MAGES) }, { sprite = POISON, label = "3" } } }
      fields.phase, fields.bars = "Phase: 3", { { text = "Anima: 40%", value = 40, max = 100, colour = GREY } }
      fields.second = { name = "Vorkath", colour = RED, value = 300, max = 1000 }
      local timer = { text = "01:24", rgb = 0xffffff }
      show(500, fields, nil, timer)
      fake.writes = 0
      assert.is_false(show(500, fields, nil, timer))
      frame.ease(0.02)
      assert.are.equal(0, fake.writes)
      show(nil)
      fake.writes = 0
      show(nil)
      frame.ease(0.02)
      assert.are.equal(0, fake.writes)
    end
  end)
end)
