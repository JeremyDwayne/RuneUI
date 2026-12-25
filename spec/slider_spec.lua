local fake = require("spec/support/fake_ui")
local draw = require("src/ui/draw")
local grab = require("src/ui/grab")
local mouse = require("spec/support/mouse")
local slider = require("src/ui/slider")

local LIMITS = { min = 50, max = 200, step = 5 }

describe("slider", function()
  local made, picked, box

  -- Draws a frame, which moves what the mouse holds.
  local function frame()
    grab.follow()
  end

  -- Presses the middle of the handle as it is at 100, and moves it by dx, a percent a pixel.
  local function pull(dx)
    local x = 20 + slider.W - 105
    mouse.pull(x, 20, x + dx, 90, frame)
  end

  before_each(function()
    fake.reset()
    local root = fake.component()
    root:SetSize(800, 600)
    local window = draw.new(ui.Layer, root)
    draw.pos(window, 20, 10)
    draw.size(window, 300, 40)
    picked = {}
    made = slider.withBox(window, 0, 0, LIMITS, function(n)
      picked[#picked + 1] = n
      made.show(n)
    end)
    made.show(100)
    box = fake.find(function(c)
      return fake.hasHook(c, "ONCONTENTCHANGED")
    end)
  end)

  it("shows the percent of a drag in steps, and picks it once on release", function()
    pull(39)
    assert.are.same({ "140%", {} }, { box.content, picked })
    mouse.up()
    assert.are.same({ "140%", { 140 } }, { box.content, picked })
  end)

  it("stops at both ends, however far the cursor goes", function()
    pull(600)
    mouse.up()
    pull(-120)
    mouse.up()
    assert.are.same({ 200, 50 }, picked)
  end)

  it("takes the handle to a press beside it, and leaves it there without a move", function()
    mouse.pull(20 + slider.W - 6, 20, 20 + slider.W - 6, 20, frame)
    mouse.up()
    assert.are.same({ 200 }, picked)
  end)

  it("puts the percent back on Escape, and picks nothing", function()
    pull(39)
    assert.is_true(grab.cancel())
    mouse.up()
    assert.are.same({ "100%", {} }, { box.content, picked })
  end)

  it("takes a typed percent with or without its sign, and leaves the sign alone while typing goes on", function()
    local results = ui.InputFieldActionResult
    fake.hook(box, "ONCONTENTCHANGED", results.CONTENT_CHANGE, "125")
    -- The page can also show it on the next frame.
    made.show(125)
    assert.are.same({ { 125 }, "125" }, { picked, box.content })
    fake.hook(box, "ONCONTENTCHANGED", results.SUBMIT, "125")
    assert.are.equal("125%", box.content)
    fake.hook(box, "ONCONTENTCHANGED", results.CONTENT_CHANGE, "80%")
    assert.are.same({ 125, 80 }, picked)
  end)

  it("frees what it built over the window as it closes, letting go of a drag", function()
    pull(39)
    made.close()
    assert.are.same({ {}, nil }, { picked, draw.held })
  end)
end)
