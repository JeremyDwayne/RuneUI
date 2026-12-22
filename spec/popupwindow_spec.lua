local fake = require("spec/support/fake_ui")
local popupwindow = require("src/ui/popupwindow")

-- A 400 by 300 window on a 1000 by 800 root, centred at 300, 250. Returns the window, the root and its title
-- grab, the one component a release ends a press on.
local function open(onClose)
  local root = fake.component()
  root:SetSize(1000, 800)
  local window = popupwindow.create(root, "Title", 400, 300, onClose or function() end)
  return window, root, fake.find(function(c)
    return fake.hasHook(c, "ONRELEASE")
  end)
end

-- Presses the title grab with the cursor at x, y.
local function press(grab, x, y)
  fake.mouse.x, fake.mouse.y = x, y
  fake.hook(grab, "ONCLICK", x - grab.x, y - grab.y)
end

describe("popupwindow", function()
  before_each(fake.reset)

  it("follows the cursor while its title is held, inside its parent, and stays where it is released", function()
    local window, _, grab = open()
    press(grab, 400, 260)
    fake.mouse.x, fake.mouse.y = 450, 300
    window.follow()
    assert.are.same({ 350, 290 }, { window.root.x, window.root.y })
    fake.mouse.x, fake.mouse.y = 5000, -50
    window.follow()
    assert.are.same({ 600, 0 }, { window.root.x, window.root.y })
    fake.hook(grab, "ONRELEASE")
    assert.are.same({ 600, 0, 32 }, { grab.x, grab.y, grab.height })
    fake.mouse.x = 0
    window.follow()
    assert.are.equal(600, window.root.x)
  end)

  it("goes back where the drag began on cancel, and reports no drag when none is held", function()
    local window, _, grab = open()
    assert.is_false(window.cancel())
    press(grab, 400, 260)
    fake.mouse.x = 700
    window.follow()
    assert.is_true(window.cancel())
    assert.are.same({ 300, 250 }, { window.root.x, window.root.y })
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

  it("answers a choice once with the entry picked, or Cancel, and leaves nothing behind", function()
    for _, answer in ipairs({ "Second", "Cancel" }) do
      local root = fake.component()
      local answers = {}
      popupwindow.choose(root, {
        title = "Which?",
        body = "Body",
        choices = { { name = "First" }, { name = "Second" } },
        cancelLabel = "Cancel",
        onPick = function(choice)
          answers[#answers + 1] = choice.name
        end,
        onCancel = function()
          answers[#answers + 1] = "Cancel"
        end,
      })
      fake.press(answer)
      assert.are.same({ answer }, answers)
      assert.are.equal(0, fake.live(root))
    end
  end)
end)
