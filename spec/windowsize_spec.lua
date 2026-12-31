-- The size of the options window: what its bottom corners do, and the lists that a window of one column folds into.
local fake = require("spec/support/fake_ui")
local mouse = require("spec/support/mouse")
local popupwindow = require("src/ui/popupwindow")
local rig = require("spec/support/optionsrig")
local samples = require("spec/support/samples")

describe("the size of the options window", function()
  local r

  before_each(function()
    fake.reset()
    r = rig.create()
  end)

  -- The window's frame on the screen.
  local function frame()
    local c = fake.parentOf(samples.label("RuneUI"))
    local at = fake.place(c)
    return { x = at.x, y = at.y, w = c.width, h = c.height }
  end

  -- Holds the bottom corner on side, "left" or "right", and moves the mouse by dx, dy.
  local function pull(side, dx, dy)
    local at = frame()
    local x, y = side == "left" and at.x + 5 or at.x + at.w - 5, at.y + at.h - 5
    mouse.pull(x, y, x + dx, y + dy, rig.frame)
  end

  local function letGo()
    mouse.up()
    rig.frame()
  end

  it("takes whole columns and rows as a bottom corner is let go, with the opposite top corner in place", function()
    r.window.open("party")
    local first = frame()
    pull("right", -300, 60)
    assert.is_true(rig.shows("2 columns"))
    assert.are.same(first, frame())
    letGo()
    local second = frame()
    assert.are.same({ x = first.x, y = first.y, w = first.w - 336, h = first.h + 56 }, second)
    pull("left", 400, 0)
    assert.is_true(rig.shows("1 column"))
    letGo()
    local third = frame()
    assert.are.same({ second.x + second.w, second.y, 376 }, { third.x + third.w, third.y, third.w })
    assert.are.same({ 1, 15 }, { r.saved.windowSize() })
    assert.is_true(rig.shows("Party frames", "Enable party frames"))
  end)

  it("marks its bottom corners with dots inside its frame, clear of the buttons beside them", function()
    for columns, first in pairs({ [1] = "Setup", [3] = "Guided setup" }) do
      r.saved.setWindowSize(columns, 13)
      r.window.open()
      local at, border, dots = frame(), popupwindow.BORDER, {}
      local layer = fake.parentOf(samples.label("RuneUI"))
      -- A box of w by h at x, y clear of the buttons at both ends of the footer.
      local function isClear(x, y, w, h)
        for _, label in ipairs({ first, "Done" }) do
          local button = samples.label(label)
          local b = fake.place(button)
          if x < b.x + button.width and x + w > b.x and y < b.y + button.height and y + h > b.y then
            return false
          end
        end
        return true
      end
      for _, c in ipairs(fake.created) do
        local place = fake.place(c)
        for _, dot in ipairs(fake.shown(c) and fake.parentOf(c) == layer and c.rects or {}) do
          local x, y = place.x + dot.x, place.y + dot.y
          assert.is_true(x >= at.x + border and x + dot.w <= at.x + at.w - border)
          assert.is_true(y + dot.h <= at.y + at.h - border and isClear(x, y, dot.w, dot.h))
          for _, other in ipairs(dots) do
            assert.is_true(math.max(math.abs(x - other.x), math.abs(y - other.y)) >= 2 * dot.w)
          end
          dots[#dots + 1] = { x = x, y = y }
        end
        -- What takes the press of a corner is on the layer that the window is on.
        if fake.shown(c) and c.clickthrough == false and fake.parentOf(c) == fake.parentOf(layer) then
          assert.is_true(isClear(place.x, place.y, c.width, c.height))
        end
      end
      assert.are.equal(12, #dots)
    end
  end)

  it("stays as it was when the drag of a corner is put back", function()
    r.window.open()
    local first = frame()
    pull("right", 300, 0)
    rig.escape()
    letGo()
    assert.are.same({ false, first }, { rig.shows("4 columns"), frame() })
    assert.are.same({ 3, 13 }, { r.saved.windowSize() })
  end)

  it("comes out at its outline, also where a smaller one has room to draw larger", function()
    r.root:SetSize(1100, 700)
    r.window.open()
    local wide = frame()
    pull("left", 300, 0)
    local outline = fake.parentOf(fake.parentOf(samples.label("2 columns")))
    local at, w, h = fake.place(outline), outline.width, outline.height
    letGo()
    assert.are.same({ x = at.x, y = at.y, w = w, h = h }, frame())
    -- To the pixel, as a scale of less than 100% rounds.
    assert.is_true(at.y == wide.y and math.abs(wide.x + wide.w - at.x - w) <= 1)
  end)

  it("keeps the icon being set and how far down its settings are as it is resized", function()
    r.saved.setWindowSize(1, 13)
    r.window.open("cooldowns")
    rig.frame()
    rig.drag(rig.icons()[1], 0, 0)
    local function rowY()
      return fake.place(samples.label("Border")).y
    end
    local top, at = rowY(), fake.place(samples.label("Border"))
    mouse.to(at.x + 5, at.y + 5)
    mouse.wheel(3)
    rig.frame()
    local scrolled = rowY()
    assert.is_true(scrolled < top)
    pull("right", 0, -56)
    letGo()
    assert.are.same({ true, scrolled }, { rig.shows("Remove"), rowY() })
  end)

  it("is no larger than the game window holds, and keeps what was saved on a larger one", function()
    r.saved.setWindowSize(4, 36)
    for _, screen in ipairs({ { 2560, 1440 }, { 1280, 720 }, { 800, 600 }, { 500, 480 } }) do
      r.root:SetSize(table.unpack(screen))
      r.window.open()
      local at = frame()
      assert.is_true(at.x >= 0 and at.y >= 0 and at.x + at.w <= screen[1] and at.y + at.h <= screen[2])
    end
    assert.are.same({ 4, 36 }, { r.saved.windowSize() })
  end)

  it("lists the pages, tabs and parts at one column, with a page turned on or off by its tick", function()
    r.saved.setWindowSize(1, 13)
    r.window.open("cooldowns")
    rig.press("Major")
    rig.press("Rotation")
    assert.is_true(rig.shows("Cooldown manager", "Cooldown bars", "Rotation"))
    assert.is_false(rig.shows("Major"))
    rig.press("Cooldown bars")
    rig.press("Extra action button")
    assert.is_true(rig.shows("Extra action button", "Enable timer"))
    rig.press("Cooldown manager")
    local before = fake.tickBeside("Damage meter").value
    fake.tick(fake.tickBeside("Damage meter"))
    rig.frame()
    assert.are.same({ not before, true }, { fake.tickBeside("Damage meter").value, rig.shows("Nameplates") })
    -- A page switched elsewhere, as from the minimap button's menu.
    local bars = r.saved.appearance().fadeBars
    r.saved.setAppearance("fadeBars", not bars)
    r.window.switched()
    rig.frame()
    assert.are.equal(not bars, fake.tickBeside("Action bars").value)
    rig.press("Nameplates")
    assert.is_true(rig.shows("Enable nameplate"))
    assert.is_false(rig.shows("Damage meter"))
  end)
end)
