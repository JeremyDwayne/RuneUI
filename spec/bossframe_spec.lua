local fake = require("spec/support/fake_ui")
local samples = require("spec/support/samples")
local bossicons = require("src/data/bossicons")
local bossmodel = require("src/track/bossmodel")
local fillbar = require("src/ui/fillbar")
local tileborder = require("src/settings/tileborder")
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
  out.lines, out.bars, out.icons = {}, {}, {}
  for field, value in pairs(fields or {}) do
    out[field] = value
  end
  return out
end

-- The frame in the default look with changes, with the tooltip its icons show, and show(health, fields) to draw those
-- reads, which returns what update does.
local function boss(changes)
  local root = fake.component()
  local tip = view.tooltip(root)
  local frame = view.bossFrame(root, tip, function(sprite)
    return bossicons.NAMES[sprite] or {}
  end)
  frame.setLook(look(changes))
  local model = bossmodel.create()
  return frame,
    function(health, fields)
      return frame.update(model.update(health and reads(health, fields) or nil, "short"))
    end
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
    show(500, { icons = eight, lines = { "Enrage: 120%", "Phase: 3" } })
    assert.is_true(icons()[8].y > icons()[1].y and frame.bounds.h > short)
    assert.is_true(fake.shown(label("Enrage: 120%")) and fake.shown(label("Phase: 3")))
    show(500)
    assert.are.equal(0, #icons())
    assert.is_nil(label("Phase: 3"))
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
      { icons = { { sprite = POISON } }, lines = { "Phase: 3" }, bars = { { text = "9s", value = 1, max = 0 } } }
    fields.second = { name = "Vorkath", colour = RED, value = 300, max = 1000 }
    local frame, show = boss()
    show(500, fields)
    for _, size in ipairs({ { 10, 4, 18 }, { 420, 60, 56 }, { 4000, 2000, 27 } }) do
      for _, border in ipairs({ "game", thick, tileborder.HUD.rounded }) do
        local changes = { bossWidth = size[1], bossHeight = size[2], bossIcon = size[3], bossBorder = border }
        assert.is_true(frame.setLook(look(changes)) or border ~= "game")
        assert.are.same({ size[1], size[2] }, { frame.bounds.w, frame.bounds.first.h })
        for _, c in ipairs(fake.created) do
          assert.is_true((c.width or 0) >= 0 and (c.height or 0) >= 0, table.concat(size, " by "))
        end
      end
    end
  end)

  it("writes nothing while the boss stays as it is", function()
    local frame, show = boss()
    local fields = { icons = { { sprite = next(bossicons.MAGES) }, { sprite = POISON, label = "3" } } }
    fields.lines, fields.bars = { "Phase: 3" }, { { text = "Anima: 40%", value = 40, max = 100, colour = GREY } }
    fields.second = { name = "Vorkath", colour = RED, value = 300, max = 1000 }
    show(500, fields)
    fake.writes = 0
    assert.is_false(show(500, fields))
    frame.ease(0.02)
    assert.are.equal(0, fake.writes)
    show(nil)
    fake.writes = 0
    show(nil)
    frame.ease(0.02)
    assert.are.equal(0, fake.writes)
  end)
end)
