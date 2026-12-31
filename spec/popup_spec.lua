local fake = require("spec/support/fake_ui")
local draw = require("src/ui/draw")
local popup = require("src/ui/popup")

describe("popup", function()
  it("opens at a point, under a box, or over it with no room below, and stays on the screen", function()
    local function placed(at)
      return { popup.place(at, 200, 100, 1000, 800) }
    end
    assert.are.same({ 300, 400 }, placed({ x = 300, y = 400 }))
    assert.are.same({ 800, 700 }, placed({ x = 990, y = 790 }))
    assert.are.same({ 300, 440 }, placed({ x = 300, y = 400, h = 40 }))
    assert.are.same({ 0, 650 }, placed({ x = -20, y = 750, h = 40 }))
    assert.are.same({ 300, 700 }, placed({ x = 300, y = 90, h = 700 }))
  end)

  it("keeps the top left of one larger than the screen on it, until it is dragged to show the other end", function()
    local function placed(at)
      return { popup.place(at, 200, 100, 150, 80) }
    end
    assert.are.same({ 0, 0 }, placed({ x = 50, y = 50 }))
    assert.are.same({ -30, -10 }, placed({ x = -30, y = -10 }))
    assert.are.same({ -50, -20 }, placed({ x = -900, y = -900 }))
  end)

  it("stays inside a layer smaller than the game window, in its middle or over a box low on it", function()
    local screen = fake.component()
    screen:SetSize(1920, 1080)
    local p = popup.create(draw.new(ui.Layer, screen), 0, 0, nil, { w = 1000, h = 600 })
    p.open()
    assert.are.same({ 400, 250 }, { p.place(nil, 200, 100) })
    assert.are.same({ 800, 440 }, { p.place({ x = 900, y = 540, h = 40 }, 200, 100) })
  end)

  it("closes as the game window it spans gets another size", function()
    local screen = fake.component()
    screen:SetSize(1920, 1080)
    local p = popup.create(screen, 0, 0)
    p.open()
    p.place({ x = 1700, y = 900 }, 200, 100)
    draw.resized()
    assert.are.same({ false, 0 }, { p.isOpen(), fake.live(screen) })
  end)

  it("tells what is in it that it closes while that is still there, to put back what is held", function()
    local root, there = fake.component(), nil
    local p = popup.create(root, 0, 0, function()
      there = fake.live(root) > 0
    end)
    p.open()
    p.close()
    assert.are.same({ true, 0 }, { there, fake.live(root) })
  end)
end)
