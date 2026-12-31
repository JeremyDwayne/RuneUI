local fake = require("spec/support/fake_ui")
local colour = require("src/lib/colour")
local draw = require("src/ui/draw")
local grab = require("src/ui/grab")
local names = require("spec/support/names")
local popupwindow = require("src/ui/popupwindow")
local windowpalette = require("src/settings/windowpalette")

local PLAIN = windowpalette.PLAIN

-- A 400 by 300 window on a 1000 by 800 root, centred at 300, 250. Returns the window, the root and the hit area over
-- its title, the one component a release ends a press on.
local function open(onClose, options)
  local root = fake.component()
  root:SetSize(1000, 800)
  local window = popupwindow.create(root, "Title", 400, 300, onClose or function() end, options)
  return window, root, fake.find(function(c)
    return fake.hasHook(c, "ONRELEASE")
  end)
end

-- Presses the title with the cursor at x, y.
local function press(title, x, y)
  fake.mouse.x, fake.mouse.y = x, y
  fake.hook(title, "ONCLICK", x - title.x, y - title.y)
end

-- Whether sprite, a name or the number of one in spec/support/names, is a piece of the game's window frame.
local function isFrame(sprite)
  for name, number in pairs(names.id.Sprite) do
    if number == sprite then
      sprite = name
    end
  end
  return tostring(sprite):find("RS3_MODAL_WINDOW", 1, true) ~= nil
end

