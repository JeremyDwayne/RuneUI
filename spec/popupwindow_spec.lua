local fake = require("spec/support/fake_ui")
local draw = require("src/ui/draw")
local grab = require("src/ui/grab")
local popupwindow = require("src/ui/popupwindow")

-- A 400 by 300 window on a 1000 by 800 root, centred at 300, 250. Returns the window, the root and the hit area over
-- its title, the one component a release ends a press on.
local function open(onClose)
  local root = fake.component()
  root:SetSize(1000, 800)
  local window = popupwindow.create(root, "Title", 400, 300, onClose or function() end)
  return window, root, fake.find(function(c)
    return fake.hasHook(c, "ONRELEASE")
  end)
end

-- Presses the title with the cursor at x, y.
local function press(title, x, y)
  fake.mouse.x, fake.mouse.y = x, y
  fake.hook(title, "ONCLICK", x - title.x, y - title.y)
end

describe("popupwindow", function()
  before_each(fake.reset)

  it("follows the cursor while its title is held, inside its parent, and stays where it is released", function()
    local window, _, title = open()
    press(title, 400, 260)
    fake.mouse.x, fake.mouse.y = 450, 300
    window.follow()
    assert.are.same({ 350, 290 }, { window.root.x, window.root.y })
    fake.mouse.x, fake.mouse.y = 5000, -50
    window.follow()
    assert.are.same({ 600, 0 }, { window.root.x, window.root.y })
    fake.hook(title, "ONRELEASE")
    assert.are.same({ 600, 0, 32 }, { title.x, title.y, title.height })
    fake.mouse.x = 0
    window.follow()
    assert.are.equal(600, window.root.x)
  end)

  it("goes back where the drag began on cancel, and reports no drag when none is held", function()
    local window, _, title = open()
    assert.is_false(grab.cancel())
    press(title, 400, 260)
    fake.mouse.x = 700
    window.follow()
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
    local window = open()
    fake.writes = 0
    window.follow()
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
