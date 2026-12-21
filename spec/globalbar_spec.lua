local fake = require("spec/support/fake_ui")
local samples = require("spec/support/samples")
local bardefs = require("src/bardefs")
local draw = require("src/draw")
local globalbar = require("src/globalbar")

describe("globalbar", function()
  before_each(fake.reset)

  it("fills once over the global cooldown, hides after and keeps its place", function()
    local bar = globalbar.create(fake.component())
    bar.show()
    local track, gold
    for _, c in ipairs(fake.created) do
      if c.parent == bar.layer then
        track = track or c.rgb == draw.COLOURS.border and c or nil
        gold = gold or c.rgb == bardefs.GOLD and c or nil
      end
    end
    local inner = bar.bounds.w - 2
    assert.is_false(fake.shown(gold))
    fake.writes = 0
    bar.step(0.3)
    assert.are.equal(0, fake.writes)
    bar.setGlobal(0, 1.8, 1.8)
    assert.are.same({ true, bar.bounds.w, 0 }, { fake.shown(gold), track.width, gold.width })
    bar.step(0.6)
    assert.are.equal(math.floor(inner / 3 + 0.5), gold.width)
    fake.writes = 0
    bar.step(0.6)
    assert.are.equal(0, fake.writes)
    bar.setGlobal(0, 1.2, 1.8)
    assert.are.equal(math.floor(inner / 3 + 0.5), gold.width, "the next tick carries on where the last left off")
    bar.setGlobal(0.6, 0.6, 1.8)
    assert.are.equal(inner, gold.width)
    bar.setGlobal(0, nil)
    assert.are.same({ false, 278, 3 }, { fake.shown(gold), bar.bounds.w, bar.bounds.h })
  end)

  it("cuts the strip at each of the global cooldown's two ticks with a dark notch over the fill", function()
    local bar = globalbar.create(fake.component())
    bar.show()
    bar.setLook(samples.look(nil, { globalbar = { height = 5 } }))
    local notches = {}
    for _, c in ipairs(fake.created) do
      if c.parent == bar.layer and c.width == 1 then
        notches[#notches + 1] = c
      end
    end
    assert.are.same({ false, false }, { fake.shown(notches[1]), fake.shown(notches[2]) })
    bar.setGlobal(0, 1.8, 1.8)
    local w = bar.bounds.w
    assert.are.same({ w // 3, w * 2 // 3, 5 }, { notches[1].x, notches[2].x, notches[1].height })
    assert.is_true(fake.shown(notches[2]))
  end)

  it("stays hidden through a global cooldown while concealed", function()
    local bar = globalbar.create(fake.component())
    assert.is_true(bar.conceal(false))
    bar.setGlobal(0, 1.8, 1.8)
    assert.are.same({ true, 0 }, { bar.layer.hidden, bar.bounds.h })
    bar.setLook(samples.look(nil, { globalbar = { height = 9 } }))
    assert.is_true(bar.show())
    assert.are.equal(9, bar.bounds.h)
  end)
end)