describe("popupwindow", function()
  before_each(fake.reset)

  after_each(function()
    draw.recolour(PLAIN)
  end)

  it("follows the cursor while its title is held, inside its parent, and stays where it is released", function()
    local window, _, title = open()
    press(title, 400, 260)
    fake.mouse.x, fake.mouse.y = 450, 300
    grab.follow()
    assert.are.same({ 350, 290 }, { window.root.x, window.root.y })
    fake.mouse.x, fake.mouse.y = 5000, -50
    grab.follow()
    assert.are.same({ 600, 0 }, { window.root.x, window.root.y })
    fake.hook(title, "ONRELEASE")
    assert.are.same({ 600, 0, 32 }, { title.x, title.y, title.height })
    fake.mouse.x = 0
    grab.follow()
    assert.are.equal(600, window.root.x)
  end)

  it("comes back inside its parent as that gets smaller while it is open", function()
    local window, root = open(nil, { position = { x = 600, y = 500 } })
    root:SetSize(700, 600)
    draw.resized()
    assert.are.same({ 300, 300 }, { window.root.x, window.root.y })
    window.close()
    root:SetSize(500, 400)
    draw.resized()
  end)

  it(
    "draws at its scale from the pixel it is placed at, and follows the cursor and stays on the screen there",
    function()
      local window, _, title = open(nil, { scale = 1.5, position = { x = 100, y = 60 }, aside = 90 })
      assert.are.same({ 100, 60, 600, 450 }, { window.root.x, window.root.y, window.root.width, window.root.height })
      -- The title's hit area ends where what the title bar holds begins.
      assert.are.same({ title.width, 135 }, { window.aside.x, window.aside.width })
      press(title, 200, 70)
      fake.mouse.x, fake.mouse.y = 231, 90
      grab.follow()
      assert.are.same({ x = 131, y = 80 }, window.position())
      fake.mouse.x, fake.mouse.y = 5000, 5000
      grab.follow()
      assert.are.same({ x = 400, y = 350 }, window.position())
      assert.are.same({ 400, 350 }, { window.root.x, window.root.y })
    end
  )

  it("goes back where the drag began on cancel, and reports no drag when none is held", function()
    local window, _, title = open()
    assert.is_false(grab.cancel())
    press(title, 400, 260)
    fake.mouse.x = 700
    grab.follow()
    assert.is_true(grab.cancel())
    assert.are.same({ 300, 250 }, { window.root.x, window.root.y })
  end)

  it("lets go of its title as it is freed, so the next click on anything else works", function()
    local window, root, title = open()
    press(title, 400, 260)
    window.destroy()
    local clicks = 0
    local button = fake.component(root)
    draw.on(button, "ONCLICK", function()
      clicks = clicks + 1
    end)
    fake.hook(button, "ONCLICK")
    assert.are.equal(1, clicks)
  end)

  it("writes nothing on a frame with its title not held", function()
    open()
    fake.writes = 0
    grab.follow()
    assert.are.equal(0, fake.writes)
  end)

  it("runs onClose and leaves nothing on its parent when closed by its X", function()
    local closed = 0
    local _, root = open(function()
      closed = closed + 1
    end)
    fake.hook(
      fake.find(function(_, d)
        return d.sprite == "RS3_BTN_MODAL_WINDOW_1_CLOSE_NML"
      end),
      "ONCLICK"
    )
    assert.are.same({ 1, 0 }, { closed, fake.live(root) })
  end)

  it("frames the window from edge to edge, with its right side a mirror of its left", function()
    local window = open()
    local area, mirrored = 0, {}
    for _, c in ipairs(fake.created) do
      if fake.parentOf(c) == window.root and isFrame(c.sprite) then
        assert.is_true(c.x >= 0 and c.y >= 0 and c.x + c.width <= 400 and c.y + c.height <= 300)
        area = area + c.width * c.height
        if c.isFlippedHorizontally then
          mirrored[#mirrored + 1] = c.x + c.width
        end
      end
    end
    -- Each bottom corner goes 8 by 8 over the background.
    assert.are.same({ 400 * 300 + 2 * 8 * 8, { 400, 400 } }, { area, mirrored })
  end)

  it("draws the player's skin over the game's frame, which shows as the game has it without one", function()
    local window = open()
    -- Where each part in rgb at alpha is on the window, as "x y w h".
    local function parts(rgb, alpha)
      local out = {}
      for _, c in ipairs(fake.created) do
        if fake.parentOf(c) == window.root and c.rgb == rgb and (c.alpha or 1) == alpha then
          out[#out + 1] = ("%d %d %d %d"):format(c.x, c.y, c.width, c.height)
        end
      end
      return out
    end
    local WHITE = 0xffffff
    assert.are.same({ 11, 16 }, { #parts(WHITE, 1), #parts(0, 0) })
    local skin = {}
    for name, rgb in pairs(PLAIN) do
      skin[name] = rgb
    end
    skin.frameTint, skin.backTint = 0x111111, 0x222222
    skin.trimLight, skin.trimDark, skin.wash = 0x204060, colour.with(0x102030, 50), colour.with(0x802020, 25)
    draw.recolour(skin)
    -- The light line of the sprites' edge is a pixel in from where it starts, at the sides 2 pixels in from the window.
    local light = { "3 1 394 1", "3 296 394 1", "3 2 1 294", "396 2 1 294", "3 29 394 1" }
    assert.are.same(light, parts(0x204060, 1))
    -- The darker line inside it goes round the X as well.
    local dark = parts(0x102030, 0.5)
    assert.are.same({ 9, "372 7 19 1", "390 8 1 17" }, { #dark, dark[6], dark[9] })
    assert.are.same({ "8 5 384 22", "8 32 384 260" }, parts(0x802020, 0.25))
    assert.are.same({ 1, 10, 0 }, { #parts(0x222222, 1), #parts(0x111111, 1), #parts(WHITE, 1) })
    draw.recolour(PLAIN)
    assert.are.same({ 11, 16 }, { #parts(WHITE, 1), #parts(0, 0) })
  end)

  it("answers a confirm once, by either button, and leaves nothing behind", function()
    for _, answer in ipairs({ "Yes", "No" }) do
      local root = fake.component()
      local answers = {}
      popupwindow.confirm(root, {
        title = "Sure?",
        body = "Body",
        confirmLabel = "Yes",
        cancelLabel = "No",
        onConfirm = function()
          answers[#answers + 1] = "Yes"
        end,
        onCancel = function()
          answers[#answers + 1] = "No"
        end,
      })
      fake.press(answer)
      assert.are.same({ answer }, answers)
      assert.are.equal(0, fake.live(root))
    end
  end)
end)
