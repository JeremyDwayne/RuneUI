local fake = require("spec/support/fake_ui")
local samples = require("spec/support/samples")
local bardefs = require("src/settings/bardefs")
local draw = require("src/ui/draw")
local globalbar = require("src/elements/globalbar")

describe("globalbar", function()
  before_each(fake.reset)

  -- The strip's segments and fills, left to right.
  local function parts(bar)
    local tracks, fills = {}, {}
    for _, c in ipairs(fake.created) do
      if c.parent == bar.layer then
        local list = c.rgb == bardefs.GOLD and fills or c.rgb == draw.COLOURS.border and tracks or nil
        if list ~= nil then
          list[#list + 1] = c
        end
      end
    end
    return tracks, fills
  end

  local function widths(list)
    return { list[1].width, list[2].width, list[3].width }
  end

  it("fills one segment over each server tick of the global cooldown, hides after and keeps its place", function()
    local bar = globalbar.create(fake.component())
    bar.show()
    local tracks, fills = parts(bar)
    local inner = tracks[1].width - 2
    assert.is_false(fake.shown(fills[1]))
    fake.writes = 0
    bar.step(0.3)
    assert.are.equal(0, fake.writes)
    bar.setGlobal(0, 1.8, 1.8)
    assert.are.same({ true, 0, 0, 0 }, { fake.shown(fills[3]), fills[1].width, fills[2].width, fills[3].width })
    bar.step(0.3)
    assert.are.same({ math.floor(inner / 2 + 0.5), 0, 0 }, widths(fills))
    fake.writes = 0
    bar.step(0.3)
    assert.are.equal(0, fake.writes)
    bar.setGlobal(0, 1.2, 1.8)
    assert.are.same({ inner, 0, 0 }, widths(fills), "the next tick carries on where the last left off")
    bar.setGlobal(0.6, 0.6, 1.8)
    assert.are.same({ inner, tracks[2].width - 2, tracks[3].width - 2 }, widths(fills))
    bar.setGlobal(0, nil)
    assert.are.same({ false, 278, 4 }, { fake.shown(fills[1]), bar.bounds.w, bar.bounds.h })
  end)

  it("splits the strip into three segments with a gap between each, spanning its width", function()
    local bar = globalbar.create(fake.component())
    bar.setLook(samples.look(nil, { globalbar = { height = 5 } }))
    local tracks = parts(bar)
    local last = tracks[3]
    assert.are.same({ 0, tracks[1].width + 2, 5 }, { tracks[1].x, tracks[2].x, tracks[2].height })
    assert.are.equal(bar.bounds.w, last.x + last.width)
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
